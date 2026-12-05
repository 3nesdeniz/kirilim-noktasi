/// Motorun `POST /analyze` sözleşmesi (engine/kalkan/schema.py).
///
/// Mesaj yalnızca istek süresince bellekte durur; diske ve loga yazılmaz.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

enum CheckStatus {
  needsSender('needs_sender'),
  offTopic('off_topic'),
  needsAddress('needs_address'),
  unreadable('unreadable'),
  done('done');

  const CheckStatus(this.wire);

  final String wire;
}

enum CheckLevel {
  highRisk('high_risk'),
  suspicious('suspicious'),
  noKnownThreat('no_known_threat');

  const CheckLevel(this.wire);

  final String wire;
}

/// "Bu mesajı kim gönderdi?" sorusunun cevapları.
enum SenderClaim {
  known('known', 'Tanıdığım biri'),
  unknown('unknown', 'Tanımadığım numara'),
  unsure('unsure', 'Emin değilim');

  const SenderClaim(this.wire, this.label);

  final String wire;
  final String label;
}

class CheckMessage {
  const CheckMessage.text(this.content)
    : type = 'text',
      mimeType = null,
      imageCheck = false;

  /// [mimeType] motorun tanıdığı bir ses türü olmalı; bkz. [AudioFile].
  CheckMessage.voice(Uint8List bytes, String this.mimeType)
    : type = 'voice',
      content = base64Encode(bytes),
      imageCheck = false;

  /// [imageCheck]: görsel ayrıca güçlü modelle yapay zeka açısından incelensin.
  /// Yalnızca fotoğraf kontrolü ekranı ister; ek model çağrısı ve ek maliyettir.
  CheckMessage.image(Uint8List bytes, {this.imageCheck = false})
    : type = 'image',
      content = base64Encode(bytes),
      mimeType = bytes.length > 1 && bytes[0] == 0x89 && bytes[1] == 0x50
          ? 'image/png'
          : 'image/jpeg';

  final String type;
  final String content;
  final String? mimeType;
  final bool imageCheck;

  Map<String, Object?> toJson() => {
    'type': type,
    'content': content,
    'mime_type': ?mimeType,
  };
}

/// Kontrole eklenen ses: gelen sesli mesaj ya da kullanıcının kendi anlatımı.
class AudioFile {
  const AudioFile({required this.name, required this.bytes, this.mimeType});

  final String name;
  final Uint8List bytes;
  final String? mimeType;

  static const _byExtension = {
    'ogg': 'audio/ogg',
    // Android, seçilen OGG dosyasının kopyasını bu uzantıyla adlandırıyor.
    'oga': 'audio/ogg',
    'opus': 'audio/ogg',
    'mp3': 'audio/mpeg',
    'm4a': 'audio/mp4',
    'mp4': 'audio/mp4',
    'wav': 'audio/wav',
    'webm': 'audio/webm',
    'aac': 'audio/aac',
    'flac': 'audio/flac',
  };

  /// Motora gönderilecek tür (engine/kalkan/openrouter_models.py);
  /// desteklenmiyorsa null.
  String? get supportedType {
    final byName = _byExtension[name.split('.').last.toLowerCase()];
    if (byName != null) return byName;
    final given = mimeType?.split(';').first.trim().toLowerCase();
    return _byExtension.containsValue(given) ? given : null;
  }
}

class CheckResult {
  const CheckResult({
    required this.status,
    this.level,
    this.explanation,
    this.ruleReason,
    this.modelReason,
    this.reply,
    this.listedAddresses = const [],
    this.modelFailed = false,
    this.extraction,
    this.ruleIds = const [],
    this.indicators = const {},
    this.aiImageGuess = false,
    this.aiImageFailed = false,
  });

  /// Tanınmayan ya da eksik cevap hata sayılır; asla "tehdit yok" varsayılmaz.
  factory CheckResult.fromJson(Map<String, dynamic> json) {
    T read<T extends Enum>(
      List<T> values,
      Object? wire,
      String Function(T) of,
    ) {
      return values.firstWhere(
        (value) => of(value) == wire,
        orElse: () => throw const CheckException('Tanınmayan cevap'),
      );
    }

    final status = read(CheckStatus.values, json['status'], (s) => s.wire);
    final level = json['level'] == null
        ? null
        : read(CheckLevel.values, json['level'], (l) => l.wire);
    final extraction = json['extraction'] as Map<String, dynamic>?;
    if (status == CheckStatus.done && level == null ||
        status == CheckStatus.needsSender && extraction == null) {
      throw const CheckException('Eksik cevap');
    }

    return CheckResult(
      status: status,
      level: level,
      explanation: json['explanation'] as String?,
      ruleReason: json['rule_reason'] as String?,
      modelReason: json['model_reason'] as String?,
      reply: json['reply'] as String?,
      listedAddresses: [
        for (final match in (json['usom_matches'] as List? ?? const []))
          if (match case {'match': 'listed', 'address': final String address})
            address,
      ],
      modelFailed: json['model_failed'] == true,
      extraction: extraction,
      ruleIds: [
        for (final id in (json['rule_ids'] as List? ?? const []))
          if (id is String) id,
      ],
      indicators: _indicatorsOf(json['indicators']),
      // Yalnızca açık `true` sayılır; alan yoksa ya da bozuksa tahmin yoktur.
      aiImageGuess: json['ai_image_guess'] == true,
      aiImageFailed: json['ai_image_failed'] == true,
    );
  }

  /// `{domains, ibans, phones}`; beklenmeyen biçim boş sayılır.
  static Map<String, List<String>> _indicatorsOf(Object? raw) => {
    if (raw is Map)
      for (final entry in raw.entries)
        if (entry.key is String && entry.value is List)
          entry.key as String: [
            for (final value in entry.value as List)
              if (value is String) value,
          ],
  };

  final CheckStatus status;
  final CheckLevel? level;
  final String? explanation;
  final String? ruleReason;
  final String? modelReason;

  /// Seviye verilmeyen durumlarda gösterilecek metin.
  final String? reply;

  /// Zararlı listede bulunan adresler, tıklanamaz yazımla.
  final List<String> listedAddresses;
  final bool modelFailed;

  /// İkinci çağrıda olduğu gibi geri gönderilir; ekranda gösterilmez.
  final Map<String, dynamic>? extraction;

  /// Sonucu doğuran kural kimlikleri; olay özetine yazılır, gösterilmez.
  final List<String> ruleIds;

  /// Mesajda bulunan alan adı, IBAN ve numaralar; yalnızca olay özeti için.
  final Map<String, List<String>> indicators;

  /// Model görseli yapay zeka üretimi sandı. Bir tahmindir; seviyeyi
  /// değiştirmez. False olması görselin gerçek olduğu anlamına gelmez.
  final bool aiImageGuess;

  /// İstenen görsel incelemesi çalışmadı: görsel hakkında hiçbir şey denmez.
  final bool aiImageFailed;
}

class CheckException implements Exception {
  const CheckException(this.message);

  final String message;

  @override
  String toString() => 'CheckException: $message';
}

abstract interface class MessageChecker {
  Future<CheckResult> check(
    CheckMessage message, {
    Map<String, dynamic>? extraction,
    SenderClaim? sender,
  });
}

class HttpMessageChecker implements MessageChecker {
  HttpMessageChecker({Uri? baseUrl, this.token})
    : baseUrl =
          baseUrl ??
          Uri.parse(
            // 10.0.2.2: Android emülatöründen bilgisayarın kendisi.
            const String.fromEnvironment(
              'KALKAN_API_URL',
              defaultValue: 'http://10.0.2.2:8000',
            ),
          );

  final Uri baseUrl;

  /// Sunucuya girişten sonraki anahtar; giriş yoksa ya da motora doğrudan
  /// bağlanılıyorsa null.
  final String? Function()? token;

  /// Model bazen bir dakikayı aşıyor.
  static const _timeout = Duration(seconds: 120);

  @override
  Future<CheckResult> check(
    CheckMessage message, {
    Map<String, dynamic>? extraction,
    SenderClaim? sender,
  }) async {
    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 10);
    try {
      final request = await client.postUrl(baseUrl.resolve('/analyze'));
      request.headers.contentType = ContentType.json;
      if (token?.call() case final token?) {
        request.headers.set(HttpHeaders.authorizationHeader, 'Bearer $token');
      }
      request.add(
        utf8.encode(
          jsonEncode({
            'message': message.toJson(),
            // İkinci adımda yinelenmez: sonuç `extraction` içinde taşınır.
            if (message.imageCheck && extraction == null) 'image_check': true,
            'extraction': ?extraction,
            'sender_claim': ?sender?.wire,
          }),
        ),
      );
      final response = await request.close().timeout(_timeout);
      final body = await response
          .transform(utf8.decoder)
          .join()
          .timeout(_timeout);
      if (response.statusCode != 200) {
        throw CheckException('HTTP ${response.statusCode}');
      }
      return CheckResult.fromJson(jsonDecode(body) as Map<String, dynamic>);
    } on CheckException {
      rethrow;
    } catch (error) {
      throw CheckException('${error.runtimeType}');
    } finally {
      client.close(force: true);
    }
  }
}
