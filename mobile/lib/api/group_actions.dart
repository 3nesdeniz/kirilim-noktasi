import 'package:flutter/widgets.dart';

import '../account/account.dart';
import '../account/documents.dart';
import 'backend.dart';
import 'backend_scope.dart';
import 'remote_account.dart';

/// Hata için kullanıcıya gösterilecek metin.
String errorMessage(Object error) => switch (error) {
  ApiException() => error.message,
  StateError() => error.message,
  _ => 'Bir sorun oluştu. Yeniden deneyin.',
};

/// Grup değişikliklerinin tek kapısı. Sunucu yoksa yerel modeli değiştirir;
/// varsa önce sunucuya yazar, sonra modeli sunucudan yeniler. Hata olursa
/// model değişmez.
class GroupActions {
  GroupActions(this.account, this.backend);

  factory GroupActions.of(BuildContext context, Account account) =>
      GroupActions(account, BackendScope.maybeOf(context));

  final Account account;
  final Backend? backend;

  Future<void> _refresh() => RemoteAccount(backend!).refresh(account);

  /// Kayıtta: adı ve paketi sunucuda grup olarak kurar.
  Future<void> createGroup() async {
    final backend = this.backend;
    if (backend == null) return;
    await backend.saveGroup(name: account.name, plan: account.plan);
    await _refresh();
  }

  /// Kayıtta kabul edilen metinler. Grup kurulmadan da yazılabilir.
  Future<void> recordTerms() async {
    final backend = this.backend;
    if (backend == null) return;
    await backend.putAgreement(
      document: 'terms',
      version: documentsVersion,
      action: 'accepted',
    );
    await backend.putAgreement(
      document: 'notice',
      version: documentsVersion,
      action: 'shown',
    );
  }

  Future<void> addPerson(Person person, {required String by}) async {
    final backend = this.backend;
    if (backend == null) return account.addPerson(person, by: by);
    if (!account.canManagePeople(by)) {
      throw StateError('Kişi ekleme yetkisi yok.');
    }
    await backend.addPerson(phone: person.phone, name: person.name);
    await _refresh();
  }

  Future<void> removePerson(Person person, {required String by}) async {
    final backend = this.backend;
    if (backend == null) return account.removePerson(person, by: by);
    if (!account.canRemove(by, person) || person.id == null) {
      throw StateError('Çıkarma yetkisi yok.');
    }
    await backend.removePerson(person.id!);
    await _refresh();
  }

  Future<void> setRole(Person person, Role role, {required String by}) async {
    final backend = this.backend;
    if (backend == null) return account.setRole(person, role, by: by);
    if (!account.canChangeRoles(by) || person.id == null) {
      throw StateError('Rol verme yetkisi yok.');
    }
    await backend.changePerson(person.id!, role: role);
    await _refresh();
  }

  Future<void> setPlan(Plan plan, {required String by}) async {
    final backend = this.backend;
    if (backend == null) return account.setPlan(plan, by: by);
    if (account.roleOf(by) != Role.founder ||
        account.isCorporate ||
        !account.availablePlans.contains(plan) ||
        !account.fitsPlan(plan)) {
      throw StateError('Paket değiştirilemez.');
    }
    await backend.saveGroup(plan: plan);
    await _refresh();
  }

  /// [viewer] kendi adını değiştirir.
  Future<void> rename(String viewer, String name) async {
    final backend = this.backend;
    if (backend == null) return account.rename(viewer, name);
    if (viewer == account.phone) {
      await backend.saveGroup(name: name);
    } else {
      final id = account.personWith(viewer)?.id;
      if (id == null) throw StateError('Kişi bulunamadı.');
      await backend.changePerson(id, name: name);
    }
    await _refresh();
  }

  /// Kurucu hesabını siler; yönetici yalnızca gruptan ayrılır.
  Future<void> leaveOrDelete(String viewer) async {
    final backend = this.backend;
    if (backend == null) return;
    if (viewer == account.phone) {
      await backend.deleteGroup();
    } else {
      final id = account.personWith(viewer)?.id;
      if (id == null) throw StateError('Kişi bulunamadı.');
      await backend.removePerson(id);
    }
  }

  Future<void> markCalling(GroupEvent event, {required String by}) async {
    final backend = this.backend;
    if (backend == null) return account.markCalling(event, by: by);
    final id = event.id;
    if (id == null) throw StateError('Kayıt bulunamadı.');
    final updated = await backend.calling(id);
    event
      ..calledBy = updated.calledBy
      ..calledAt = updated.calledAt;
  }

  /// Yeni olayları ve kişilerin onay durumunu çeker; ekranı yenilemek
  /// gerekiyorsa true.
  Future<bool> pollEvents() async {
    final backend = this.backend;
    if (backend == null) return false;
    return RemoteAccount(backend).poll(account);
  }
}
