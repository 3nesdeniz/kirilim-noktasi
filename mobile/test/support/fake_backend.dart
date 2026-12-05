import 'package:kalkanmobile/account/account.dart';
import 'package:kalkanmobile/api/backend.dart';

/// Sözleşmeyi bellekte taklit eden sahte sunucu. Çağrıları [calls] içine
/// yazar; [fail] doluysa sıradaki çağrı o kodla reddedilir.
class FakeBackend implements Backend {
  FakeBackend({
    this.code = '123456',
    this.role,
    this.stored,
    List<RemoteEvent>? events,
  }) : events_ = events ?? [];

  /// Giriş kodu.
  final String code;

  /// Girişte dönen rol; numara hiçbir grupta değilse null.
  String? role;

  /// Sunucuda duran grup.
  RemoteGroup? stored;
  final List<RemoteEvent> events_;
  final calls = <String>[];
  final saved = <({AlertLevel level, List<String> ruleIds})>[];
  final agreementsPut = <String>[];
  ApiException? fail;
  String? _token;

  @override
  Uri get baseUrl => Uri.parse('http://fake.example');

  @override
  String? get token => _token;

  T _run<T>(String call, T Function() body) {
    calls.add(call);
    if (fail case final error?) {
      fail = null;
      throw error;
    }
    return body();
  }

  @override
  Future<void> requestCode(String phone) async =>
      _run('requestCode $phone', () {});

  @override
  Future<LoginResult> verify(String phone, String code) async =>
      _run('verify $phone', () {
        if (code != this.code) throw const ApiException(401, 'wrong_code');
        _token = 'fake-token';
        return LoginResult(
          token: 'fake-token',
          expiresAt: DateTime.now().add(const Duration(days: 30)),
          role: role,
        );
      });

  @override
  Future<void> logout() async => _run('logout', () => _token = null);

  @override
  Future<RemoteGroup?> group() async => _run('group', () => stored);

  @override
  Future<RemoteGroup> saveGroup({String? name, Plan? plan}) async =>
      _run('saveGroup name=$name plan=${plan?.name}', () {
        final current = stored;
        final owner = RemotePerson(
          id: current?.owner.id ?? 'owner',
          phone: current?.owner.phone ?? '5000000042',
          name: name ?? current?.owner.name ?? '',
          role: Role.founder,
          approved: true,
        );
        return stored = RemoteGroup(
          id: 'g1',
          plan: plan ?? current?.plan ?? Plan.free,
          viewerRole: Role.founder,
          owner: owner,
          people: current?.people ?? [],
        );
      });

  @override
  Future<void> deleteGroup() async => _run('deleteGroup', () => stored = null);

  @override
  Future<RemotePerson> addPerson({
    required String phone,
    required String name,
  }) async => _run('addPerson $phone $name', () {
    final current = stored!;
    if (current.people.any((p) => p.phone == phone)) {
      throw const ApiException(409, 'already_registered');
    }
    final person = RemotePerson(
      id: 'p${current.people.length + 1}',
      phone: phone,
      name: name,
      role: Role.protectedPerson,
      approved: false,
    );
    stored = RemoteGroup(
      id: current.id,
      plan: current.plan,
      viewerRole: current.viewerRole,
      owner: current.owner,
      people: [...current.people, person],
    );
    return person;
  });

  @override
  Future<RemotePerson> changePerson(
    String id, {
    String? name,
    Role? role,
  }) async => _run('changePerson $id name=$name role=${role?.name}', () {
    final current = stored!;
    late RemotePerson updated;
    stored = RemoteGroup(
      id: current.id,
      plan: current.plan,
      viewerRole: current.viewerRole,
      owner: current.owner,
      people: [
        for (final p in current.people)
          if (p.id == id)
            updated = RemotePerson(
              id: p.id,
              phone: p.phone,
              name: name ?? p.name,
              role: role ?? p.role,
              approved: p.approved,
            )
          else
            p,
      ],
    );
    return updated;
  });

  @override
  Future<void> removePerson(String id) async => _run('removePerson $id', () {
    final current = stored!;
    stored = RemoteGroup(
      id: current.id,
      plan: current.plan,
      viewerRole: current.viewerRole,
      owner: current.owner,
      people: [
        for (final p in current.people)
          if (p.id != id) p,
      ],
    );
  });

  @override
  Future<List<RemoteEvent>> events({String? after}) async =>
      _run('events after=$after', () {
        if (after == null) return List.of(events_);
        final index = events_.indexWhere((e) => e.id == after);
        return index <= 0 ? <RemoteEvent>[] : events_.sublist(0, index);
      });

  @override
  Future<RemoteEvent> calling(String eventId) async =>
      _run('calling $eventId', () {
        final index = events_.indexWhere((e) => e.id == eventId);
        final old = events_[index];
        return events_[index] = RemoteEvent(
          id: old.id,
          who: old.who,
          phone: old.phone,
          level: old.level,
          title: old.title,
          at: old.at,
          detail: old.detail,
          advice: old.advice,
          calledBy: stored?.owner.name ?? 'Ben',
          calledAt: DateTime.now(),
        );
      });

  @override
  Future<RemoteAgreements> agreements() async => _run(
    'agreements',
    () => const RemoteAgreements(documents: [], declarations: []),
  );

  @override
  Future<void> putAgreement({
    required String document,
    required String version,
    required String action,
  }) async => _run('putAgreement $document $action', () {
    agreementsPut.add('$document:$action');
  });

  @override
  Future<SavedEvent> saveEvent({
    required AlertLevel level,
    required List<String> ruleIds,
    required Map<String, List<String>> indicators,
    bool shareWithAdmin = false,
  }) async => _run('saveEvent ${level.name}', () {
    saved.add((level: level, ruleIds: ruleIds));
    return const SavedEvent(eventId: 'e-new', shared: true);
  });
}
