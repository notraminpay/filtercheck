using System.ComponentModel;
using System.Runtime.CompilerServices;
using System.Windows;

namespace FilterCheck.Models;

public sealed class VodItem : INotifyPropertyChanged
{
    public required string Name { get; init; }
    public required ServerItem Website { get; init; }
    public ServerItem? Cdn { get; init; }
    public bool IsCustom { get; init; }

    public Visibility CdnVisibility => Cdn is not null ? Visibility.Visible : Visibility.Collapsed;
    public Visibility RemoveButtonVisibility => IsCustom ? Visibility.Visible : Visibility.Collapsed;

    public bool IsNotTesting => Website.IsNotTesting && (Cdn is null || Cdn.IsNotTesting);

    public void AttachChildListeners()
    {
        Website.PropertyChanged += (_, e) =>
        {
            if (e.PropertyName == nameof(ServerItem.IsNotTesting))
                OnPropertyChanged(nameof(IsNotTesting));
        };

        if (Cdn is not null)
        {
            Cdn.PropertyChanged += (_, e) =>
            {
                if (e.PropertyName == nameof(ServerItem.IsNotTesting))
                    OnPropertyChanged(nameof(IsNotTesting));
            };
        }
    }

    public IEnumerable<ServerItem> AllEndpoints()
    {
        yield return Website;
        if (Cdn is not null) yield return Cdn;
    }

    public event PropertyChangedEventHandler? PropertyChanged;

    private void OnPropertyChanged([CallerMemberName] string? name = null)
        => PropertyChanged?.Invoke(this, new PropertyChangedEventArgs(name));
}
