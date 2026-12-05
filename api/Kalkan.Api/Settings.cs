namespace Kalkan.Api;

/// <summary>
/// Ayarlar ortam değişkenlerinden ve api/.env dosyasından okunur. Önceden tanımlı değer ezilmez.
/// </summary>
/// <summary>Deneme listesindeki alan adı. Biçim: "alan:tür:kurum"; tür "listed" (varsayılan) ya da "similar".</summary>
public sealed record SeededDomain(string Domain, string Kind, string? Institution)
{
    public static List<SeededDomain> Parse(string value)
    {
        var seeds = new List<SeededDomain>();
        foreach (var item in value.Split(',', StringSplitOptions.RemoveEmptyEntries | StringSplitOptions.TrimEntries))
        {
            var parts = item.Split(':', 3, StringSplitOptions.TrimEntries);
            if (Domains.Normalize(parts[0]) is not { } domain) continue;
            var kind = parts.Length > 1 && parts[1] == "similar" ? "similar" : "listed";
            var institution = parts.Length > 2 && parts[2].Length > 0 ? parts[2] : null;
            seeds.Add(new SeededDomain(domain, kind, institution));
        }

        return seeds;
    }
}

public sealed record Settings(string BackendKey, string HashKey, string DatabasePath)
{
    /// <summary>Demo giriş kodu; boşsa uygulama girişi kapalıdır. SMS gönderilmez.</summary>
    public string DemoCode { get; init; } = "";

    public string EngineUrl { get; init; } = "http://127.0.0.1:8000";

    /// <summary>"+905XXXXXXXXX:şikâyet" öğeleri, virgülle. Açılışta listeyi bunlar oluşturur.</summary>
    public string FlaggedNumbers { get; init; } = "";

    /// <summary>Web korumasının deneme listesi: her zaman işaretli alan adları ve alt adresleri. Bellekte durur.</summary>
    public IReadOnlyList<SeededDomain> FlaggedDomains { get; init; } = [];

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

        var code = Value("KALKAN_DEMO_CODE");
        if (code.Length > 0 && !(code.Length == 6 && code.All(char.IsAsciiDigit)))
        {
            throw new InvalidOperationException("KALKAN_DEMO_CODE 6 haneli olmalı ya da boş bırakılmalı.");
        }

        var engine = Value("KALKAN_ENGINE_URL");
        return new Settings(Key("KALKAN_BACKEND_KEY"), Key("KALKAN_HASH_KEY"), database)
        {
            DemoCode = code,
            EngineUrl = engine.Length > 0 ? engine : "http://127.0.0.1:8000",
            FlaggedNumbers = Value("KALKAN_FLAGGED_NUMBERS"),
            FlaggedDomains = SeededDomain.Parse(Value("KALKAN_FLAGGED_DOMAINS")),
        };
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
