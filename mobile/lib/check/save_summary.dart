import '../account/account.dart';
import '../api/backend.dart';
import 'message_checker.dart';

/// Sunucuya bağlıyken yüksek riskli ve şüpheli sonuçların özeti gruba
/// yazılır: seviye, kural kimlikleri ve göstergeler. Mesaj gönderilmez;
/// “bilinen tehdit bulunamadı” hiç yazılmaz. Yazılamazsa sonuç yine gösterilir.
Future<void> saveCheckSummary(Backend? backend, CheckResult result) async {
  final level = switch (result.level) {
    CheckLevel.highRisk => AlertLevel.high,
    CheckLevel.suspicious => AlertLevel.suspicious,
    _ => null,
  };
  if (backend == null || result.status != CheckStatus.done || level == null) {
    return;
  }
  try {
    await backend.saveEvent(
      level: level,
      ruleIds: result.ruleIds,
      indicators: result.indicators,
    );
  } on ApiException {
    // Özet kaydı kontrolün sonucunu etkilemez.
  }
}
