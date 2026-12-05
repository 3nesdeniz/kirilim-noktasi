import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

enum CallCheckState { unsupported, off, on }

/// Gelen arama kontrolü. İşin kendisi Android tarafındadır
/// (CallCheckService.kt); buradan yalnızca açılıp kapatılır.
abstract interface class CallCheck {
  Future<CallCheckState> state();

  /// Bildirim izni ve arayan numara rolü ister; kullanıcı verirse true.
  Future<bool> enable();

  Future<void> disable();

  /// Arama sırasında uyarı ekranı da açılıyor mu.
  Future<bool> showsScreen();

  /// Açarken gerekirse Android’den izin ister; son durumu döner.
  Future<bool> setShowsScreen(bool value);

  /// Sunucuya girişten sonraki anahtar; arama sırasında numara sorgusuna
  /// eklenir. Çıkışta null verilir ve silinir.
  Future<void> setToken(String? token);
}

class PlatformCallCheck implements CallCheck {
  const PlatformCallCheck({this.apiUrl});

  static const _channel = MethodChannel('kalkan/call_check');

  /// 10.0.2.2: Android emülatöründen bilgisayarın kendisi.
  static const _numbersUrl = String.fromEnvironment(
    'KALKAN_NUMBERS_URL',
    defaultValue: 'http://10.0.2.2:8001',
  );

  /// Numara sorgusunun gideceği API; boşsa geliştirme sunucusu.
  final String? apiUrl;

  @override
  Future<CallCheckState> state() async {
    if (defaultTargetPlatform != TargetPlatform.android) {
      return CallCheckState.unsupported;
    }
    try {
      final name = await _channel.invokeMethod<String>('status');
      return CallCheckState.values.byName(name ?? 'unsupported');
    } on MissingPluginException {
      return CallCheckState.unsupported;
    }
  }

  @override
  Future<bool> enable() async {
    try {
      final granted = await _channel.invokeMethod<bool>('enable', {
        'apiUrl': apiUrl ?? _numbersUrl,
      });
      return granted ?? false;
    } on PlatformException {
      return false;
    }
  }

  @override
  Future<void> disable() => _channel.invokeMethod<void>('disable');

  @override
  Future<void> setToken(String? token) async {
    try {
      await _channel.invokeMethod<void>('setToken', {
        'token': token,
        // Web koruması da aynı anahtar ve adresle sorar.
        'apiUrl': apiUrl,
      });
    } on MissingPluginException {
      // Android dışında arama kontrolü yok.
    } on PlatformException {
      // Anahtar yazılamazsa sorgu anahtarsız gider, sunucu reddeder.
    }
  }

  @override
  Future<bool> showsScreen() async =>
      await _channel.invokeMethod<bool>('showsScreen') ?? false;

  @override
  Future<bool> setShowsScreen(bool value) async {
    try {
      final result = await _channel.invokeMethod<bool>('setShowsScreen', {
        'value': value,
      });
      return result ?? false;
    } on PlatformException {
      return false;
    }
  }
}
