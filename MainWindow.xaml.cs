using System.Collections.ObjectModel;
using System.Diagnostics;
using System.Globalization;
using System.Runtime.InteropServices;
using System.Windows;
using System.Windows.Controls;
using System.Windows.Input;
using System.Windows.Interop;
using System.Windows.Media;
using System.Windows.Shapes;
using System.Windows.Threading;
using FilterCheck.Models;
using FilterCheck.Services;
using Microsoft.Win32;

namespace FilterCheck;

public partial class MainWindow : Window
{
    private const int DWMWA_USE_IMMERSIVE_DARK_MODE = 20;
    private const int DWMWA_SYSTEMBACKDROP_TYPE = 38;
    private const int DWMSBT_MAINWINDOW = 2; // Mica
    private const int MaxCustomPerPage = 3;

    [DllImport("dwmapi.dll")]
    private static extern int DwmSetWindowAttribute(IntPtr hwnd, int attr, ref int attrValue, int attrSize);

    private readonly ConnectivityService _connectivity = new();
    private readonly SpeedTestService _speedTest = new();
    private readonly UpdateService _updater = new();
    private UpdateCheckResult? _latestUpdate;
    private bool _isUpdating;
    private AppSettings _settings = SettingsService.Load();
    private bool _isInitializingTheme;

    // Speed Test & Animated Camel state
    private SpeedTestRoute _speedRoute = SpeedTestRoute.RealNet;
    private CancellationTokenSource? _speedTestCts;
    private bool _speedTestRunning;
    private SpeedTestPhase _speedPhase = SpeedTestPhase.Idle;
    private double _targetGaugeMbps;
    private double _displayGaugeMbps;
    private readonly List<double> _speedChartSamples = [];
    private readonly DispatcherTimer _camelAnimTimer;
    private readonly Stopwatch _camelAnimSw = Stopwatch.StartNew();
    private double _lastAnimSec;
    private double _camelGaitPhase;
    private double _groundScrollX;

    private readonly ObservableCollection<ServerItem> _realNetServers =
    [
        new ServerItem { Host = "google.com", DisplayName = "google.com" },
        new ServerItem { Host = "microsoft.com", DisplayName = "microsoft.com" },
        new ServerItem { Host = "youtube.com", DisplayName = "youtube.com" },
        new ServerItem { Host = "telegram.me", DisplayName = "telegram.me" },
        new ServerItem { Host = "instagram.com", DisplayName = "instagram.com" },
        new ServerItem { Host = "github.com", DisplayName = "github.com" },
        new ServerItem { Host = "x.ai", DisplayName = "x.ai" },
        new ServerItem { Host = "fa.wikipedia.org", DisplayName = "fa.wikipedia.org" },
        new ServerItem { Host = "codm.activision.com", PingTargetOverride = "13.248.66.2", DisplayName = "COD:M Login🎮", ShowHostSubtitle = true },
        new ServerItem { Host = "pornhub.com", DisplayName = "pornhub.com" }
    ];

    private readonly ObservableCollection<ServerItem> _iranAccessServers =
    [
        new ServerItem { Host = "isna.ir", DisplayName = "isna.ir" },
        new ServerItem { Host = "irna.ir", DisplayName = "irna.ir" },
        new ServerItem { Host = "iran.ir", DisplayName = "iran.ir" },
        new ServerItem { Host = "firouzeh.com", DisplayName = "firouzeh.com" },
        new ServerItem { Host = "aparat.com", DisplayName = "aparat.com" },
        new ServerItem { Host = "bpm.shaparak.ir", DisplayName = "bpm.shaparak.ir" },
        new ServerItem { Host = "divar.ir", DisplayName = "divar.ir" },
        new ServerItem { Host = "digikala.com", DisplayName = "digikala.com" },
        new ServerItem { Host = "hooshang.ai", DisplayName = "hooshang.ai" }
    ];

    private readonly ObservableCollection<VodItem> _iranVods;

    private string _activePage = "overview";
    private bool _overviewChecking;
    private bool _realChecking;
    private bool _iranChecking;
    private bool _vodsChecking;
    private DateTime? _realLastChecked;
    private DateTime? _iranLastChecked;
    private DateTime? _vodsLastChecked;

    private string _currentIp = string.Empty;
    private bool _isIpHidden;

    public MainWindow()
    {
        _iranVods =
        [
            CreateVod("Filimo", "filimo.com", "dstream16.asset.filimo.com"),
            CreateVod("Namava", "namava.ir", null),
            CreateVod("Filmnet", "filmnet.ir", "edge-hkmhalf-02.filmnet.ir"),
            CreateVod("Aparat", "aparat.com", "hajifirouz24.asset.aparat.com"),
            CreateVod("Sheyda", "sheyda.tv", "cdn-me4.sheyda.tv"),
            CreateVod("Afarinak", "afarinak.com", "vod.afarinak.com"),
            CreateVod("Telewebion", "telewebion.ir", "archive-khayyam1204.telewebion.ir")
        ];

        InitializeComponent();
        LoadSavedCustomEntries();
        VodItemsControl.ItemsSource = _iranVods;

        ApplyTheme(ResolveIsDark());
        SyncThemeToggleControl();
        UpdateSpeedRouteUI();

        _camelAnimTimer = new DispatcherTimer(DispatcherPriority.Render)
        {
            Interval = TimeSpan.FromMilliseconds(16)
        };
        _camelAnimTimer.Tick += CamelAnimTimer_Tick;

        SystemEvents.UserPreferenceChanged += SystemEvents_UserPreferenceChanged;
        Closed += (_, _) =>
        {
            SystemEvents.UserPreferenceChanged -= SystemEvents_UserPreferenceChanged;
            _camelAnimTimer.Stop();
            _speedTestCts?.Cancel();
            _speedTestCts?.Dispose();
        };
    }

    private static VodItem CreateVod(string name, string websiteHost, string? cdnHost, bool isCustom = false)
    {
        var item = new VodItem
        {
            Name = name,
            Website = new ServerItem { Host = websiteHost, DisplayName = "Website" },
            Cdn = string.IsNullOrWhiteSpace(cdnHost)
                ? null
                : new ServerItem { Host = cdnHost, DisplayName = "CDN" },
            IsCustom = isCustom
        };
        item.AttachChildListeners();
        return item;
    }

    private void LoadSavedCustomEntries()
    {
        foreach (var entry in (_settings.CustomRealNet ?? []).Take(MaxCustomPerPage))
        {
            if (!string.IsNullOrWhiteSpace(entry.Tag) && !string.IsNullOrWhiteSpace(entry.Domain))
            {
                _realNetServers.Add(CreateCustomServerItem(entry.Tag, entry.Domain));
            }
        }

        foreach (var entry in (_settings.CustomIranAccess ?? []).Take(MaxCustomPerPage))
        {
            if (!string.IsNullOrWhiteSpace(entry.Tag) && !string.IsNullOrWhiteSpace(entry.Domain))
            {
                _iranAccessServers.Add(CreateCustomServerItem(entry.Tag, entry.Domain));
            }
        }

        foreach (var entry in (_settings.CustomIranVods ?? []).Take(MaxCustomPerPage))
        {
            if (!string.IsNullOrWhiteSpace(entry.Tag) && !string.IsNullOrWhiteSpace(entry.Domain))
            {
                _iranVods.Add(CreateVod(entry.Tag, entry.Domain, null, isCustom: true));
            }
        }
    }

    private static ServerItem CreateCustomServerItem(string tag, string domain)
    {
        return new ServerItem
        {
            Host = domain,
            DisplayName = tag,
            ShowHostSubtitle = true,
            IsCustom = true
        };
    }

    private static string NormalizeDomain(string raw)
    {
        var text = raw.Trim();
        if (text.StartsWith("https://", StringComparison.OrdinalIgnoreCase)) text = text[8..];
        else if (text.StartsWith("http://", StringComparison.OrdinalIgnoreCase)) text = text[7..];

        int slashIdx = text.IndexOf('/');
        if (slashIdx >= 0) text = text[..slashIdx];

        return text.Trim().TrimEnd('.').ToLowerInvariant();
    }

    private static bool IsValidDomainOrIp(string host)
    {
        if (string.IsNullOrWhiteSpace(host) || host.Length > 253 || host.Contains(' ')) return false;
        if (System.Net.IPAddress.TryParse(host, out _)) return true;
        return Uri.CheckHostName(host) == UriHostNameType.Dns && host.Contains('.');
    }

    private void Window_Loaded(object sender, RoutedEventArgs e)
    {
        ApplyMicaAndTitleBarTheme(ResolveIsDark());
        NavigateTo("overview");

        // Run Overview check immediately on startup; background-populate other sections cleanly
        _ = CheckOverviewAsync();
        _ = CheckServerSectionAsync("realnet");
        _ = CheckServerSectionAsync("iranaccess");
        _ = CheckVodsAsync();
    }

    private void SystemEvents_UserPreferenceChanged(object sender, UserPreferenceChangedEventArgs e)
    {
        if (e.Category == UserPreferenceCategory.General && _settings.Theme == "System")
        {
            Dispatcher.Invoke(() =>
            {
                bool dark = ResolveIsDark();
                ApplyTheme(dark);
                ApplyMicaAndTitleBarTheme(dark);
                SyncThemeToggleControl();
            });
        }
    }

    private bool ResolveIsDark()
    {
        if (string.Equals(_settings.Theme, "Dark", StringComparison.OrdinalIgnoreCase)) return true;
        if (string.Equals(_settings.Theme, "Light", StringComparison.OrdinalIgnoreCase)) return false;
        return IsSystemDarkTheme();
    }

    private static bool IsSystemDarkTheme()
    {
        try
        {
            using var key = Registry.CurrentUser.OpenSubKey(@"Software\Microsoft\Windows\CurrentVersion\Themes\Personalize");
            if (key?.GetValue("AppsUseLightTheme") is int value)
            {
                return value == 0;
            }
        }
        catch
        {
            // Default to light
        }
        return false;
    }

    private void SyncThemeToggleControl()
    {
        _isInitializingTheme = true;
        bool dark = ResolveIsDark();
        DarkThemeToggle.IsChecked = dark;
        DarkThemeToggleLabel.Text = dark ? "Dark" : "Light";
        _isInitializingTheme = false;
    }

    private void DarkThemeToggle_Changed(object sender, RoutedEventArgs e)
    {
        if (_isInitializingTheme) return;

        bool dark = DarkThemeToggle.IsChecked == true;
        _settings.Theme = dark ? "Dark" : "Light";
        SettingsService.Save(_settings);

        DarkThemeToggleLabel.Text = dark ? "Dark" : "Light";
        ApplyTheme(dark);
        ApplyMicaAndTitleBarTheme(dark);
    }

    private void ApplyMicaAndTitleBarTheme(bool dark)
    {
        var hwnd = new WindowInteropHelper(this).Handle;
        if (hwnd == IntPtr.Zero) return;

        int useDark = dark ? 1 : 0;
        _ = DwmSetWindowAttribute(hwnd, DWMWA_USE_IMMERSIVE_DARK_MODE, ref useDark, sizeof(int));

        int mica = DWMSBT_MAINWINDOW;
        int hr = DwmSetWindowAttribute(hwnd, DWMWA_SYSTEMBACKDROP_TYPE, ref mica, sizeof(int));

        Background = hr == 0
            ? Brushes.Transparent
            : new SolidColorBrush(dark
                ? Color.FromRgb(0x20, 0x20, 0x20)
                : Color.FromRgb(0xF3, 0xF3, 0xF3));
    }

    private void ApplyTheme(bool dark)
    {
        if (Application.Current is not null)
        {
            Application.Current.ThemeMode = dark ? ThemeMode.Dark : ThemeMode.Light;
        }

        SetBrush("FcLayerBg", dark ? "#732C2C2C" : "#B8FFFFFF");
        SetBrush("FcCardBg", dark ? "#0DFFFFFF" : "#D9FFFFFF");
        SetBrush("FcCardBgHover", dark ? "#16FFFFFF" : "#F5FFFFFF");
        SetBrush("FcCardStroke", dark ? "#14FFFFFF" : "#12000000");
        SetBrush("FcDividerStroke", dark ? "#16FFFFFF" : "#14000000");
        SetBrush("FcSubtleHover", dark ? "#0FFFFFFF" : "#0A000000");
        SetBrush("FcSubtlePressed", dark ? "#0AFFFFFF" : "#12000000");
        SetBrush("FcTextPrimary", dark ? "#FFFFFF" : "#1A1A1A");
        SetBrush("FcTextSecondary", dark ? "#C7FFFFFF" : "#5C5C5C");
        SetBrush("FcTextTertiary", dark ? "#8AFFFFFF" : "#767676");
        SetBrush("FcAccent", dark ? "#60CDFF" : "#005FB8");
        SetBrush("FcAccentHover", dark ? "#74D3FF" : "#196EBF");
        SetBrush("FcAccentPressed", dark ? "#4CC2F7" : "#327EC7");
        SetBrush("FcAccentText", dark ? "#001C30" : "#FFFFFF");
        SetBrush("FcOnline", dark ? "#6CCB5F" : "#0F7B0F");
        SetBrush("FcOnlineBg", dark ? "#296CCB5F" : "#DFF6DD");
        SetBrush("FcOffline", dark ? "#FF99A4" : "#C42B1C");
        SetBrush("FcOfflineBg", dark ? "#29FF99A4" : "#FDE7E9");
        SetBrush("FcOrange", dark ? "#FFB900" : "#D96B00");
        SetBrush("FcOrangeBg", dark ? "#29FFB900" : "#FFF0DB");
        SetBrush("FcTesting", dark ? "#FCE100" : "#9D5D00");
        SetBrush("FcTestingBg", dark ? "#24FCE100" : "#FFF4CE");
    }

    private void SetBrush(string key, string hex)
    {
        Resources[key] = new SolidColorBrush((Color)ColorConverter.ConvertFromString(hex));
    }

    private void Window_SizeChanged(object sender, SizeChangedEventArgs e)
    {
        bool compact = ActualWidth < 700;
        NavColumn.Width = new GridLength(compact ? 64 : 228);

        var labelVis = compact ? Visibility.Collapsed : Visibility.Visible;
        OverviewLabel.Visibility = labelVis;
        RealNetLabel.Visibility = labelVis;
        RealNetBadgeBorder.Visibility = labelVis;
        IranAccessLabel.Visibility = labelVis;
        IranAccessBadgeBorder.Visibility = labelVis;
        IranVodsLabel.Visibility = labelVis;
        IranVodsBadgeBorder.Visibility = labelVis;
        SpeedTestLabel.Visibility = labelVis;
        SettingsLabel.Visibility = labelVis;
        AboutLabel.Visibility = labelVis;
        NavFooterText.Visibility = labelVis;

        OverviewHeroGrid.Columns = compact ? 1 : 2;
        SummaryGrid.Columns = compact ? 1 : 3;
        VodsSummaryGrid.Columns = compact ? 1 : 3;
        SpeedMetricsGrid.Columns = compact ? 2 : 4;
    }

    // Navigation handlers
    private void NavOverview_Click(object sender, RoutedEventArgs e) => NavigateTo("overview");
    private void NavRealNet_Click(object sender, RoutedEventArgs e) => NavigateTo("realnet");
    private void NavIranAccess_Click(object sender, RoutedEventArgs e) => NavigateTo("iranaccess");
    private void NavIranVods_Click(object sender, RoutedEventArgs e) => NavigateTo("iranvods");
    private void NavSpeedTest_Click(object sender, RoutedEventArgs e) => NavigateTo("speedtest");
    private void NavSettings_Click(object sender, RoutedEventArgs e) => NavigateTo("settings");
    private void NavAbout_Click(object sender, RoutedEventArgs e) => NavigateTo("about");

    private void NavigateTo(string pageId)
    {
        _activePage = pageId;

        OverviewPanel.Visibility = pageId == "overview" ? Visibility.Visible : Visibility.Collapsed;
        ServerListPanel.Visibility = (pageId == "realnet" || pageId == "iranaccess") ? Visibility.Visible : Visibility.Collapsed;
        IranVodsPanel.Visibility = pageId == "iranvods" ? Visibility.Visible : Visibility.Collapsed;
        SpeedTestPanel.Visibility = pageId == "speedtest" ? Visibility.Visible : Visibility.Collapsed;
        SettingsPanel.Visibility = pageId == "settings" ? Visibility.Visible : Visibility.Collapsed;
        AboutPanel.Visibility = pageId == "about" ? Visibility.Visible : Visibility.Collapsed;

        SetNavItemState(NavOverviewBtn, OverviewPill, OverviewIcon, OverviewLabel, pageId == "overview");
        SetNavItemState(NavRealNetBtn, RealNetPill, RealNetIcon, RealNetLabel, pageId == "realnet");
        SetNavItemState(NavIranAccessBtn, IranAccessPill, IranAccessIcon, IranAccessLabel, pageId == "iranaccess");
        SetNavItemState(NavIranVodsBtn, IranVodsPill, IranVodsIcon, IranVodsLabel, pageId == "iranvods");
        SetNavItemState(NavSpeedTestBtn, SpeedTestPill, SpeedTestIcon, SpeedTestLabel, pageId == "speedtest");
        SetNavItemState(NavSettingsBtn, SettingsPill, SettingsIcon, SettingsLabel, pageId == "settings");
        SetNavItemState(NavAboutBtn, AboutPill, AboutIcon, AboutLabel, pageId == "about");

        Title = pageId switch
        {
            "overview" => "Overview — FilterCheck",
            "realnet" => "RealNet — FilterCheck",
            "iranaccess" => "IranAccess — FilterCheck",
            "iranvods" => "Iran VODs — FilterCheck",
            "speedtest" => "Speed Test — FilterCheck",
            "settings" => "Settings — FilterCheck",
            "about" => "About — FilterCheck",
            _ => "FilterCheck"
        };

        if (pageId == "speedtest")
        {
            _lastAnimSec = _camelAnimSw.Elapsed.TotalSeconds;
            if (!_camelAnimTimer.IsEnabled) _camelAnimTimer.Start();
            CenterCamelOnStage();
        }
        else
        {
            if (_camelAnimTimer.IsEnabled) _camelAnimTimer.Stop();
        }

        if (pageId == "realnet")
        {
            PageTitleText.Text = "RealNet";
            PageSubtitleText.Text = "Global internet & services reachability and latency";
            ServerItemsControl.ItemsSource = _realNetServers;
            HideAddServerForm();
            UpdateServerSummaryUI();
        }
        else if (pageId == "iranaccess")
        {
            PageTitleText.Text = "IranAccess";
            PageSubtitleText.Text = "Domestic Iranian services connectivity and latency";
            ServerItemsControl.ItemsSource = _iranAccessServers;
            HideAddServerForm();
            UpdateServerSummaryUI();
        }
        else if (pageId == "iranvods")
        {
            HideAddVodForm();
            UpdateVodsSummaryUI();
        }
    }

    private static void SetNavItemState(Button btn, Border pill, Path icon, TextBlock label, bool isActive)
    {
        pill.Visibility = isActive ? Visibility.Visible : Visibility.Hidden;
        label.FontWeight = isActive ? FontWeights.SemiBold : FontWeights.Normal;
        icon.SetResourceReference(Shape.FillProperty, isActive ? "FcAccent" : "FcTextSecondary");

        if (isActive)
        {
            btn.SetResourceReference(BackgroundProperty, "FcSubtleHover");
        }
        else
        {
            btn.Background = Brushes.Transparent;
        }
    }

    // =========================================================================
    // OVERVIEW PAGE LOGIC (Green / Orange / Red Camels + IP/Location)
    // =========================================================================

    private async void OverviewRefresh_Click(object sender, RoutedEventArgs e)
    {
        await CheckOverviewAsync();
    }

    private async Task CheckOverviewAsync()
    {
        if (_overviewChecking) return;
        _overviewChecking = true;
        OverviewRefreshBtn.IsEnabled = false;
        OverviewRefreshLabel.Text = "Checking...";

        SetCamelCard(InternetCamelBadge, InternetCamelPath, "orange", InternetStatusTitle, "Checking...", InternetStatusDesc, "Testing basic internet connectivity");
        SetCamelCard(RealNetCamelBadge, RealNetCamelPath, "orange", RealNetStatusTitle, "Checking...", RealNetStatusDesc, "Testing unrestricted global reachability");
        SetAiSanctionCard("checking", "Checking...", "Testing Antigravity, Gemini & Flow for 403 sanctions");

        IpAddressText.Text = "Detecting...";
        IpLocationText.Text = "Locating network...";
        IpIspText.Text = string.Empty;

        var basicTask = Task.WhenAll(
            _connectivity.CheckHostAsync("google.com"),
            _connectivity.CheckHostAsync("microsoft.com"));

        var realTask = Task.WhenAll(
            _connectivity.CheckHostAsync("pornhub.com"),
            _connectivity.CheckHostAsync("x.com"));

        var aiTargets = new (string Label, string Url)[]
        {
            ("Antigravity", "https://antigravity.google.com/"),
            ("Gemini", "https://gemini.google.com/"),
            ("Flow", "https://flow.google.com/")
        };
        var aiSanctionTask = Task.WhenAll(
            aiTargets.Select(t => _connectivity.CheckAiSanctionAsync(t.Url)));

        var ipTask = _connectivity.GetNetworkIdentityAsync();

        // Update each card as soon as its check finishes
        _ = basicTask.ContinueWith(t =>
        {
            var results = t.Result;
            int onlineCount = results.Count(r => r.IsOnline);
            Dispatcher.Invoke(() =>
            {
                if (onlineCount == 2)
                {
                    SetCamelCard(InternetCamelBadge, InternetCamelPath, "green", InternetStatusTitle, "Connected", InternetStatusDesc, "Your internet connection is online");
                }
                else if (onlineCount == 1)
                {
                    SetCamelCard(InternetCamelBadge, InternetCamelPath, "orange", InternetStatusTitle, "Partial", InternetStatusDesc, "Limited basic internet reachability");
                }
                else
                {
                    SetCamelCard(InternetCamelBadge, InternetCamelPath, "red", InternetStatusTitle, "Offline", InternetStatusDesc, "No basic internet connection detected");
                }
            });
        });

        _ = realTask.ContinueWith(t =>
        {
            var results = t.Result;
            int onlineCount = results.Count(r => r.IsOnline);
            Dispatcher.Invoke(() =>
            {
                if (onlineCount == 2)
                {
                    SetCamelCard(RealNetCamelBadge, RealNetCamelPath, "green", RealNetStatusTitle, "Unrestricted", RealNetStatusDesc, "You have open, unfiltered internet access");
                }
                else if (onlineCount == 1)
                {
                    SetCamelCard(RealNetCamelBadge, RealNetCamelPath, "orange", RealNetStatusTitle, "Partial", RealNetStatusDesc, "Some restricted routes are reachable");
                }
                else
                {
                    SetCamelCard(RealNetCamelBadge, RealNetCamelPath, "red", RealNetStatusTitle, "Filtered", RealNetStatusDesc, "Global routes appear censored or blocked");
                }
            });
        });

        _ = aiSanctionTask.ContinueWith(t =>
        {
            var results = t.Result;
            int cleanCount = results.Count(r => r.Status == AiSanctionStatus.Clean);
            int restrictedCount = results.Count(r => r.Status == AiSanctionStatus.Restricted403);

            var restrictedNames = aiTargets
                .Zip(results, (target, res) => (target.Label, res.Status))
                .Where(x => x.Status == AiSanctionStatus.Restricted403)
                .Select(x => x.Label)
                .ToList();

            Dispatcher.Invoke(() =>
            {
                if (restrictedCount > 0)
                {
                    var affected = string.Join(", ", restrictedNames);
                    SetAiSanctionCard(
                        "restricted",
                        "Restricted 403",
                        $"403 restriction detected on {affected} ({cleanCount}/{results.Length} clean)");
                }
                else if (cleanCount == results.Length)
                {
                    SetAiSanctionCard(
                        "clean",
                        "Clean AI OK",
                        "Antigravity, Gemini & Flow are all clean and accessible");
                }
                else if (cleanCount >= 2)
                {
                    SetAiSanctionCard(
                        "clean",
                        "Clean AI OK",
                        $"{cleanCount}/{results.Length} AI endpoints are clean and accessible");
                }
                else
                {
                    SetAiSanctionCard(
                        "offline",
                        "Offline",
                        "Antigravity, Gemini & Flow are unreachable or blocked");
                }
            });
        });

        _ = ipTask.ContinueWith(t =>
        {
            var identity = t.Result;
            Dispatcher.Invoke(() =>
            {
                _currentIp = identity.Success ? identity.IpAddress : string.Empty;
                RenderIpDisplay();
                IpLocationText.Text = identity.Location;
                IpIspText.Text = string.IsNullOrWhiteSpace(identity.Isp) ? string.Empty : $"•  {identity.Isp}";
            });
        });

        await Task.WhenAll(basicTask, realTask, aiSanctionTask, ipTask);

        _overviewChecking = false;
        OverviewRefreshBtn.IsEnabled = true;
        OverviewRefreshLabel.Text = "Refresh";
    }

    private static void SetCamelCard(
        Border badge,
        Path camelPath,
        string colorState,
        TextBlock titleBlock,
        string title,
        TextBlock descBlock,
        string desc)
    {
        var (fgKey, bgKey) = colorState switch
        {
            "green" => ("FcOnline", "FcOnlineBg"),
            "red" => ("FcOffline", "FcOfflineBg"),
            _ => ("FcOrange", "FcOrangeBg")
        };

        badge.SetResourceReference(Border.BackgroundProperty, bgKey);
        camelPath.SetResourceReference(Shape.FillProperty, fgKey);
        titleBlock.Text = title;
        descBlock.Text = desc;
    }

    private void SetAiSanctionCard(string state, string title, string desc)
    {
        switch (state)
        {
            case "clean":
                AiSanctionCamelBadge.SetResourceReference(Border.BackgroundProperty, "FcOnlineBg");
                AiCamelStandingPath.SetResourceReference(Shape.FillProperty, "FcOnline");
                AiCamelCrown.Visibility = Visibility.Visible;
                AiCamelStandingGroup.Visibility = Visibility.Visible;
                AiCamelSeatedGroup.Visibility = Visibility.Collapsed;
                break;

            case "offline":
                AiSanctionCamelBadge.SetResourceReference(Border.BackgroundProperty, "FcOfflineBg");
                AiCamelStandingPath.SetResourceReference(Shape.FillProperty, "FcOffline");
                AiCamelCrown.Visibility = Visibility.Collapsed;
                AiCamelStandingGroup.Visibility = Visibility.Visible;
                AiCamelSeatedGroup.Visibility = Visibility.Collapsed;
                break;

            default: // "restricted" or "checking" -> orange seated camel
                AiSanctionCamelBadge.SetResourceReference(Border.BackgroundProperty, "FcOrangeBg");
                AiCamelSeatedPath.SetResourceReference(Shape.FillProperty, "FcOrange");
                AiCamelSeatedLegs.SetResourceReference(Shape.FillProperty, "FcOrange");
                AiCamelStandingGroup.Visibility = Visibility.Collapsed;
                AiCamelSeatedGroup.Visibility = Visibility.Visible;
                break;
        }

        AiSanctionStatusTitle.Text = title;
        AiSanctionStatusDesc.Text = desc;
    }

    private void RenderIpDisplay()
    {
        if (string.IsNullOrWhiteSpace(_currentIp))
        {
            IpAddressText.Text = "Unavailable";
            return;
        }
        IpAddressText.Text = _isIpHidden ? "•••.•••.•••.•••" : _currentIp;
    }

    private void ToggleIpVisibility_Click(object sender, RoutedEventArgs e)
    {
        _isIpHidden = !_isIpHidden;
        ToggleIpVisibilityBtn.Content = _isIpHidden ? "Show IP" : "Hide IP";
        RenderIpDisplay();
    }

    private async void CopyIp_Click(object sender, RoutedEventArgs e)
    {
        if (string.IsNullOrWhiteSpace(_currentIp)) return;
        try
        {
            Clipboard.SetText(_currentIp);
            CopyIpBtn.Content = "Copied";
            await Task.Delay(1400);
            CopyIpBtn.Content = "Copy IP";
        }
        catch
        {
            // Ignore clipboard contention
        }
    }

    // =========================================================================
    // REALNET & IRANACCESS LOGIC
    // =========================================================================

    private async void CheckAll_Click(object sender, RoutedEventArgs e)
    {
        if (_activePage == "realnet" || _activePage == "iranaccess")
        {
            await CheckServerSectionAsync(_activePage);
        }
    }

    private async void RowRefresh_Click(object sender, RoutedEventArgs e)
    {
        if (sender is Button { Tag: ServerItem item })
        {
            item.Status = ServerStatus.Testing;
            item.PingMs = null;
            UpdateServerSummaryUI();

            var result = await _connectivity.CheckHostAsync(item.EffectivePingTarget);
            item.RecordResult(result.IsOnline, result.PingMs);

            if (_activePage == "realnet") _realLastChecked = DateTime.Now;
            else if (_activePage == "iranaccess") _iranLastChecked = DateTime.Now;

            UpdateServerSummaryUI();
        }
    }

    private async Task CheckServerSectionAsync(string sectionId)
    {
        bool isReal = sectionId == "realnet";
        if ((isReal && _realChecking) || (!isReal && _iranChecking)) return;

        if (isReal) _realChecking = true;
        else _iranChecking = true;

        var servers = isReal ? _realNetServers : _iranAccessServers;
        foreach (var srv in servers)
        {
            srv.Status = ServerStatus.Testing;
            srv.PingMs = null;
        }
        UpdateServerSummaryUI();

        var tasks = servers.Select(async srv =>
        {
            var result = await _connectivity.CheckHostAsync(srv.EffectivePingTarget);
            Dispatcher.Invoke(() =>
            {
                srv.RecordResult(result.IsOnline, result.PingMs);
                UpdateServerSummaryUI();
            });
        });

        await Task.WhenAll(tasks);

        if (isReal)
        {
            _realChecking = false;
            _realLastChecked = DateTime.Now;
        }
        else
        {
            _iranChecking = false;
            _iranLastChecked = DateTime.Now;
        }

        UpdateServerSummaryUI();
    }

    private void UpdateServerSummaryUI()
    {
        UpdateServerBadge(_realNetServers, RealNetBadgeText);
        UpdateServerBadge(_iranAccessServers, IranAccessBadgeText);

        if (_activePage != "realnet" && _activePage != "iranaccess") return;

        bool isReal = _activePage == "realnet";
        var servers = isReal ? _realNetServers : _iranAccessServers;
        bool isChecking = isReal ? _realChecking : _iranChecking;
        DateTime? lastChecked = isReal ? _realLastChecked : _iranLastChecked;

        CheckAllBtn.IsEnabled = !isChecking;
        CheckAllLabel.Text = isChecking ? "Testing..." : "Check All";

        int customCount = servers.Count(s => s.IsCustom);
        ShowAddServerBtn.IsEnabled = customCount < MaxCustomPerPage;
        ShowAddServerLabel.Text = customCount >= MaxCustomPerPage ? $"Add ({MaxCustomPerPage}/{MaxCustomPerPage})" : "Add";

        ApplySummaryMetrics(servers, lastChecked, SummaryOnlineText, SummaryDot, SummaryAvgPingText, SummaryLastCheckedText);
    }

    private void ShowAddServer_Click(object sender, RoutedEventArgs e)
    {
        if (AddServerFormCard.Visibility == Visibility.Visible)
        {
            HideAddServerForm();
            return;
        }
        AddServerTagBox.Text = string.Empty;
        AddServerDomainBox.Text = string.Empty;
        AddServerErrorText.Visibility = Visibility.Collapsed;
        AddServerFormCard.Visibility = Visibility.Visible;
        AddServerTagBox.Focus();
    }

    private void CancelAddServer_Click(object sender, RoutedEventArgs e) => HideAddServerForm();

    private void HideAddServerForm()
    {
        AddServerFormCard.Visibility = Visibility.Collapsed;
        AddServerErrorText.Visibility = Visibility.Collapsed;
    }

    private void AddServerInput_KeyDown(object sender, KeyEventArgs e)
    {
        if (e.Key == Key.Enter)
        {
            ConfirmAddServer_Click(sender, e);
        }
        else if (e.Key == Key.Escape)
        {
            HideAddServerForm();
        }
    }

    private async void ConfirmAddServer_Click(object sender, RoutedEventArgs e)
    {
        if (_activePage != "realnet" && _activePage != "iranaccess") return;

        var servers = _activePage == "realnet" ? _realNetServers : _iranAccessServers;
        var savedList = _activePage == "realnet" ? _settings.CustomRealNet : _settings.CustomIranAccess;

        if (servers.Count(s => s.IsCustom) >= MaxCustomPerPage)
        {
            ShowServerFormError($"You can add up to {MaxCustomPerPage} custom servers on this page.");
            return;
        }

        string tag = AddServerTagBox.Text.Trim();
        string domain = NormalizeDomain(AddServerDomainBox.Text);

        if (string.IsNullOrWhiteSpace(tag))
        {
            ShowServerFormError("Please enter a tag name.");
            AddServerTagBox.Focus();
            return;
        }

        if (!IsValidDomainOrIp(domain))
        {
            ShowServerFormError("Please enter a valid domain (e.g. example.com) or IP address.");
            AddServerDomainBox.Focus();
            return;
        }

        var item = CreateCustomServerItem(tag, domain);
        servers.Add(item);
        savedList.Add(new CustomServerEntry { Tag = tag, Domain = domain });
        SettingsService.Save(_settings);

        HideAddServerForm();
        UpdateServerSummaryUI();

        var result = await _connectivity.CheckHostAsync(item.EffectivePingTarget);
        item.RecordResult(result.IsOnline, result.PingMs);
        UpdateServerSummaryUI();
    }

    private void ShowServerFormError(string message)
    {
        AddServerErrorText.Text = message;
        AddServerErrorText.Visibility = Visibility.Visible;
    }

    private void RowRemove_Click(object sender, RoutedEventArgs e)
    {
        if (sender is not Button { Tag: ServerItem item } || !item.IsCustom) return;

        bool isReal = _activePage == "realnet";
        var servers = isReal ? _realNetServers : _iranAccessServers;
        var savedList = isReal ? _settings.CustomRealNet : _settings.CustomIranAccess;

        servers.Remove(item);
        var match = savedList.FirstOrDefault(x =>
            string.Equals(x.Tag, item.DisplayName, StringComparison.Ordinal) &&
            string.Equals(x.Domain, item.Host, StringComparison.OrdinalIgnoreCase));
        if (match is not null)
        {
            savedList.Remove(match);
            SettingsService.Save(_settings);
        }

        UpdateServerSummaryUI();
    }

    private static void UpdateServerBadge(ObservableCollection<ServerItem> servers, TextBlock badge)
    {
        bool anyDone = servers.Any(s => s.Status != ServerStatus.Testing);
        int online = servers.Count(s => s.Status == ServerStatus.Online);
        badge.Text = anyDone ? $"{online}/{servers.Count}" : servers.Count.ToString();
    }

    // =========================================================================
    // IRAN VODS LOGIC (Website + CDN per VOD)
    // =========================================================================

    private async void VodsCheckAll_Click(object sender, RoutedEventArgs e)
    {
        await CheckVodsAsync();
    }

    private async void VodRefresh_Click(object sender, RoutedEventArgs e)
    {
        if (sender is Button { Tag: VodItem vod })
        {
            var endpoints = vod.AllEndpoints().ToList();
            foreach (var ep in endpoints)
            {
                ep.Status = ServerStatus.Testing;
                ep.PingMs = null;
            }
            UpdateVodsSummaryUI();

            await Task.WhenAll(endpoints.Select(async ep =>
            {
                var result = await _connectivity.CheckHostAsync(ep.EffectivePingTarget);
                Dispatcher.Invoke(() =>
                {
                    ep.RecordResult(result.IsOnline, result.PingMs);
                    UpdateVodsSummaryUI();
                });
            }));

            _vodsLastChecked = DateTime.Now;
            UpdateVodsSummaryUI();
        }
    }

    private async Task CheckVodsAsync()
    {
        if (_vodsChecking) return;
        _vodsChecking = true;

        var allEndpoints = _iranVods.SelectMany(v => v.AllEndpoints()).ToList();
        foreach (var ep in allEndpoints)
        {
            ep.Status = ServerStatus.Testing;
            ep.PingMs = null;
        }
        UpdateVodsSummaryUI();

        await Task.WhenAll(allEndpoints.Select(async ep =>
        {
            var result = await _connectivity.CheckHostAsync(ep.EffectivePingTarget);
            Dispatcher.Invoke(() =>
            {
                ep.RecordResult(result.IsOnline, result.PingMs);
                UpdateVodsSummaryUI();
            });
        }));

        _vodsChecking = false;
        _vodsLastChecked = DateTime.Now;
        UpdateVodsSummaryUI();
    }

    private void UpdateVodsSummaryUI()
    {
        var allEndpoints = _iranVods.SelectMany(v => v.AllEndpoints()).ToList();
        int onlineVods = _iranVods.Count(v => v.Website.Status == ServerStatus.Online);
        bool anyDone = allEndpoints.Any(e => e.Status != ServerStatus.Testing);
        IranVodsBadgeText.Text = anyDone ? $"{onlineVods}/{_iranVods.Count}" : _iranVods.Count.ToString();

        VodsCheckAllBtn.IsEnabled = !_vodsChecking;
        VodsCheckAllLabel.Text = _vodsChecking ? "Testing..." : "Check All";

        int customVodCount = _iranVods.Count(v => v.IsCustom);
        ShowAddVodBtn.IsEnabled = customVodCount < MaxCustomPerPage;
        ShowAddVodLabel.Text = customVodCount >= MaxCustomPerPage ? $"Add ({MaxCustomPerPage}/{MaxCustomPerPage})" : "Add";

        ApplySummaryMetrics(allEndpoints, _vodsLastChecked, VodsSummaryOnlineText, VodsSummaryDot, VodsSummaryAvgPingText, VodsSummaryLastCheckedText);
    }

    private void ShowAddVod_Click(object sender, RoutedEventArgs e)
    {
        if (AddVodFormCard.Visibility == Visibility.Visible)
        {
            HideAddVodForm();
            return;
        }
        AddVodTagBox.Text = string.Empty;
        AddVodDomainBox.Text = string.Empty;
        AddVodErrorText.Visibility = Visibility.Collapsed;
        AddVodFormCard.Visibility = Visibility.Visible;
        AddVodTagBox.Focus();
    }

    private void CancelAddVod_Click(object sender, RoutedEventArgs e) => HideAddVodForm();

    private void HideAddVodForm()
    {
        AddVodFormCard.Visibility = Visibility.Collapsed;
        AddVodErrorText.Visibility = Visibility.Collapsed;
    }

    private void AddVodInput_KeyDown(object sender, KeyEventArgs e)
    {
        if (e.Key == Key.Enter)
        {
            ConfirmAddVod_Click(sender, e);
        }
        else if (e.Key == Key.Escape)
        {
            HideAddVodForm();
        }
    }

    private async void ConfirmAddVod_Click(object sender, RoutedEventArgs e)
    {
        if (_iranVods.Count(v => v.IsCustom) >= MaxCustomPerPage)
        {
            ShowVodFormError($"You can add up to {MaxCustomPerPage} custom VODs.");
            return;
        }

        string tag = AddVodTagBox.Text.Trim();
        string domain = NormalizeDomain(AddVodDomainBox.Text);

        if (string.IsNullOrWhiteSpace(tag))
        {
            ShowVodFormError("Please enter a tag name.");
            AddVodTagBox.Focus();
            return;
        }

        if (!IsValidDomainOrIp(domain))
        {
            ShowVodFormError("Please enter a valid domain (e.g. vod.ir) or IP address.");
            AddVodDomainBox.Focus();
            return;
        }

        var vod = CreateVod(tag, domain, null, isCustom: true);
        _iranVods.Add(vod);
        _settings.CustomIranVods.Add(new CustomServerEntry { Tag = tag, Domain = domain });
        SettingsService.Save(_settings);

        HideAddVodForm();
        UpdateVodsSummaryUI();

        var result = await _connectivity.CheckHostAsync(vod.Website.EffectivePingTarget);
        vod.Website.RecordResult(result.IsOnline, result.PingMs);
        UpdateVodsSummaryUI();
    }

    private void ShowVodFormError(string message)
    {
        AddVodErrorText.Text = message;
        AddVodErrorText.Visibility = Visibility.Visible;
    }

    private void VodRemove_Click(object sender, RoutedEventArgs e)
    {
        if (sender is not Button { Tag: VodItem vod } || !vod.IsCustom) return;

        _iranVods.Remove(vod);
        var match = _settings.CustomIranVods.FirstOrDefault(x =>
            string.Equals(x.Tag, vod.Name, StringComparison.Ordinal) &&
            string.Equals(x.Domain, vod.Website.Host, StringComparison.OrdinalIgnoreCase));
        if (match is not null)
        {
            _settings.CustomIranVods.Remove(match);
            SettingsService.Save(_settings);
        }

        UpdateVodsSummaryUI();
    }

    private static void ApplySummaryMetrics(
        IReadOnlyCollection<ServerItem> items,
        DateTime? lastChecked,
        TextBlock onlineText,
        Ellipse dot,
        TextBlock avgPingText,
        TextBlock lastCheckedText)
    {
        int total = items.Count;
        int online = items.Count(s => s.Status == ServerStatus.Online);
        int testing = items.Count(s => s.Status == ServerStatus.Testing);

        if (testing == total)
        {
            onlineText.Text = "Testing...";
            dot.SetResourceReference(Shape.FillProperty, "FcTesting");
        }
        else
        {
            onlineText.Text = $"{online} / {total} Online";
            string dotKey = testing > 0
                ? "FcTesting"
                : online == total
                    ? "FcOnline"
                    : online == 0
                        ? "FcOffline"
                        : "FcOrange";
            dot.SetResourceReference(Shape.FillProperty, dotKey);
        }

        var validPings = items
            .Where(s => s.Status == ServerStatus.Online && s.PingMs.HasValue)
            .Select(s => s.PingMs!.Value)
            .ToList();

        avgPingText.Text = validPings.Count > 0
            ? $"{Math.Round(validPings.Average())} ms"
            : "-- ms";

        lastCheckedText.Text = lastChecked.HasValue
            ? lastChecked.Value.ToString("HH:mm:ss")
            : "--:--:--";
    }

    // =========================================================================
    // SPEED TEST PAGE LOGIC (RealNet / IranAccess + Gauge + Animated Camel)
    // =========================================================================

    private void SpeedRouteRealNet_Click(object sender, RoutedEventArgs e)
    {
        if (_speedTestRunning || _speedRoute == SpeedTestRoute.RealNet) return;
        _speedRoute = SpeedTestRoute.RealNet;
        UpdateSpeedRouteUI();
        ResetSpeedTestDisplay();
    }

    private void SpeedRouteIran_Click(object sender, RoutedEventArgs e)
    {
        if (_speedTestRunning || _speedRoute == SpeedTestRoute.IranAccess) return;
        _speedRoute = SpeedTestRoute.IranAccess;
        UpdateSpeedRouteUI();
        ResetSpeedTestDisplay();
    }

    private void UpdateSpeedRouteUI()
    {
        bool isReal = _speedRoute == SpeedTestRoute.RealNet;

        if (isReal)
        {
            SpeedRouteRealNetBtn.SetResourceReference(BackgroundProperty, "FcAccent");
            SpeedRouteRealNetBtn.SetResourceReference(ForegroundProperty, "FcAccentText");
            RouteRealNetDot.SetResourceReference(Shape.FillProperty, "FcAccentText");

            SpeedRouteIranBtn.Background = Brushes.Transparent;
            SpeedRouteIranBtn.SetResourceReference(ForegroundProperty, "FcTextSecondary");
            RouteIranDot.SetResourceReference(Shape.FillProperty, "FcOrange");
        }
        else
        {
            SpeedRouteIranBtn.SetResourceReference(BackgroundProperty, "FcOrange");
            SpeedRouteIranBtn.Foreground = Brushes.White;
            RouteIranDot.Fill = Brushes.White;

            SpeedRouteRealNetBtn.Background = Brushes.Transparent;
            SpeedRouteRealNetBtn.SetResourceReference(ForegroundProperty, "FcTextSecondary");
            RouteRealNetDot.SetResourceReference(Shape.FillProperty, "FcAccent");
        }

        var (name, host) = SpeedTestService.GetDefaultServerPreview(_speedRoute);
        SpeedServerNameText.Text = name;
        SpeedServerHostText.Text = $"  •  {host}";
    }

    private void ResetSpeedTestDisplay()
    {
        _speedPhase = SpeedTestPhase.Idle;
        _targetGaugeMbps = 0;
        _displayGaugeMbps = 0;
        _speedChartSamples.Clear();
        RedrawSpeedChart();
        UpdateSpeedGaugeArc(0);

        SpeedPhaseText.Text = "Ready to test";
        SpeedPhaseDot.SetResourceReference(Shape.FillProperty, _speedRoute == SpeedTestRoute.RealNet ? "FcAccent" : "FcOrange");
        SpeedGaugePhaseTag.Text = "READY";
        SpeedGaugeValueText.Text = "0.0";
        SpeedGraphTitle.Text = "Live Throughput Curve";
        SpeedGraphPeakText.Text = string.Empty;
        SpeedErrorText.Visibility = Visibility.Collapsed;
        SpeedErrorText.Text = string.Empty;

        SpeedDownloadValueText.Text = "--";
        SpeedDownloadSubText.Text = "Peak: --";
        SpeedUploadValueText.Text = "--";
        SpeedUploadSubText.Text = "Peak: --";
        SpeedPingValueText.Text = "--";
        SpeedPingSubText.Text = "Latency";
        SpeedJitterValueText.Text = "--";
        SpeedJitterSubText.Text = "Stability";

        HighlightSpeedMetricCard(SpeedTestPhase.Idle);
        SetCamelRunningPose(false);
        SpeedCamelMoodText.Text = "Camel is resting on the dunes";
    }

    private async void SpeedStartStop_Click(object sender, RoutedEventArgs e)
    {
        if (_speedTestRunning)
        {
            _speedTestCts?.Cancel();
            return;
        }

        _speedTestRunning = true;
        _speedTestCts?.Dispose();
        _speedTestCts = new CancellationTokenSource();

        SpeedRouteRealNetBtn.IsEnabled = false;
        SpeedRouteIranBtn.IsEnabled = false;
        SpeedStartStopLabel.Text = "Stop Test";
        SpeedStartStopIcon.Data = Geometry.Parse("M3,3 H13 V13 H3 Z");
        SpeedErrorText.Visibility = Visibility.Collapsed;

        // Reset metrics for fresh run
        _targetGaugeMbps = 0;
        _displayGaugeMbps = 0;
        _speedChartSamples.Clear();
        RedrawSpeedChart();
        SpeedDownloadValueText.Text = "--";
        SpeedDownloadSubText.Text = "Peak: --";
        SpeedUploadValueText.Text = "--";
        SpeedUploadSubText.Text = "Peak: --";
        SpeedPingValueText.Text = "--";
        SpeedPingSubText.Text = "Measuring...";
        SpeedJitterValueText.Text = "--";
        SpeedJitterSubText.Text = "Measuring...";

        // Camel stands up and starts walking!
        SetCamelRunningPose(true);
        SpeedCamelMoodText.Text = "Camel is warming up on the trail...";

        var progress = new Progress<SpeedTestProgress>(ApplySpeedTestProgress);

        try
        {
            await _speedTest.RunTestAsync(_speedRoute, progress, _speedTestCts.Token);
        }
        catch (OperationCanceledException)
        {
            _speedPhase = SpeedTestPhase.Cancelled;
            _targetGaugeMbps = 0;
            SpeedPhaseText.Text = "Test cancelled";
            SpeedPhaseDot.SetResourceReference(Shape.FillProperty, "FcTextTertiary");
            SpeedGaugePhaseTag.Text = "STOPPED";
            SpeedCamelMoodText.Text = "Camel stopped to catch a breath";
            HighlightSpeedMetricCard(SpeedTestPhase.Idle);
        }
        catch (Exception ex)
        {
            _speedPhase = SpeedTestPhase.Error;
            _targetGaugeMbps = 0;
            SpeedPhaseText.Text = "Test failed";
            SpeedPhaseDot.SetResourceReference(Shape.FillProperty, "FcOffline");
            SpeedGaugePhaseTag.Text = "ERROR";
            SpeedErrorText.Text = ex.Message;
            SpeedErrorText.Visibility = Visibility.Visible;
            SpeedCamelMoodText.Text = "Trail blocked — camel is resting";
            HighlightSpeedMetricCard(SpeedTestPhase.Idle);
        }
        finally
        {
            _speedTestRunning = false;
            SpeedRouteRealNetBtn.IsEnabled = true;
            SpeedRouteIranBtn.IsEnabled = true;
            SpeedStartStopLabel.Text = "Start Speed Test";
            SpeedStartStopIcon.Data = Geometry.Parse("M4,2.5 L14,8 L4,13.5 Z");
            SetCamelRunningPose(false);
        }
    }

    private void ApplySpeedTestProgress(SpeedTestProgress p)
    {
        bool phaseChanged = p.Phase != _speedPhase;
        _speedPhase = p.Phase;

        SpeedServerNameText.Text = p.ServerName;
        SpeedServerHostText.Text = $"  •  {p.ServerHost}";

        if (p.PingMs.HasValue)
        {
            SpeedPingValueText.Text = p.PingMs.Value.ToString("0.#", CultureInfo.InvariantCulture);
            SpeedPingSubText.Text = p.PingMs.Value switch
            {
                < 45 => "Excellent",
                < 100 => "Good",
                < 180 => "Fair",
                _ => "High latency"
            };
        }

        if (p.JitterMs.HasValue)
        {
            SpeedJitterValueText.Text = p.JitterMs.Value.ToString("0.#", CultureInfo.InvariantCulture);
            SpeedJitterSubText.Text = p.JitterMs.Value switch
            {
                < 10 => "Very stable",
                < 25 => "Stable",
                < 50 => "Moderate",
                _ => "Unstable"
            };
        }

        if (p.DownloadMbps.HasValue)
        {
            SpeedDownloadValueText.Text = p.DownloadMbps.Value.ToString("0.0", CultureInfo.InvariantCulture);
            SpeedDownloadSubText.Text = p.DownloadPeakMbps.HasValue
                ? $"Peak: {p.DownloadPeakMbps.Value:0.0} Mbps"
                : "Measuring...";
        }

        if (p.UploadMbps.HasValue)
        {
            SpeedUploadValueText.Text = p.UploadMbps.Value.ToString("0.0", CultureInfo.InvariantCulture);
            SpeedUploadSubText.Text = p.UploadPeakMbps.HasValue
                ? $"Peak: {p.UploadPeakMbps.Value:0.0} Mbps"
                : "Measuring...";
        }

        HighlightSpeedMetricCard(p.Phase);

        switch (p.Phase)
        {
            case SpeedTestPhase.SelectingServer:
                SpeedPhaseText.Text = "Selecting best server...";
                SpeedPhaseDot.SetResourceReference(Shape.FillProperty, "FcTesting");
                SpeedGaugePhaseTag.Text = "CONNECTING";
                _targetGaugeMbps = 0;
                break;

            case SpeedTestPhase.Ping:
                SpeedPhaseText.Text = "Measuring ping & jitter...";
                SpeedPhaseDot.SetResourceReference(Shape.FillProperty, "FcOrange");
                SpeedGaugePhaseTag.Text = "PING";
                _targetGaugeMbps = 0;
                SpeedCamelMoodText.Text = "Camel is walking to the starting line...";
                break;

            case SpeedTestPhase.Download:
                if (phaseChanged)
                {
                    _speedChartSamples.Clear();
                    SpeedGaugeArc.SetResourceReference(Shape.StrokeProperty, "FcAccent");
                    SpeedLiveChartLine.SetResourceReference(Shape.StrokeProperty, "FcAccent");
                    SpeedLiveChartFill.SetResourceReference(Shape.FillProperty, "FcAccent");
                    SpeedGraphPeakText.SetResourceReference(TextBlock.ForegroundProperty, "FcAccent");
                    SpeedGraphTitle.Text = "Download Throughput";
                }
                SpeedPhaseText.Text = "Testing download speed...";
                SpeedPhaseDot.SetResourceReference(Shape.FillProperty, "FcAccent");
                SpeedGaugePhaseTag.Text = "↓ DOWNLOAD";
                _targetGaugeMbps = p.CurrentMbps;
                _speedChartSamples.Add(p.CurrentMbps);
                if (_speedChartSamples.Count > 60) _speedChartSamples.RemoveAt(0);
                SpeedGraphPeakText.Text = p.DownloadPeakMbps.HasValue ? $"Peak {p.DownloadPeakMbps.Value:0.0} Mbps" : string.Empty;
                RedrawSpeedChart();
                UpdateCamelRunningMood(p.CurrentMbps, isDownload: true);
                break;

            case SpeedTestPhase.Upload:
                if (phaseChanged)
                {
                    _speedChartSamples.Clear();
                    SpeedGaugeArc.SetResourceReference(Shape.StrokeProperty, "FcOnline");
                    SpeedLiveChartLine.SetResourceReference(Shape.StrokeProperty, "FcOnline");
                    SpeedLiveChartFill.SetResourceReference(Shape.FillProperty, "FcOnline");
                    SpeedGraphPeakText.SetResourceReference(TextBlock.ForegroundProperty, "FcOnline");
                    SpeedGraphTitle.Text = "Upload Throughput";
                }
                SpeedPhaseText.Text = "Testing upload speed...";
                SpeedPhaseDot.SetResourceReference(Shape.FillProperty, "FcOnline");
                SpeedGaugePhaseTag.Text = "↑ UPLOAD";
                _targetGaugeMbps = p.CurrentMbps;
                _speedChartSamples.Add(p.CurrentMbps);
                if (_speedChartSamples.Count > 60) _speedChartSamples.RemoveAt(0);
                SpeedGraphPeakText.Text = p.UploadPeakMbps.HasValue ? $"Peak {p.UploadPeakMbps.Value:0.0} Mbps" : string.Empty;
                RedrawSpeedChart();
                UpdateCamelRunningMood(p.CurrentMbps, isDownload: false);
                break;

            case SpeedTestPhase.Completed:
                SpeedPhaseText.Text = "Speed test complete";
                SpeedPhaseDot.SetResourceReference(Shape.FillProperty, "FcOnline");
                SpeedGaugePhaseTag.Text = "DONE";
                SpeedGaugeArc.SetResourceReference(Shape.StrokeProperty, "FcAccent");
                _targetGaugeMbps = p.DownloadMbps ?? 0;
                SpeedCamelMoodText.Text = p.DownloadMbps.HasValue
                    ? $"Great run! {p.DownloadMbps.Value:0.0} Mbps down — camel is resting"
                    : "Test complete — camel is resting";
                if (!p.UploadMbps.HasValue)
                {
                    SpeedUploadValueText.Text = "N/A";
                    SpeedUploadSubText.Text = "Download-only server";
                }
                break;

            case SpeedTestPhase.Error:
                SpeedPhaseText.Text = "Server unreachable";
                SpeedPhaseDot.SetResourceReference(Shape.FillProperty, "FcOffline");
                SpeedGaugePhaseTag.Text = "OFFLINE";
                _targetGaugeMbps = 0;
                SpeedErrorText.Text = p.ErrorMessage ?? "Could not reach speed test server.";
                SpeedErrorText.Visibility = Visibility.Visible;
                SpeedCamelMoodText.Text = "Trail unreachable — camel is resting";
                break;
        }
    }

    private void UpdateCamelRunningMood(double mbps, bool isDownload)
    {
        string dir = isDownload ? "downloading" : "uploading";
        SpeedCamelMoodText.Text = mbps switch
        {
            < 10 => $"Camel is strolling ({dir})...",
            < 35 => $"Camel is trotting briskly ({dir})!",
            < 90 => $"Camel is running fast ({dir})!",
            _ => $"Camel is sprinting at full speed ({dir})!"
        };
    }

    private void HighlightSpeedMetricCard(SpeedTestPhase phase)
    {
        SpeedDownloadCard.SetResourceReference(Border.BorderBrushProperty, phase == SpeedTestPhase.Download ? "FcAccent" : "FcCardStroke");
        SpeedUploadCard.SetResourceReference(Border.BorderBrushProperty, phase == SpeedTestPhase.Upload ? "FcOnline" : "FcCardStroke");
        SpeedPingCard.SetResourceReference(Border.BorderBrushProperty, phase == SpeedTestPhase.Ping ? "FcOrange" : "FcCardStroke");
        SpeedJitterCard.SetResourceReference(Border.BorderBrushProperty, phase == SpeedTestPhase.Ping ? "FcAccent" : "FcCardStroke");
    }

    private void SetCamelRunningPose(bool running)
    {
        CamelSittingGroup.Visibility = running ? Visibility.Collapsed : Visibility.Visible;
        CamelRunningGroup.Visibility = running ? Visibility.Visible : Visibility.Collapsed;

        if (!running)
        {
            CamelDustGroup.Opacity = 0;
            CamelSpeedLines.Opacity = 0;
            LegBackFarRotate.Angle = 0;
            LegFrontFarRotate.Angle = 0;
            LegBackNearRotate.Angle = 0;
            LegFrontNearRotate.Angle = 0;
            RunningBounceTransform.Y = 0;
            RunningTiltTransform.Angle = 0;
            CamelHeadRotate.Angle = 0;
            CamelTailRotate.Angle = 0;
        }
    }

    private void SpeedCamelStage_SizeChanged(object sender, SizeChangedEventArgs e)
    {
        CenterCamelOnStage();
    }

    private void CenterCamelOnStage()
    {
        double w = SpeedCamelStage.ActualWidth;
        if (w <= 0) return;
        double left = Math.Max(24, (w - CamelActor.Width) * 0.5);
        Canvas.SetLeft(CamelActor, left);
        Canvas.SetLeft(CamelDustGroup, left - 4);
        Canvas.SetLeft(CamelSpeedLines, Math.Max(8, left - 96));
    }

    private void CamelAnimTimer_Tick(object? sender, EventArgs e)
    {
        double now = _camelAnimSw.Elapsed.TotalSeconds;
        double dt = Math.Clamp(now - _lastAnimSec, 0.001, 0.06);
        _lastAnimSec = now;

        // 1. Smoothly ease speedometer arc & big numeric readout
        double diff = _targetGaugeMbps - _displayGaugeMbps;
        if (Math.Abs(diff) > 0.02)
        {
            _displayGaugeMbps += diff * Math.Min(1.0, dt * 11.0);
        }
        else
        {
            _displayGaugeMbps = _targetGaugeMbps;
        }

        SpeedGaugeValueText.Text = _displayGaugeMbps.ToString("0.0", CultureInfo.InvariantCulture);
        UpdateSpeedGaugeArc(_displayGaugeMbps);

        // 2. Animate Camel (sitting gentle breath vs. speed-reactive walking/running)
        if (!_speedTestRunning)
        {
            SittingBreathTransform.Y = Math.Sin(now * 2.4) * 1.4;
            return;
        }

        // Gait frequency & stride amplitude scale dynamically with live Mbps!
        double speedFactor = _speedPhase is SpeedTestPhase.Download or SpeedTestPhase.Upload
            ? Math.Clamp(_displayGaugeMbps / 120.0, 0.08, 1.35)
            : 0.15;

        double gaitFreq = 6.2 + speedFactor * 12.5; // rad/s
        double strideAmp = 18.0 + speedFactor * 16.0; // degrees
        double bounceAmp = 2.0 + speedFactor * 4.0; // px
        double groundSpeedPx = 65.0 + speedFactor * 260.0; // px/s

        _camelGaitPhase += dt * gaitFreq;
        _groundScrollX -= dt * groundSpeedPx;
        if (_groundScrollX <= -370) _groundScrollX += 370;
        GroundTrackTransform.X = _groundScrollX;

        // Natural camel pacing gait: near-side legs swing together, far-side legs opposite
        double nearSwing = Math.Sin(_camelGaitPhase) * strideAmp;
        double farSwing = Math.Sin(_camelGaitPhase + Math.PI) * strideAmp;
        double slightOffset = Math.Sin(_camelGaitPhase - 0.35) * (strideAmp * 0.92);
        double farOffset = Math.Sin(_camelGaitPhase + Math.PI - 0.35) * (strideAmp * 0.92);

        LegFrontNearRotate.Angle = nearSwing;
        LegBackNearRotate.Angle = slightOffset;
        LegFrontFarRotate.Angle = farSwing;
        LegBackFarRotate.Angle = farOffset;

        // Body bounce, slight forward lean when running fast, head nod & tail swish
        RunningBounceTransform.Y = -Math.Abs(Math.Sin(_camelGaitPhase)) * bounceAmp;
        RunningTiltTransform.Angle = speedFactor * 3.8 + Math.Cos(_camelGaitPhase) * 1.6;
        CamelHeadRotate.Angle = Math.Sin(_camelGaitPhase - 0.6) * (3.5 + speedFactor * 3.0);
        CamelTailRotate.Angle = -8.0 - speedFactor * 16.0 + Math.Sin(_camelGaitPhase * 1.5) * 9.0;

        // Animated sand dust puffs behind hooves
        CamelDustGroup.Opacity = Math.Clamp(0.28 + speedFactor * 0.65, 0, 0.92);
        double dustPhase = (_camelGaitPhase * 0.6) % (Math.PI * 2);
        Canvas.SetLeft(DustPuff1, -4 - (dustPhase / (Math.PI * 2)) * 22);
        Canvas.SetTop(DustPuff1, 90 - Math.Sin(dustPhase) * 5);
        Canvas.SetLeft(DustPuff2, -16 - (((dustPhase + 2.1) % (Math.PI * 2)) / (Math.PI * 2)) * 26);
        Canvas.SetTop(DustPuff2, 87 - Math.Sin(dustPhase + 2.1) * 6);
        Canvas.SetLeft(DustPuff3, -24 - (((dustPhase + 4.2) % (Math.PI * 2)) / (Math.PI * 2)) * 24);

        // Wind speed lines appear smoothly when trotting / running / sprinting
        CamelSpeedLines.Opacity = Math.Clamp((speedFactor - 0.18) * 1.15, 0, 0.85);
        double lineShift = (_groundScrollX * 0.45) % 36;
        Canvas.SetLeft(SpeedLine1, lineShift);
        Canvas.SetLeft(SpeedLine2, (lineShift - 14) % 36);
        Canvas.SetLeft(SpeedLine3, (lineShift - 24) % 36);
    }

    private void UpdateSpeedGaugeArc(double mbps)
    {
        // Piecewise non-linear mapping so low (5-25 Mbps) and high (100-500+ Mbps) both look great
        double fraction = mbps switch
        {
            <= 0 => 0,
            <= 10 => (mbps / 10.0) * 0.22,
            <= 50 => 0.22 + ((mbps - 10.0) / 40.0) * 0.28,
            <= 150 => 0.50 + ((mbps - 50.0) / 100.0) * 0.25,
            <= 500 => 0.75 + ((mbps - 150.0) / 350.0) * 0.25,
            _ => 1.0
        };

        if (fraction <= 0.004)
        {
            SpeedGaugeArc.Data = Geometry.Empty;
            return;
        }

        const double cx = 103.0;
        const double cy = 103.0;
        const double r = 80.0;
        const double startDeg = 150.0;
        double sweepDeg = Math.Clamp(fraction, 0.005, 1.0) * 240.0;

        double startRad = startDeg * Math.PI / 180.0;
        double endRad = (startDeg + sweepDeg) * Math.PI / 180.0;

        var startPt = new Point(cx + r * Math.Cos(startRad), cy + r * Math.Sin(startRad));
        var endPt = new Point(cx + r * Math.Cos(endRad), cy + r * Math.Sin(endRad));

        var figure = new PathFigure { StartPoint = startPt, IsClosed = false };
        figure.Segments.Add(new ArcSegment
        {
            Point = endPt,
            Size = new Size(r, r),
            IsLargeArc = sweepDeg > 180.0,
            SweepDirection = SweepDirection.Clockwise
        });

        SpeedGaugeArc.Data = new PathGeometry([figure]);
    }

    private void SpeedLiveChartCanvas_SizeChanged(object sender, SizeChangedEventArgs e)
    {
        RedrawSpeedChart();
    }

    private void RedrawSpeedChart()
    {
        double w = SpeedLiveChartCanvas.ActualWidth;
        double h = SpeedLiveChartCanvas.ActualHeight;
        if (w <= 4 || h <= 4 || _speedChartSamples.Count < 2)
        {
            SpeedLiveChartLine.Points = [];
            SpeedLiveChartFill.Points = [];
            return;
        }

        double maxVal = Math.Max(10.0, _speedChartSamples.Max() * 1.15);
        int count = _speedChartSamples.Count;
        var linePts = new PointCollection(count);
        var fillPts = new PointCollection(count + 2);

        fillPts.Add(new Point(0, h));
        for (int i = 0; i < count; i++)
        {
            double x = (double)i / (count - 1) * w;
            double y = h - Math.Clamp(_speedChartSamples[i] / maxVal, 0, 1) * (h - 6) - 3;
            var pt = new Point(x, y);
            linePts.Add(pt);
            fillPts.Add(pt);
        }
        fillPts.Add(new Point(w, h));

        SpeedLiveChartLine.Points = linePts;
        SpeedLiveChartFill.Points = fillPts;
    }

    // =========================================================================
    // ABOUT PAGE (GitHub Link + Update Checker / Installer)
    // =========================================================================

    private void ViewGitHub_Click(object sender, RoutedEventArgs e)
    {
        OpenUrl(UpdateService.RepoUrl);
    }

    private static void OpenUrl(string url)
    {
        try
        {
            Process.Start(new ProcessStartInfo(url) { UseShellExecute = true });
        }
        catch
        {
            // Ignore shell launch errors
        }
    }

    private async void CheckUpdates_Click(object sender, RoutedEventArgs e)
    {
        if (_isUpdating) return;
        _isUpdating = true;

        CheckUpdatesBtn.IsEnabled = false;
        CheckUpdatesLabel.Text = "Checking...";
        UpdateStatusBanner.Visibility = Visibility.Visible;
        InstallUpdateBtn.Visibility = Visibility.Collapsed;
        UpdateStatusText.SetResourceReference(TextBlock.ForegroundProperty, "FcTextSecondary");
        UpdateStatusText.Text = "Checking GitHub for updates...";

        var result = await _updater.CheckForUpdatesAsync();
        _latestUpdate = result;

        UpdateStatusText.Text = result.Message;
        switch (result.Status)
        {
            case UpdateCheckStatus.UpToDate:
                UpdateStatusText.SetResourceReference(TextBlock.ForegroundProperty, "FcOnline");
                break;
            case UpdateCheckStatus.UpdateAvailable:
                UpdateStatusText.SetResourceReference(TextBlock.ForegroundProperty, "FcAccent");
                InstallUpdateBtn.Content = string.IsNullOrWhiteSpace(result.InstallerDownloadUrl)
                    ? "Open Release"
                    : "Install Update";
                InstallUpdateBtn.Visibility = Visibility.Visible;
                break;
            case UpdateCheckStatus.Error:
                UpdateStatusText.SetResourceReference(TextBlock.ForegroundProperty, "FcOffline");
                break;
            default:
                UpdateStatusText.SetResourceReference(TextBlock.ForegroundProperty, "FcTextSecondary");
                break;
        }

        CheckUpdatesBtn.IsEnabled = true;
        CheckUpdatesLabel.Text = "Check for Updates";
        _isUpdating = false;
    }

    private async void InstallUpdate_Click(object sender, RoutedEventArgs e)
    {
        if (_latestUpdate is null || _isUpdating) return;

        if (string.IsNullOrWhiteSpace(_latestUpdate.InstallerDownloadUrl))
        {
            if (!string.IsNullOrWhiteSpace(_latestUpdate.ReleaseUrl))
            {
                OpenUrl(_latestUpdate.ReleaseUrl);
            }
            return;
        }

        _isUpdating = true;
        CheckUpdatesBtn.IsEnabled = false;
        InstallUpdateBtn.IsEnabled = false;
        UpdateStatusText.SetResourceReference(TextBlock.ForegroundProperty, "FcTextPrimary");
        UpdateStatusText.Text = "Downloading update... 0%";

        try
        {
            var progress = new Progress<int>(pct =>
            {
                UpdateStatusText.Text = $"Downloading update... {pct}%";
            });

            var installerPath = await _updater.DownloadInstallerAsync(
                _latestUpdate.InstallerDownloadUrl,
                _latestUpdate.InstallerFileName ?? $"FilterCheck-Setup-{_latestUpdate.LatestVersion}.exe",
                progress);

            UpdateStatusText.Text = "Launching installer...";
            Process.Start(new ProcessStartInfo(installerPath) { UseShellExecute = true });
            Application.Current.Shutdown();
        }
        catch
        {
            UpdateStatusText.SetResourceReference(TextBlock.ForegroundProperty, "FcOffline");
            UpdateStatusText.Text = "Download failed. Try again or download from GitHub.";
            CheckUpdatesBtn.IsEnabled = true;
            InstallUpdateBtn.IsEnabled = true;
            _isUpdating = false;
        }
    }
}
