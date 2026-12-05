import '../account/account.dart';
import 'backend.dart';

/// Sunucudaki grubu uygulamanın hesap modeline çevirir. Sayfalar aynı
/// [Account] nesnesini tuttuğu için yenileme nesnenin içini değiştirir.
class RemoteAccount {
  const RemoteAccount(this.backend);

  final Backend backend;

  /// Giriş yapan numaranın grubu ya da yöneticisi olduğu grup; yoksa null.
  Future<Account?> load() async {
    final group = await backend.group();
    if (group == null) return null;
    final account = Account(phone: group.owner.phone);
    await _fill(account, group);
    return account;
  }

  /// Grubu, olayları ve onayları sunucudan yeniden okur.
  Future<void> refresh(Account account) async {
    final group = await backend.group();
    if (group == null) throw const ApiException(404, 'no_group');
    await _fill(account, group);
  }

  /// Yeni olayları ve kişilerin değişen onay durumunu alır; ekranı yenilemek
  /// gerekiyorsa true.
  Future<bool> poll(Account account) async {
    var changed = await addNewEvents(account);
    final group = await backend.group();
    if (group == null) throw const ApiException(404, 'no_group');
    final before = '${_peopleKey(account)}|${account.plan.name}';
    account
      ..name = group.owner.name
      ..plan = group.plan;
    account.people
      ..clear()
      ..addAll([for (final person in group.people) person.toPerson()]);
    if (before != '${_peopleKey(account)}|${account.plan.name}') {
      account.revision++;
      changed = true;
    }
    return changed;
  }

  static String _peopleKey(Account account) => [
    for (final person in account.people)
      '${person.id}|${person.name}|${person.role.name}|${person.approved}',
  ].join(';');

  /// Yalnızca yeni olayları ekler: önce sunucudan gelenler, sonra eskiler.
  Future<bool> addNewEvents(Account account) async {
    final newest = account.events.where((e) => e.id != null).firstOrNull?.id;
    final fresh = await backend.events(after: newest);
    if (fresh.isEmpty) return false;
    _mergeEvents(account, fresh);
    account.revision++;
    return true;
  }

  Future<void> _fill(Account account, RemoteGroup group) async {
    final events = await backend.events();
    final agreements = await backend.agreements();

    account
      ..name = group.owner.name
      ..plan = group.plan;
    account.people
      ..clear()
      ..addAll([for (final person in group.people) person.toPerson()]);
    account.events
      ..clear()
      ..addAll(_ordered([for (final event in events) event.toEvent()]));
    account.agreements
      ..clear()
      ..addAll(agreements.documents);
    account.declarations
      ..clear()
      ..addAll(agreements.declarations);
    account.revision++;
  }

  void _mergeEvents(Account account, List<RemoteEvent> fresh) {
    final byId = {
      for (final event in account.events)
        if (event.id != null) event.id!: event,
    };
    for (final remote in fresh) {
      final known = byId[remote.id];
      if (known == null) {
        account.events.add(remote.toEvent());
      } else {
        // “ARIYOR” sonradan basılmış olabilir.
        known
          ..calledBy = remote.calledBy
          ..calledAt = remote.calledAt;
      }
    }
    final ordered = _ordered(List.of(account.events));
    account.events
      ..clear()
      ..addAll(ordered);
  }

  static List<GroupEvent> _ordered(List<GroupEvent> events) =>
      events..sort((a, b) => b.when.compareTo(a.when));
}
