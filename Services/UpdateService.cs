using System.Diagnostics.CodeAnalysis;
using System.IO;
using System.Net;
using System.Net.Http;
using System.Text.Json;
using System.Text.RegularExpressions;

namespace FilterCheck.Services;

public enum UpdateCheckStatus
{
    UpToDate,
    UpdateAvailable,
    NoReleaseYet,
    Error
}

public sealed record UpdateCheckResult(
    UpdateCheckStatus Status,
    string? LatestVersion,
    string? ReleaseUrl,
    string? InstallerDownloadUrl,
    string? InstallerFileName,
    string Message);

public sealed class UpdateService
{
    public const string RepoUrl = "https://github.com/notraminpay/filtercheck";
    private const string LatestReleaseApiUrl = "https://api.github.com/repos/notraminpay/filtercheck/releases/latest";
    public static readonly Version CurrentVersion = new(0, 3, 4);

    public async Task<UpdateCheckResult> CheckForUpdatesAsync(CancellationToken ct = default)
    {
        try
        {
            using var client = new HttpClient { Timeout = TimeSpan.FromSeconds(10) };
            client.DefaultRequestHeaders.UserAgent.ParseAdd($"FilterCheck/{CurrentVersion}");
            client.DefaultRequestHeaders.Accept.ParseAdd("application/vnd.github+json");

            using var response = await client.GetAsync(LatestReleaseApiUrl, ct).ConfigureAwait(false);

            if (response.StatusCode == HttpStatusCode.NotFound)
            {
                return new UpdateCheckResult(
                    UpdateCheckStatus.NoReleaseYet,
                    CurrentVersion.ToString(),
                    $"{RepoUrl}/releases",
                    null,
                    null,
                    $"You're on v{CurrentVersion} (no GitHub release published yet).");
            }

            if (!response.IsSuccessStatusCode)
            {
                return new UpdateCheckResult(
                    UpdateCheckStatus.Error,
                    null,
                    null,
                    null,
                    null,
                    $"GitHub returned status {(int)response.StatusCode}. Please try again later.");
            }

            var json = await response.Content.ReadAsStringAsync(ct).ConfigureAwait(false);
            using var doc = JsonDocument.Parse(json);
            var root = doc.RootElement;

            var rawTag = root.TryGetProperty("tag_name", out var tagProp) ? tagProp.GetString() ?? "" : "";
            var releaseName = root.TryGetProperty("name", out var nameProp) ? nameProp.GetString() ?? "" : "";
            var releaseUrl = root.TryGetProperty("html_url", out var urlProp) ? urlProp.GetString() ?? $"{RepoUrl}/releases" : $"{RepoUrl}/releases";

            // Look for a Windows .exe setup asset in the release
            string? downloadUrl = null;
            string? fileName = null;
            if (root.TryGetProperty("assets", out var assetsProp) && assetsProp.ValueKind == JsonValueKind.Array)
            {
                foreach (var asset in assetsProp.EnumerateArray())
                {
                    var name = asset.TryGetProperty("name", out var n) ? n.GetString() ?? "" : "";
                    var dl = asset.TryGetProperty("browser_download_url", out var d) ? d.GetString() ?? "" : "";
                    if (name.EndsWith(".exe", StringComparison.OrdinalIgnoreCase) && !string.IsNullOrWhiteSpace(dl))
                    {
                        fileName = name;
                        downloadUrl = dl;
                        if (name.Contains("setup", StringComparison.OrdinalIgnoreCase))
                        {
                            break; // Prefer Setup installer if multiple .exe assets exist
                        }
                    }
                }
            }

            if (!TryExtractVersion(rawTag, out var latestVersion) &&
                !TryExtractVersion(releaseName, out latestVersion) &&
                !TryExtractVersion(fileName, out latestVersion))
            {
                return new UpdateCheckResult(
                    UpdateCheckStatus.Error,
                    rawTag,
                    releaseUrl,
                    null,
                    null,
                    $"Unable to parse latest release version ({rawTag}).");
            }

            if (latestVersion <= CurrentVersion)
            {
                return new UpdateCheckResult(
                    UpdateCheckStatus.UpToDate,
                    latestVersion.ToString(),
                    releaseUrl,
                    null,
                    null,
                    $"You're up to date (v{CurrentVersion}).");
            }

            return new UpdateCheckResult(
                UpdateCheckStatus.UpdateAvailable,
                latestVersion.ToString(),
                releaseUrl,
                downloadUrl,
                fileName,
                $"Version {latestVersion} is available!");
        }
        catch
        {
            return new UpdateCheckResult(
                UpdateCheckStatus.Error,
                null,
                null,
                null,
                null,
                "Could not reach GitHub. Check your internet connection and try again.");
        }
    }

    private static bool TryExtractVersion(string? input, [NotNullWhen(true)] out Version? version)
    {
        version = null;
        if (string.IsNullOrWhiteSpace(input)) return false;

        var match = Regex.Match(input, @"(?i)(?:^|[^0-9a-z])v?(\d+\.\d+(?:\.\d+){0,2})(?:$|[^0-9])");
        return match.Success && Version.TryParse(match.Groups[1].Value, out version);
    }

    public async Task<string> DownloadInstallerAsync(
        string downloadUrl,
        string fileName,
        IProgress<int>? progress = null,
        CancellationToken ct = default)
    {
        using var client = new HttpClient { Timeout = TimeSpan.FromMinutes(5) };
        client.DefaultRequestHeaders.UserAgent.ParseAdd($"FilterCheck/{CurrentVersion}");

        using var response = await client.GetAsync(downloadUrl, HttpCompletionOption.ResponseHeadersRead, ct).ConfigureAwait(false);
        response.EnsureSuccessStatusCode();

        var totalBytes = response.Content.Headers.ContentLength;
        var safeName = Path.GetFileName(string.IsNullOrWhiteSpace(fileName) ? "FilterCheck-Setup-Update.exe" : fileName);
        var tempPath = Path.Combine(Path.GetTempPath(), safeName);

        await using var contentStream = await response.Content.ReadAsStreamAsync(ct).ConfigureAwait(false);
        await using var fileStream = new FileStream(tempPath, FileMode.Create, FileAccess.Write, FileShare.None, 81920, useAsync: true);

        var buffer = new byte[81920];
        long totalRead = 0;
        int lastPercent = -1;
        int bytesRead;

        while ((bytesRead = await contentStream.ReadAsync(buffer, ct).ConfigureAwait(false)) > 0)
        {
            await fileStream.WriteAsync(buffer.AsMemory(0, bytesRead), ct).ConfigureAwait(false);
            totalRead += bytesRead;

            if (totalBytes.HasValue && totalBytes.Value > 0)
            {
                int percent = (int)Math.Clamp(totalRead * 100 / totalBytes.Value, 0, 100);
                if (percent != lastPercent)
                {
                    lastPercent = percent;
                    progress?.Report(percent);
                }
            }
        }

        progress?.Report(100);
        return tempPath;
    }
}
