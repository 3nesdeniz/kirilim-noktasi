import 'package:shared_preferences/shared_preferences.dart';

/// "Hepsini okudum" ile okunan uyarıların telefonda saklanması. Kişiye özeldir:
/// her bakan numaranın okudukları ayrıdır. Yalnızca uyarının kimliği saklanır,
/// içeriği değil.
abstract interface class ReadStore {
  Future<Set<String>> load(String viewer);

  Future<void> save(String viewer, Set<String> keys);
}

class PrefsReadStore implements ReadStore {
  const PrefsReadStore();

  /// Eski kayıtlar sınırsız büyümesin.
  static const maxKeys = 300;

  static String _name(String viewer) => 'read_alerts_$viewer';

  @override
  Future<Set<String>> load(String viewer) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      return (prefs.getStringList(_name(viewer)) ?? const []).toSet();
    } on Object {
      // Saklama okunamazsa uyarılar okunmamış sayılır; uygulama yine çalışır.
      return {};
    }
  }

  @override
  Future<void> save(String viewer, Set<String> keys) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final list = keys.toList();
      final recent = list.length > maxKeys
          ? list.sublist(list.length - maxKeys)
          : list;
      await prefs.setStringList(_name(viewer), recent);
    } on Object {
      // Yazılamadıysa bu oturumda okundu kalır, sonra yeniden sorulur.
    }
  }
}

/// Testler ve saklamasız kullanım için bellekte tutar.
class MemoryReadStore implements ReadStore {
  final Map<String, Set<String>> _data = {};

  @override
  Future<Set<String>> load(String viewer) async => {...?_data[viewer]};

  @override
  Future<void> save(String viewer, Set<String> keys) async =>
      _data[viewer] = {...keys};
}
