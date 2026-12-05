import '../account/account.dart' show AlertLevel;

/// Kurumun çalışan sayısı aralığı; pakete esas olur. Fiyat uygulamada yoktur.
enum EmployeeRange {
  small('1-50 çalışan'),
  medium('51-250 çalışan'),
  large('251-1000 çalışan'),
  huge('1000’den fazla çalışan');

  const EmployeeRange(this.label);

  final String label;
}

/// Çalışanların ilettiği, birbirine benzeyen bildirimlerden oluşan saldırı
/// grubu. Güvenlik ekibi yalnızca özeti ve kaç çalışana geldiğini görür;
/// çalışanın adı ve mesajın kendisi hiçbir zaman taşınmaz.
class AttackCluster {
  AttackCluster({
    required this.title,
    required this.summary,
    required this.level,
    required this.employees,
    required this.firstSeen,
    required this.lastSeen,
    required this.channels,
    required this.advice,
    this.address,
    this.ruleReason,
    this.modelReason,
  });

  final String title;
  final String summary;
  final AlertLevel level;

  /// Aynı saldırıyı ileten çalışan sayısı.
  final int employees;
  final DateTime firstSeen;
  final DateTime lastSeen;
  final List<String> channels;

  /// Güvenlik ekibine ne yapması önerilir.
  final String advice;

  /// Tıklanamaz yazımla (`ornek[.]com`); resmî olmayan adres varsa.
  final String? address;
  final String? ruleReason;
  final String? modelReason;

  String? handledBy;
  DateTime? handledAt;

  bool get isOpen => handledBy == null;
}

class Organization {
  Organization({required this.name, required this.range, this.joined = 0});

  String name;
  final EmployeeRange range;

  /// Kurumun kanalına katılan çalışan sayısı.
  int joined;

  final List<AttackCluster> clusters = [];

  /// Önce yüksek risk, sonra daha çok çalışana gelen, sonra yeni olan.
  List<AttackCluster> get open =>
      [
        for (final cluster in clusters)
          if (cluster.isOpen) cluster,
      ]..sort((a, b) {
        final byLevel = a.level.index.compareTo(b.level.index);
        if (byLevel != 0) return byLevel;
        final byEmployees = b.employees.compareTo(a.employees);
        return byEmployees != 0
            ? byEmployees
            : b.lastSeen.compareTo(a.lastSeen);
      });

  /// En son ele alınan önde.
  List<AttackCluster> get handled => [
    for (final cluster in clusters)
      if (!cluster.isOpen) cluster,
  ]..sort((a, b) => b.handledAt!.compareTo(a.handledAt!));

  void markHandled(AttackCluster cluster, {required String by}) {
    cluster
      ..handledBy = by
      ..handledAt = DateTime.now();
  }

  void reopen(AttackCluster cluster) {
    cluster
      ..handledBy = null
      ..handledAt = null;
  }
}
