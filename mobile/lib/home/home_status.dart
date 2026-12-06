import '../account/account.dart';
import '../corporate/organization.dart';

/// Durum alanının rengi. Kırmızı yalnızca yüksek riskli uyarıdadır.
/// Yeşil yoktur; ürün hiçbir duruma "güvenli" demez.
enum StatusTone { calm, attention, danger }

enum StatusAction {
  howTo('Nasıl kontrol edilir?'),
  addPerson('Kişi ekle'),
  showPeople('Kişileri gör'),
  showAlerts('Uyarıyı gör'),
  showCluster('Saldırıyı gör'),
  checkMessage('Mesaj kontrol et');

  const StatusAction(this.label);

  final String label;
}

/// Ana sayfanın üstünde gösterilen tek durum.
class HomeStatus {
  const HomeStatus({
    required this.tone,
    required this.title,
    required this.detail,
    required this.action,
    this.otherCount = 0,
  });

  /// Hesaptaki en önemli konuyu seçer: yüksek riskli uyarı, şüpheli uyarı,
  /// paket sınırı. Hiçbiri yoksa sakin durum döner.
  factory HomeStatus.of(Account account) {
    final issues = [
      ?_alertIssue(account, AlertLevel.high),
      ?_alertIssue(account, AlertLevel.suspicious),
      ?_limitIssue(account),
    ];
    if (issues.isNotEmpty) {
      final top = issues.first;
      return HomeStatus(
        tone: top.tone,
        title: top.title,
        detail: top.detail,
        action: top.action,
        otherCount: issues.length - 1,
      );
    }
    if (account.people.isEmpty) {
      return const HomeStatus(
        tone: StatusTone.calm,
        title: 'Henüz kimse eklenmedi',
        detail: 'Yakınınızı ekleyin, uyarı özetleri size gelsin.',
        action: StatusAction.addPerson,
      );
    }
    return const HomeStatus(
      tone: StatusTone.calm,
      title: 'Bekleyen uyarı yok',
      detail: 'Para, bağlantı veya kod istenirse acele etmeyin.',
      action: StatusAction.howTo,
    );
  }

  /// Kurum panelinin durumu: açık saldırı grupları. Kırmızı yalnızca yüksek
  /// riskli bir grup açıkken, hiçbiri yoksa sakin mavi; yeşil ve “güvenli” yok.
  factory HomeStatus.corporate(Organization organization) {
    final open = organization.open;
    if (open.isEmpty) {
      return HomeStatus(
        tone: StatusTone.calm,
        title: organization.clusters.isEmpty
            ? 'Henüz bildirim yok'
            : 'Açık saldırı grubu yok',
        detail:
            'Çalışanlar şüpheli mesaj ilettiğinde aynı saldırılar burada '
            'gruplanır.',
        action: StatusAction.checkMessage,
      );
    }
    final hasHigh = open.any((c) => c.level == AlertLevel.high);
    final widest = open.map((c) => c.employees).reduce((a, b) => a > b ? a : b);
    return HomeStatus(
      tone: hasHigh ? StatusTone.danger : StatusTone.attention,
      title: open.length == 1
          ? (hasHigh ? 'Yüksek riskli saldırı grubu' : 'Şüpheli saldırı grubu')
          : '${open.length} açık saldırı grubu',
      detail: 'En yaygını $widest çalışana geldi.',
      action: StatusAction.showCluster,
    );
  }

  final StatusTone tone;
  final String title;
  final String detail;
  final StatusAction action;

  /// Gösterilenden başka ilgilenilmesi gereken konu sayısı.
  final int otherCount;

  static HomeStatus? _alertIssue(Account account, AlertLevel level) {
    final alerts = account.openAlerts.where((a) => a.level == level).toList();
    if (alerts.isEmpty) return null;

    final isHigh = level == AlertLevel.high;
    final kind = isHigh ? 'yüksek riskli' : 'şüpheli';
    final title = alerts.length > 1
        ? '${alerts.length} $kind uyarı'
        : isHigh
        ? 'Yüksek riskli uyarı'
        : 'Şüpheli uyarı';
    return HomeStatus(
      tone: isHigh ? StatusTone.danger : StatusTone.attention,
      title: title,
      detail:
          '${alerts.first.who}: '
          '${isHigh ? 'hemen arayın.' : 'arayıp sorun.'}',
      action: StatusAction.showAlerts,
    );
  }

  static HomeStatus? _limitIssue(Account account) {
    final limit = account.plan.personLimit;
    if (limit == null) return null;

    final count = account.protectedCount;
    // Tek kişilik pakette "1 yer kaldı" denmez; yalnızca dolunca söylenir.
    if (count < (limit > 1 ? limit - 1 : limit)) return null;
    return HomeStatus(
      tone: StatusTone.attention,
      title: count < limit ? 'Pakette 1 yer kaldı' : 'Paketiniz doldu',
      detail: '$count / $limit kişi ekli.',
      action: StatusAction.showPeople,
    );
  }
}
