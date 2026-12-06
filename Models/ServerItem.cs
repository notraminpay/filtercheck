using System.ComponentModel;
using System.Runtime.CompilerServices;
using System.Windows;
using System.Windows.Media;

namespace FilterCheck.Models;

public enum ServerStatus
{
    Testing,
    Online,
    Offline
}

public enum LatencyQuality
{
    None,
    Fast,     // < 80 ms (green)
    Moderate, // 80 - 200 ms (neutral)
    Slow      // > 200 ms (amber)
}

public sealed class ServerItem : INotifyPropertyChanged
{
    private const int MaxHistory = 12;
    private const double GraphWidth = 64.0;
    private const double GraphHeight = 20.0;

    private readonly List<int?> _history = [];
    private ServerStatus _status = ServerStatus.Testing;
    private int? _pingMs;
    private PointCollection _sparklinePoints = [];
    private PointCollection _sparklineFillPoints = [];
    private string _sparklineTooltip = "No ping history yet";

    public required string Host { get; init; }
    public string? PingTargetOverride { get; init; }
    public string EffectivePingTarget => string.IsNullOrWhiteSpace(PingTargetOverride) ? Host : PingTargetOverride;

    public required string DisplayName { get; init; }
    public bool ShowHostSubtitle { get; init; }
    public bool IsCustom { get; init; }

    public Visibility HostSubtitleVisibility => ShowHostSubtitle ? Visibility.Visible : Visibility.Collapsed;
    public Visibility RemoveButtonVisibility => IsCustom ? Visibility.Visible : Visibility.Collapsed;
    public Visibility SparklineVisibility => _history.Count > 0 ? Visibility.Visible : Visibility.Collapsed;

    public PointCollection SparklinePoints
    {
        get => _sparklinePoints;
        private set
        {
            _sparklinePoints = value;
            OnPropertyChanged();
        }
    }

    public PointCollection SparklineFillPoints
    {
        get => _sparklineFillPoints;
        private set
        {
            _sparklineFillPoints = value;
            OnPropertyChanged();
        }
    }

    public string SparklineTooltip
    {
        get => _sparklineTooltip;
        private set
        {
            _sparklineTooltip = value;
            OnPropertyChanged();
        }
    }

    public void RecordResult(bool isOnline, int? pingMs)
    {
        Status = isOnline ? ServerStatus.Online : ServerStatus.Offline;
        PingMs = pingMs;

        _history.Add(isOnline && pingMs.HasValue ? pingMs.Value : null);
        if (_history.Count > MaxHistory)
        {
            _history.RemoveAt(0);
        }

        RebuildSparkline();
        OnPropertyChanged(nameof(SparklineVisibility));
    }

    private void RebuildSparkline()
    {
        var pts = new PointCollection();
        var fillPts = new PointCollection();

        if (_history.Count == 0)
        {
            SparklinePoints = pts;
            SparklineFillPoints = fillPts;
            SparklineTooltip = "No ping history yet";
            return;
        }

        var onlineValues = _history.Where(v => v.HasValue).Select(v => v!.Value).ToList();
        double minVal = onlineValues.Count > 0 ? onlineValues.Min() : 0;
        double maxVal = onlineValues.Count > 0 ? onlineValues.Max() : 100;
        double range = Math.Max(20.0, maxVal - minVal);
        double topPad = 2.5;
        double bottomPad = 2.5;
        double usableH = GraphHeight - topPad - bottomPad;

        double MapY(int? val)
        {
            if (!val.HasValue) return GraphHeight - 1.5; // Offline drops to baseline
            if (onlineValues.Count == 1 || maxVal - minVal < 2) return GraphHeight * 0.45;
            double normalized = (val.Value - minVal) / range;
            return GraphHeight - bottomPad - (normalized * usableH);
        }

        if (_history.Count == 1)
        {
            double y = MapY(_history[0]);
            pts.Add(new Point(0, y));
            pts.Add(new Point(GraphWidth, y));
        }
        else
        {
            double stepX = GraphWidth / (_history.Count - 1);
            for (int i = 0; i < _history.Count; i++)
            {
                double x = i * stepX;
                double y = MapY(_history[i]);
                pts.Add(new Point(x, y));
            }
        }

        fillPts.Add(new Point(0, GraphHeight));
        foreach (var p in pts) fillPts.Add(p);
        fillPts.Add(new Point(GraphWidth, GraphHeight));

        pts.Freeze();
        fillPts.Freeze();

        SparklinePoints = pts;
        SparklineFillPoints = fillPts;

        var summary = string.Join(" → ", _history.Select(v => v.HasValue ? $"{v.Value}ms" : "Off"));
        SparklineTooltip = $"Ping history ({_history.Count}): {summary}";
    }

    public ServerStatus Status
    {
        get => _status;
        set
        {
            if (_status == value) return;
            _status = value;
            OnPropertyChanged();
            OnPropertyChanged(nameof(StatusText));
            OnPropertyChanged(nameof(PingText));
            OnPropertyChanged(nameof(IsTesting));
            OnPropertyChanged(nameof(IsNotTesting));
            OnPropertyChanged(nameof(IsOnline));
            OnPropertyChanged(nameof(IsOffline));
            OnPropertyChanged(nameof(LatencyQuality));
        }
    }

    public int? PingMs
    {
        get => _pingMs;
        set
        {
            if (_pingMs == value) return;
            _pingMs = value;
            OnPropertyChanged();
            OnPropertyChanged(nameof(PingText));
            OnPropertyChanged(nameof(LatencyQuality));
        }
    }

    public bool IsTesting => Status == ServerStatus.Testing;
    public bool IsNotTesting => Status != ServerStatus.Testing;
    public bool IsOnline => Status == ServerStatus.Online;
    public bool IsOffline => Status == ServerStatus.Offline;

    public LatencyQuality LatencyQuality
    {
        get
        {
            if (Status != ServerStatus.Online || !PingMs.HasValue) return LatencyQuality.None;
            if (PingMs.Value < 80) return LatencyQuality.Fast;
            if (PingMs.Value <= 200) return LatencyQuality.Moderate;
            return LatencyQuality.Slow;
        }
    }

    public string StatusText => Status switch
    {
        ServerStatus.Online => "Online",
        ServerStatus.Offline => "Offline",
        _ => "Testing"
    };

    public string PingText => Status switch
    {
        ServerStatus.Testing => "...",
        ServerStatus.Online when PingMs.HasValue => $"{PingMs.Value} ms",
        _ => "-- ms"
    };

    public event PropertyChangedEventHandler? PropertyChanged;

    private void OnPropertyChanged([CallerMemberName] string? name = null)
        => PropertyChanged?.Invoke(this, new PropertyChangedEventArgs(name));
}
