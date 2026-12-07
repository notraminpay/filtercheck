using System.Diagnostics;
using System.IO;
using System.Net;
using System.Net.Http;

namespace FilterCheck.Services;

public enum SpeedTestRoute
{
    RealNet,
    IranAccess
}

public enum SpeedTestPhase
{
    Idle,
    SelectingServer,
    Ping,
    Download,
    Upload,
    Completed,
    Cancelled,
    Error
}

public sealed record SpeedTestProgress(
    SpeedTestPhase Phase,
    string ServerName,
    string ServerHost,
    double? PingMs,
    double? JitterMs,
    double CurrentMbps,
    double? DownloadMbps,
    double? DownloadPeakMbps,
    double? UploadMbps,
    double? UploadPeakMbps,
    double PhaseProgress,
    string? ErrorMessage = null);

public sealed class SpeedTestService
{
    private sealed record ServerCandidate(
        string DisplayName,
        string Host,
        string PingUrl,
        string DownloadUrl,
        string? UploadUrl);

    private static readonly ServerCandidate[] RealNetCandidates =
    [
        new ServerCandidate(
            "Cloudflare Global Edge",
            "speed.cloudflare.com",
            "https://speed.cloudflare.com/__down?bytes=0",
            "https://speed.cloudflare.com/__down?bytes=25000000",
            "https://speed.cloudflare.com/__up")
    ];

    private static readonly ServerCandidate[] IranAccessCandidates =
    [
        new ServerCandidate(
            "ArvanCloud Mirror (Tehran)",
            "mirror.arvancloud.ir",
            "https://mirror.arvancloud.ir/",
            "https://mirror.arvancloud.ir/ubuntu/ls-lR.gz",
            "https://mirror.arvancloud.ir/"),
        new ServerCandidate(
            "IranServer Mirror (Iran)",
            "mirror.iranserver.com",
            "https://mirror.iranserver.com/",
            "https://mirror.iranserver.com/ubuntu/ls-lR.gz",
            "https://aparat.com/"),
        new ServerCandidate(
            "ArvanCloud Debian Mirror (Tehran)",
            "mirror.arvancloud.ir",
            "https://mirror.arvancloud.ir/",
            "https://mirror.arvancloud.ir/debian/ls-lR.gz",
            "https://mirror.arvancloud.ir/")
    ];

    public static (string Name, string Host) GetDefaultServerPreview(SpeedTestRoute route)
    {
        var first = route == SpeedTestRoute.RealNet ? RealNetCandidates[0] : IranAccessCandidates[0];
        return (first.DisplayName, first.Host);
    }

    public async Task<SpeedTestProgress> RunTestAsync(
        SpeedTestRoute route,
        IProgress<SpeedTestProgress> progress,
        CancellationToken ct)
    {
        using var handler = new SocketsHttpHandler
        {
            PooledConnectionLifetime = TimeSpan.FromMinutes(2),
            MaxConnectionsPerServer = 8,
            ConnectTimeout = TimeSpan.FromSeconds(6),
            AutomaticDecompression = DecompressionMethods.None
        };

        using var client = new HttpClient(handler)
        {
            Timeout = TimeSpan.FromSeconds(15)
        };
        client.DefaultRequestHeaders.UserAgent.ParseAdd("FilterCheck/0.1.2 (Windows NT 10.0; Win64; x64)");
        client.DefaultRequestHeaders.CacheControl = new System.Net.Http.Headers.CacheControlHeaderValue { NoCache = true };

        var candidates = route == SpeedTestRoute.RealNet ? RealNetCandidates : IranAccessCandidates;
        string serverName = candidates[0].DisplayName;
        string serverHost = candidates[0].Host;

        progress.Report(new SpeedTestProgress(
            SpeedTestPhase.SelectingServer, serverName, serverHost,
            null, null, 0, null, null, null, null, 0.05));

        // 1. Select best reachable server
        ServerCandidate? selected = null;
        string? edgePop = null;

        foreach (var candidate in candidates)
        {
            ct.ThrowIfCancellationRequested();
            try
            {
                using var req = new HttpRequestMessage(HttpMethod.Head, candidate.DownloadUrl);
                using var probeCts = CancellationTokenSource.CreateLinkedTokenSource(ct);
                probeCts.CancelAfter(TimeSpan.FromSeconds(5));
                using var resp = await client.SendAsync(req, HttpCompletionOption.ResponseHeadersRead, probeCts.Token).ConfigureAwait(false);
                if ((int)resp.StatusCode < 400)
                {
                    selected = candidate;
                    if (resp.Headers.TryGetValues("cf-ray", out var cfRays))
                    {
                        var ray = cfRays.FirstOrDefault();
                        if (!string.IsNullOrWhiteSpace(ray) && ray.Contains('-'))
                        {
                            edgePop = ray.Split('-').Last().Trim().ToUpperInvariant();
                        }
                    }
                    break;
                }
            }
            catch (OperationCanceledException) when (ct.IsCancellationRequested)
            {
                throw;
            }
            catch
            {
                // Try next candidate
            }
        }

        if (selected is null)
        {
            var err = new SpeedTestProgress(
                SpeedTestPhase.Error, serverName, serverHost,
                null, null, 0, null, null, null, null, 0,
                route == SpeedTestRoute.RealNet
                    ? "Unable to reach RealNet speed test server. Check your connection or VPN."
                    : "Unable to reach IranAccess domestic mirror servers.");
            progress.Report(err);
            return err;
        }

        serverName = string.IsNullOrWhiteSpace(edgePop)
            ? selected.DisplayName
            : $"{selected.DisplayName} ({edgePop})";
        serverHost = selected.Host;

        // 2. Measure Ping & Jitter (warm-up + 6 samples)
        progress.Report(new SpeedTestProgress(
            SpeedTestPhase.Ping, serverName, serverHost,
            null, null, 0, null, null, null, null, 0.05));

        var rttSamples = new List<double>();
        const int pingAttempts = 7; // 1 warm-up + 6 measured
        for (int i = 0; i < pingAttempts; i++)
        {
            ct.ThrowIfCancellationRequested();
            try
            {
                var sep = selected.PingUrl.Contains('?') ? "&" : "?";
                var url = $"{selected.PingUrl}{sep}_t={Stopwatch.GetTimestamp()}";
                using var req = new HttpRequestMessage(HttpMethod.Get, url);
                var sw = Stopwatch.StartNew();
                using var resp = await client.SendAsync(req, HttpCompletionOption.ResponseHeadersRead, ct).ConfigureAwait(false);
                sw.Stop();

                if (i > 0) // Skip first warm-up (DNS + TLS handshake)
                {
                    rttSamples.Add(sw.Elapsed.TotalMilliseconds);
                    var livePing = rttSamples.Average();
                    var liveJitter = ComputeJitter(rttSamples);
                    progress.Report(new SpeedTestProgress(
                        SpeedTestPhase.Ping, serverName, serverHost,
                        livePing, liveJitter, 0, null, null, null, null,
                        (double)i / (pingAttempts - 1)));
                }
            }
            catch (OperationCanceledException) when (ct.IsCancellationRequested)
            {
                throw;
            }
            catch
            {
                // Skip failed ping sample
            }
        }

        double? finalPing = rttSamples.Count > 0 ? Math.Round(rttSamples.Average(), 1) : null;
        double? finalJitter = rttSamples.Count >= 2 ? Math.Round(ComputeJitter(rttSamples), 1) : 0.0;

        // 3. Measure Download Speed (4 parallel streams, 8 seconds cap)
        var (dlAvg, dlPeak) = await RunDownloadPhaseAsync(
            client, selected.DownloadUrl, serverName, serverHost,
            finalPing, finalJitter, progress, ct).ConfigureAwait(false);

        // 4. Measure Upload Speed (2 parallel streams, 7 seconds cap)
        double? ulAvg = null;
        double? ulPeak = null;
        if (!string.IsNullOrWhiteSpace(selected.UploadUrl))
        {
            (ulAvg, ulPeak) = await RunUploadPhaseAsync(
                client, selected.UploadUrl, serverName, serverHost,
                finalPing, finalJitter, dlAvg, dlPeak, progress, ct).ConfigureAwait(false);
        }

        var finalResult = new SpeedTestProgress(
            SpeedTestPhase.Completed,
            serverName,
            serverHost,
            finalPing,
            finalJitter,
            0,
            dlAvg,
            dlPeak,
            ulAvg,
            ulPeak,
            1.0);

        progress.Report(finalResult);
        return finalResult;
    }

    private static async Task<(double? AvgMbps, double? PeakMbps)> RunDownloadPhaseAsync(
        HttpClient client,
        string downloadUrl,
        string serverName,
        string serverHost,
        double? pingMs,
        double? jitterMs,
        IProgress<SpeedTestProgress> progress,
        CancellationToken externalCt)
    {
        const double durationSec = 8.0;
        const int streamCount = 4;

        using var phaseCts = CancellationTokenSource.CreateLinkedTokenSource(externalCt);
        phaseCts.CancelAfter(TimeSpan.FromSeconds(durationSec));
        var token = phaseCts.Token;

        long totalBytes = 0;
        var sw = Stopwatch.StartNew();
        double peakMbps = 0;
        double smoothedMbps = 0;

        progress.Report(new SpeedTestProgress(
            SpeedTestPhase.Download, serverName, serverHost,
            pingMs, jitterMs, 0, null, null, null, null, 0));

        // Reporter loop every 100ms
        var reporterTask = Task.Run(async () =>
        {
            long prevBytes = 0;
            double prevTime = 0;

            while (!token.IsCancellationRequested)
            {
                try
                {
                    await Task.Delay(110, token).ConfigureAwait(false);
                }
                catch (OperationCanceledException)
                {
                    break;
                }

                double nowSec = sw.Elapsed.TotalSeconds;
                long curBytes = Interlocked.Read(ref totalBytes);
                double dt = nowSec - prevTime;
                if (dt > 0.03)
                {
                    double instMbps = ((curBytes - prevBytes) * 8.0) / (dt * 1_000_000.0);
                    smoothedMbps = smoothedMbps <= 0.01 ? instMbps : (smoothedMbps * 0.65 + instMbps * 0.35);
                    if (nowSec > 0.6 && smoothedMbps > peakMbps) peakMbps = smoothedMbps;

                    double overallMbps = nowSec > 0.25 ? (curBytes * 8.0) / (nowSec * 1_000_000.0) : smoothedMbps;
                    progress.Report(new SpeedTestProgress(
                        SpeedTestPhase.Download, serverName, serverHost,
                        pingMs, jitterMs,
                        Math.Round(smoothedMbps, 2),
                        Math.Round(overallMbps, 2),
                        Math.Round(Math.Max(peakMbps, overallMbps), 2),
                        null, null,
                        Math.Clamp(nowSec / durationSec, 0, 1)));

                    prevBytes = curBytes;
                    prevTime = nowSec;
                }
            }
        });

        var workers = Enumerable.Range(0, streamCount).Select(async _ =>
        {
            var buffer = new byte[65536];
            while (!token.IsCancellationRequested)
            {
                try
                {
                    var sep = downloadUrl.Contains('?') ? "&" : "?";
                    var url = $"{downloadUrl}{sep}_r={Random.Shared.NextInt64()}";
                    using var req = new HttpRequestMessage(HttpMethod.Get, url);
                    using var resp = await client.SendAsync(req, HttpCompletionOption.ResponseHeadersRead, token).ConfigureAwait(false);
                    if (!resp.IsSuccessStatusCode) break;

                    await using var stream = await resp.Content.ReadAsStreamAsync(token).ConfigureAwait(false);
                    while (!token.IsCancellationRequested)
                    {
                        int read = await stream.ReadAsync(buffer, token).ConfigureAwait(false);
                        if (read <= 0) break;
                        Interlocked.Add(ref totalBytes, read);
                    }
                }
                catch (OperationCanceledException)
                {
                    break;
                }
                catch
                {
                    if (!token.IsCancellationRequested)
                    {
                        await Task.Delay(150, CancellationToken.None).ConfigureAwait(false);
                    }
                }
            }
        }).ToArray();

        await Task.WhenAll(workers).ConfigureAwait(false);
        sw.Stop();
        phaseCts.Cancel();
        await reporterTask.ConfigureAwait(false);
        externalCt.ThrowIfCancellationRequested();

        long finalBytes = Interlocked.Read(ref totalBytes);
        double elapsed = Math.Max(0.1, sw.Elapsed.TotalSeconds);
        if (finalBytes == 0) return (null, null);

        double avgMbps = Math.Round((finalBytes * 8.0) / (elapsed * 1_000_000.0), 2);
        double finalPeak = Math.Round(Math.Max(peakMbps, avgMbps), 2);
        return (avgMbps, finalPeak);
    }

    private static async Task<(double? AvgMbps, double? PeakMbps)> RunUploadPhaseAsync(
        HttpClient client,
        string uploadUrl,
        string serverName,
        string serverHost,
        double? pingMs,
        double? jitterMs,
        double? dlAvg,
        double? dlPeak,
        IProgress<SpeedTestProgress> progress,
        CancellationToken externalCt)
    {
        const double durationSec = 7.0;
        const int streamCount = 2;
        const int payloadSize = 2 * 1024 * 1024; // 2 MB chunks per POST

        var payload = new byte[payloadSize];
        Random.Shared.NextBytes(payload);

        using var phaseCts = CancellationTokenSource.CreateLinkedTokenSource(externalCt);
        phaseCts.CancelAfter(TimeSpan.FromSeconds(durationSec));
        var token = phaseCts.Token;

        long totalBytes = 0;
        var sw = Stopwatch.StartNew();
        double peakMbps = 0;
        double smoothedMbps = 0;

        progress.Report(new SpeedTestProgress(
            SpeedTestPhase.Upload, serverName, serverHost,
            pingMs, jitterMs, 0, dlAvg, dlPeak, null, null, 0));

        var reporterTask = Task.Run(async () =>
        {
            long prevBytes = 0;
            double prevTime = 0;

            while (!token.IsCancellationRequested)
            {
                try
                {
                    await Task.Delay(110, token).ConfigureAwait(false);
                }
                catch (OperationCanceledException)
                {
                    break;
                }

                double nowSec = sw.Elapsed.TotalSeconds;
                long curBytes = Interlocked.Read(ref totalBytes);
                double dt = nowSec - prevTime;
                if (dt > 0.03)
                {
                    double instMbps = ((curBytes - prevBytes) * 8.0) / (dt * 1_000_000.0);
                    smoothedMbps = smoothedMbps <= 0.01 ? instMbps : (smoothedMbps * 0.65 + instMbps * 0.35);
                    if (nowSec > 0.6 && smoothedMbps > peakMbps) peakMbps = smoothedMbps;

                    double overallMbps = nowSec > 0.25 ? (curBytes * 8.0) / (nowSec * 1_000_000.0) : smoothedMbps;
                    progress.Report(new SpeedTestProgress(
                        SpeedTestPhase.Upload, serverName, serverHost,
                        pingMs, jitterMs,
                        Math.Round(smoothedMbps, 2),
                        dlAvg, dlPeak,
                        Math.Round(overallMbps, 2),
                        Math.Round(Math.Max(peakMbps, overallMbps), 2),
                        Math.Clamp(nowSec / durationSec, 0, 1)));

                    prevBytes = curBytes;
                    prevTime = nowSec;
                }
            }
        });

        var workers = Enumerable.Range(0, streamCount).Select(async _ =>
        {
            while (!token.IsCancellationRequested)
            {
                try
                {
                    var sep = uploadUrl.Contains('?') ? "&" : "?";
                    var url = $"{uploadUrl}{sep}_u={Random.Shared.NextInt64()}";
                    using var content = new ProgressByteContent(payload, bytesSent => Interlocked.Add(ref totalBytes, bytesSent), token);
                    using var req = new HttpRequestMessage(HttpMethod.Post, url) { Content = content };
                    using var resp = await client.SendAsync(req, HttpCompletionOption.ResponseHeadersRead, token).ConfigureAwait(false);
                    if ((int)resp.StatusCode == 405 || (int)resp.StatusCode == 413)
                    {
                        break;
                    }
                }
                catch (OperationCanceledException)
                {
                    break;
                }
                catch
                {
                    if (!token.IsCancellationRequested)
                    {
                        await Task.Delay(150, CancellationToken.None).ConfigureAwait(false);
                    }
                }
            }
        }).ToArray();

        await Task.WhenAll(workers).ConfigureAwait(false);
        sw.Stop();
        phaseCts.Cancel();
        await reporterTask.ConfigureAwait(false);
        externalCt.ThrowIfCancellationRequested();

        long finalBytes = Interlocked.Read(ref totalBytes);
        double elapsed = Math.Max(0.1, sw.Elapsed.TotalSeconds);
        if (finalBytes == 0) return (null, null);

        double avgMbps = Math.Round((finalBytes * 8.0) / (elapsed * 1_000_000.0), 2);
        double finalPeak = Math.Round(Math.Max(peakMbps, avgMbps), 2);
        return (avgMbps, finalPeak);
    }

    private static double ComputeJitter(List<double> samples)
    {
        if (samples.Count < 2) return 0;
        double sumDiff = 0;
        for (int i = 1; i < samples.Count; i++)
        {
            sumDiff += Math.Abs(samples[i] - samples[i - 1]);
        }
        return sumDiff / (samples.Count - 1);
    }

    private sealed class ProgressByteContent(byte[] data, Action<int> onBytesWritten, CancellationToken ct) : HttpContent
    {
        protected override async Task SerializeToStreamAsync(Stream stream, TransportContext? context)
        {
            const int chunkSize = 32768;
            int offset = 0;
            while (offset < data.Length && !ct.IsCancellationRequested)
            {
                int count = Math.Min(chunkSize, data.Length - offset);
                await stream.WriteAsync(data.AsMemory(offset, count), ct).ConfigureAwait(false);
                onBytesWritten(count);
                offset += count;
            }
        }

        protected override bool TryComputeLength(out long length)
        {
            length = data.Length;
            return true;
        }
    }
}
