using System.Diagnostics;
using System.Net;
using System.Net.Http;
using System.Net.NetworkInformation;
using System.Net.Sockets;
using System.Text.Json;

namespace FilterCheck.Services;

public sealed record ConnectivityResult(bool IsOnline, int? PingMs, string? Reason = null);

public enum AiSanctionStatus
{
    Clean,
    Restricted403,
    Offline
}

public sealed record AiSanctionProbeResult(
    string Url,
    AiSanctionStatus Status,
    int? StatusCode = null,
    int? PingMs = null,
    string? Reason = null);

public sealed record NetworkIdentity(
    bool Success,
    string IpAddress,
    string Location,
    string CountryCode,
    string Isp);

public sealed class ConnectivityService
{
    private const int TimeoutMs = 5000;
    private const string BlockpagePrefix = "10.10.34.";

    private static bool IsSinkholeAddress(IPAddress ip)
        => ip.ToString().StartsWith(BlockpagePrefix, StringComparison.Ordinal);

    public async Task<ConnectivityResult> CheckHostAsync(string target, CancellationToken externalToken = default)
    {
        using var cts = CancellationTokenSource.CreateLinkedTokenSource(externalToken);
        cts.CancelAfter(TimeoutMs);

        // If target is a raw IP address (e.g., 13.248.66.2 for COD:M Login), probe directly via ICMP with TCP fallback
        if (IPAddress.TryParse(target, out var rawIp))
        {
            if (IsSinkholeAddress(rawIp))
            {
                return new ConnectivityResult(false, null, "Blocked");
            }
            return await ProbeIpAsync(rawIp, cts.Token).ConfigureAwait(false);
        }

        // 1. DNS lookup (catches DNS poisoning / filtering sinkholes early)
        IPAddress[] addresses;
        try
        {
            addresses = await Dns.GetHostAddressesAsync(target, cts.Token).ConfigureAwait(false);
            if (addresses.Length == 0 || addresses.Any(IsSinkholeAddress))
            {
                return new ConnectivityResult(false, null, "Blocked (DNS)");
            }
        }
        catch
        {
            return new ConnectivityResult(false, null, "DNS failed");
        }

        var targetIp = addresses.FirstOrDefault(a => a.AddressFamily == AddressFamily.InterNetwork) ?? addresses[0];

        // 2. Primary HTTPS probe (measures TCP RTT + verifies TLS/HTTP reachability)
        var httpsResult = await ProbeHttpAsync("https", target, targetIp, 443, cts.Token).ConfigureAwait(false);
        if (httpsResult.IsOnline)
        {
            return httpsResult;
        }

        // 3. Fallback to HTTP only if port 443 explicitly refused connection
        if (httpsResult.Reason == "ECONNREFUSED")
        {
            using var fallbackCts = CancellationTokenSource.CreateLinkedTokenSource(externalToken);
            fallbackCts.CancelAfter(TimeoutMs);
            return await ProbeHttpAsync("http", target, targetIp, 80, fallbackCts.Token).ConfigureAwait(false);
        }

        return httpsResult;
    }

    private static async Task<ConnectivityResult> ProbeIpAsync(IPAddress ip, CancellationToken ct)
    {
        // Primary: Native ICMP ping
        try
        {
            using var ping = new Ping();
            var reply = await ping.SendPingAsync(ip, TimeoutMs).ConfigureAwait(false);
            if (reply.Status == IPStatus.Success)
            {
                return new ConnectivityResult(true, Math.Max(1, (int)reply.RoundtripTime));
            }
        }
        catch
        {
            // Fall through to TCP connect probe
        }

        // Fallback: TCP connect on port 443
        try
        {
            using var socket = new Socket(ip.AddressFamily, SocketType.Stream, ProtocolType.Tcp) { NoDelay = true };
            var sw = Stopwatch.StartNew();
            await socket.ConnectAsync(new IPEndPoint(ip, 443), ct).ConfigureAwait(false);
            sw.Stop();
            return new ConnectivityResult(true, Math.Max(1, (int)Math.Round(sw.Elapsed.TotalMilliseconds)));
        }
        catch
        {
            return new ConnectivityResult(false, null, "Unreachable");
        }
    }

    private static async Task<ConnectivityResult> ProbeHttpAsync(
        string scheme,
        string host,
        IPAddress targetIp,
        int port,
        CancellationToken ct)
    {
        int? tcpRttMs = null;

        using var handler = new SocketsHttpHandler
        {
            AllowAutoRedirect = false,
            PooledConnectionLifetime = TimeSpan.Zero,
            ConnectTimeout = TimeSpan.FromMilliseconds(TimeoutMs),
            ConnectCallback = async (context, token) =>
            {
                var socket = new Socket(targetIp.AddressFamily, SocketType.Stream, ProtocolType.Tcp)
                {
                    NoDelay = true
                };

                try
                {
                    var sw = Stopwatch.StartNew();
                    await socket.ConnectAsync(new IPEndPoint(targetIp, port), token).ConfigureAwait(false);
                    sw.Stop();
                    tcpRttMs = Math.Max(1, (int)Math.Round(sw.Elapsed.TotalMilliseconds));
                    return new NetworkStream(socket, ownsSocket: true);
                }
                catch
                {
                    socket.Dispose();
                    throw;
                }
            }
        };

        using var client = new HttpClient(handler)
        {
            Timeout = TimeSpan.FromMilliseconds(TimeoutMs)
        };
        client.DefaultRequestHeaders.UserAgent.ParseAdd("FilterCheck/0.3.4 (Windows NT 10.0; Win64; x64)");
        client.DefaultRequestHeaders.ConnectionClose = true;

        var totalSw = Stopwatch.StartNew();
        try
        {
            using var request = new HttpRequestMessage(HttpMethod.Head, $"{scheme}://{host}/");
            using var response = await client.SendAsync(request, HttpCompletionOption.ResponseHeadersRead, ct).ConfigureAwait(false);
            totalSw.Stop();

            var location = response.Headers.Location?.ToString() ?? string.Empty;
            if (location.Contains(BlockpagePrefix, StringComparison.Ordinal))
            {
                return new ConnectivityResult(false, null, "Filtered");
            }

            var pingMs = tcpRttMs ?? Math.Max(1, (int)Math.Round(totalSw.Elapsed.TotalMilliseconds));
            return new ConnectivityResult(true, pingMs);
        }
        catch (HttpRequestException ex) when (ex.InnerException is SocketException se && se.SocketErrorCode == SocketError.ConnectionRefused)
        {
            return new ConnectivityResult(false, null, "ECONNREFUSED");
        }
        catch (OperationCanceledException)
        {
            return new ConnectivityResult(false, null, "Timed out");
        }
        catch
        {
            return new ConnectivityResult(false, null, "Unreachable");
        }
    }

    public async Task<AiSanctionProbeResult> CheckAiSanctionAsync(string url, CancellationToken externalToken = default)
    {
        if (!Uri.TryCreate(url, UriKind.Absolute, out var uri))
        {
            return new AiSanctionProbeResult(url, AiSanctionStatus.Offline, null, null, "Invalid URL");
        }

        using var cts = CancellationTokenSource.CreateLinkedTokenSource(externalToken);
        cts.CancelAfter(TimeoutMs);

        // If no system proxy is configured for this URI, run a quick DNS sinkhole check first
        bool hasSystemProxy = false;
        try
        {
            var proxyUri = HttpClient.DefaultProxy.GetProxy(uri);
            hasSystemProxy = proxyUri is not null && proxyUri != uri;
        }
        catch
        {
            hasSystemProxy = false;
        }

        if (!hasSystemProxy)
        {
            try
            {
                var addresses = await Dns.GetHostAddressesAsync(uri.Host, cts.Token).ConfigureAwait(false);
                if (addresses.Length == 0 || addresses.Any(IsSinkholeAddress))
                {
                    return new AiSanctionProbeResult(url, AiSanctionStatus.Offline, null, null, "Blocked (DNS)");
                }
            }
            catch
            {
                return new AiSanctionProbeResult(url, AiSanctionStatus.Offline, null, null, "DNS failed");
            }
        }

        using var handler = new SocketsHttpHandler
        {
            AllowAutoRedirect = false,
            UseProxy = true,
            PooledConnectionLifetime = TimeSpan.Zero,
            ConnectTimeout = TimeSpan.FromMilliseconds(TimeoutMs)
        };

        using var client = new HttpClient(handler)
        {
            Timeout = TimeSpan.FromMilliseconds(TimeoutMs)
        };

        using var request = new HttpRequestMessage(HttpMethod.Get, uri);
        request.Headers.TryAddWithoutValidation(
            "User-Agent",
            "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0.0.0 Safari/537.36");
        request.Headers.TryAddWithoutValidation("Accept", "text/html,application/xhtml+xml,application/xml;q=0.9,*/*;q=0.8");
        request.Headers.TryAddWithoutValidation("Accept-Language", "en-US,en;q=0.9");
        request.Headers.ConnectionClose = true;

        var sw = Stopwatch.StartNew();
        try
        {
            using var response = await client.SendAsync(request, HttpCompletionOption.ResponseHeadersRead, cts.Token).ConfigureAwait(false);
            sw.Stop();

            int code = (int)response.StatusCode;
            int pingMs = Math.Max(1, (int)Math.Round(sw.Elapsed.TotalMilliseconds));
            var location = response.Headers.Location?.ToString() ?? string.Empty;

            if (location.Contains(BlockpagePrefix, StringComparison.Ordinal))
            {
                return new AiSanctionProbeResult(url, AiSanctionStatus.Offline, code, null, "Filtered");
            }

            if (response.StatusCode == HttpStatusCode.Forbidden ||
                response.StatusCode == HttpStatusCode.UnavailableForLegalReasons)
            {
                return new AiSanctionProbeResult(url, AiSanctionStatus.Restricted403, code, pingMs, $"HTTP {code}");
            }

            if (code is >= 300 and < 400 &&
                (location.Contains("unsupported", StringComparison.OrdinalIgnoreCase) ||
                 location.Contains("not-available", StringComparison.OrdinalIgnoreCase) ||
                 location.Contains("region", StringComparison.OrdinalIgnoreCase) && location.Contains("unavailable", StringComparison.OrdinalIgnoreCase) ||
                 location.Contains("sorry/index", StringComparison.OrdinalIgnoreCase)))
            {
                return new AiSanctionProbeResult(url, AiSanctionStatus.Restricted403, code, pingMs, "Region restricted");
            }

            if (code is >= 200 and < 400)
            {
                return new AiSanctionProbeResult(url, AiSanctionStatus.Clean, code, pingMs, $"HTTP {code}");
            }

            return new AiSanctionProbeResult(url, AiSanctionStatus.Offline, code, pingMs, $"HTTP {code}");
        }
        catch (OperationCanceledException)
        {
            return new AiSanctionProbeResult(url, AiSanctionStatus.Offline, null, null, "Timed out");
        }
        catch
        {
            return new AiSanctionProbeResult(url, AiSanctionStatus.Offline, null, null, "Unreachable");
        }
    }

    public async Task<NetworkIdentity> GetNetworkIdentityAsync(CancellationToken ct = default)
    {
        using var client = new HttpClient { Timeout = TimeSpan.FromSeconds(5) };
        client.DefaultRequestHeaders.UserAgent.ParseAdd("FilterCheck/0.3.4");

        // 1. ipwho.is (HTTPS, clean JSON, works widely)
        try
        {
            var json = await client.GetStringAsync("https://ipwho.is/", ct).ConfigureAwait(false);
            using var doc = JsonDocument.Parse(json);
            var root = doc.RootElement;
            if (root.TryGetProperty("success", out var okProp) && okProp.GetBoolean())
            {
                var ip = root.GetProperty("ip").GetString() ?? "";
                var city = root.TryGetProperty("city", out var c) ? c.GetString() ?? "" : "";
                var country = root.TryGetProperty("country", out var co) ? co.GetString() ?? "" : "";
                var code = root.TryGetProperty("country_code", out var cc) ? cc.GetString() ?? "" : "";
                var isp = root.TryGetProperty("connection", out var conn) && conn.TryGetProperty("isp", out var ispProp)
                    ? ispProp.GetString() ?? ""
                    : "";

                if (!string.IsNullOrWhiteSpace(ip))
                {
                    return new NetworkIdentity(true, ip, FormatLocation(city, country, code), code, isp);
                }
            }
        }
        catch
        {
            // Try fallback
        }

        // 2. ip-api.com (HTTP fallback, reliable even on restricted networks)
        try
        {
            var json = await client.GetStringAsync("http://ip-api.com/json/?fields=status,country,countryCode,city,isp,query", ct).ConfigureAwait(false);
            using var doc = JsonDocument.Parse(json);
            var root = doc.RootElement;
            if (root.TryGetProperty("status", out var st) && st.GetString() == "success")
            {
                var ip = root.GetProperty("query").GetString() ?? "";
                var city = root.TryGetProperty("city", out var c) ? c.GetString() ?? "" : "";
                var country = root.TryGetProperty("country", out var co) ? co.GetString() ?? "" : "";
                var code = root.TryGetProperty("countryCode", out var cc) ? cc.GetString() ?? "" : "";
                var isp = root.TryGetProperty("isp", out var ispProp) ? ispProp.GetString() ?? "" : "";

                if (!string.IsNullOrWhiteSpace(ip))
                {
                    return new NetworkIdentity(true, ip, FormatLocation(city, country, code), code, isp);
                }
            }
        }
        catch
        {
            // Try IP-only fallback
        }

        // 3. ipify.org (IP-only fallback)
        try
        {
            var json = await client.GetStringAsync("https://api.ipify.org?format=json", ct).ConfigureAwait(false);
            using var doc = JsonDocument.Parse(json);
            var ip = doc.RootElement.GetProperty("ip").GetString() ?? "";
            if (!string.IsNullOrWhiteSpace(ip))
            {
                return new NetworkIdentity(true, ip, "Location unavailable", "", "");
            }
        }
        catch
        {
            // Offline
        }

        return new NetworkIdentity(false, "Unavailable", "Unable to detect location", "", "");
    }

    private static string FormatLocation(string city, string country, string countryCode)
    {
        var flag = CountryCodeToFlag(countryCode);
        var parts = new List<string>();
        if (!string.IsNullOrWhiteSpace(city)) parts.Add(city);
        if (!string.IsNullOrWhiteSpace(country)) parts.Add(country);
        var place = parts.Count > 0 ? string.Join(", ", parts) : "Unknown location";
        return string.IsNullOrWhiteSpace(flag) ? place : $"{flag}  {place}";
    }

    private static string CountryCodeToFlag(string code)
    {
        if (string.IsNullOrWhiteSpace(code) || code.Length != 2) return string.Empty;
        var upper = code.ToUpperInvariant();
        if (upper[0] < 'A' || upper[0] > 'Z' || upper[1] < 'A' || upper[1] > 'Z') return string.Empty;
        return char.ConvertFromUtf32(0x1F1E6 + (upper[0] - 'A')) +
               char.ConvertFromUtf32(0x1F1E6 + (upper[1] - 'A'));
    }
}
