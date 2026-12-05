namespace Kalkan.Api;

/// <summary>
/// Ayarlar ortam değişkenlerinden ve api/.env dosyasından okunur. Önceden tanımlı değer ezilmez.
/// </summary>
public sealed record Settings(string BackendKey, string HashKey, string DatabasePath)
{
    private const int MinKeyLength = 16;

    public static Settings Load(IConfiguration configuration)
    {
        var root = FindApiRoot();
        var file = root is null ? [] : ReadEnvFile(Path.Combine(root, ".env"));

        string Value(string name) =>
            configuration[name] is { Length: > 0 } set ? set.Trim()
            : file.GetValueOrDefault(name, "");

        string Key(string name) =>
            Value(name) is { Length: >= MinKeyLength } key ? key
            : throw new InvalidOperationException(
                $"{name} yok ya da {MinKeyLength} karakterden kısa. api/.env dosyasına ekleyin (api/.env.example).");

        var database = Value("KALKAN_DB");
        if (database.Length == 0)
        {
            database = Path.Combine(root ?? Directory.GetCurrentDirectory(), "data", "kalkan.db");
        }

        return new Settings(Key("KALKAN_BACKEND_KEY"), Key("KALKAN_HASH_KEY"), database);
    }

    /// <summary>Çözüm dosyasının durduğu api/ klasörü; komut nereden verilirse verilsin bulunur.</summary>
    private static string? FindApiRoot()
    {
        foreach (var start in new[] { Directory.GetCurrentDirectory(), AppContext.BaseDirectory })
        {
            for (var folder = new DirectoryInfo(start); folder is not null; folder = folder.Parent)
            {
                if (File.Exists(Path.Combine(folder.FullName, "Kalkan.slnx"))) return folder.FullName;
                var child = Path.Combine(folder.FullName, "api");
                if (File.Exists(Path.Combine(child, "Kalkan.slnx"))) return child;
            }
        }

        return null;
    }

    private static Dictionary<string, string> ReadEnvFile(string path)
    {
        var values = new Dictionary<string, string>();
        if (!File.Exists(path)) return values;
        foreach (var line in File.ReadAllLines(path))
        {
            var text = line.Trim();
            var split = text.IndexOf('=');
            if (text.StartsWith('#') || split <= 0) continue;
            values[text[..split].Trim()] = text[(split + 1)..].Trim().Trim('"');
        }

        return values;
    }
}
