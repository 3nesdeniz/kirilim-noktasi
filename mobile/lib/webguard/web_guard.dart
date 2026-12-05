import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

enum WebGuardState { unsupported, off, on }

/// Web koruması. İşin kendisi Android tarafındadır (WebGuardService.kt): Chrome'un
/// adres çubuğundaki alan adını okur ve zararlı listedeyse tam ekran uyarır.
/// Buradan yalnızca durum görülür, Android ayarı açılır ve kapatılır.
abstract interface class WebGuard {
  Future<WebGuardState> state();

  /// Erişilebilirlik ayarını açar; izni kullanıcı kendisi verir.
  Future<void> openSettings();

  Future<void> disable();
}

class PlatformWebGuard implements WebGuard {
  const PlatformWebGuard();

  static const _channel = MethodChannel('kalkan/web_guard');

  @override
  Future<WebGuardState> state() async {
    if (defaultTargetPlatform != TargetPlatform.android) {
      return WebGuardState.unsupported;
    }
    try {
      final name = await _channel.invokeMethod<String>('status');
      return WebGuardState.values.byName(name ?? 'unsupported');
    } on MissingPluginException {
      return WebGuardState.unsupported;
    }
  }

  @override
  Future<void> openSettings() async {
    try {
      await _channel.invokeMethod<void>('openSettings');
    } on PlatformException {
      // Ayar ekranı açılamazsa kullanıcı elle gider; ekranda yol yazılıdır.
    }
  }

  @override
  Future<void> disable() async {
    try {
      await _channel.invokeMethod<void>('disable');
    } on PlatformException {
      // Kapanmadıysa durum yenilenince "Açık" görünür.
    }
  }
}
