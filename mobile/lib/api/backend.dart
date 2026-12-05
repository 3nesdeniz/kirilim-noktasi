import 'dart:async';
import 'dart:convert';
import 'dart:io';

import '../account/account.dart';
import '../account/documents.dart';
import '../account/phone.dart';

/// Sunucunun döndürdüğü hata ya da ulaşılamama. [status] 0 ise ağ hatasıdır.
class ApiException implements Exception {
  const ApiException(this.status, this.code);

  /// Ağa hiç çıkılamadı ya da cevap gelmedi.
  const ApiException.network() : status = 0, code = 'network';

  final int status;
  final String code;

  /// Oturum yok ya da süresi doldu; yeniden giriş gerekir.
  bool get isUnauthorized => status == 401 && code == 'unauthorized';

  bool get isNetwork => status == 0;

  /// Kullanıcıya gösterilen metin; sunucu kodu hiçbir zaman olduğu gibi çıkmaz.
  String get message => switch (code) {
    'network' =>
      'Sunucuya ulaşılamadı. Bağlantıyı kontrol edip yeniden deneyin.',
    'unauthorized' => 'Oturum süresi doldu. Yeniden giriş yapın.',
    'wrong_code' => 'Kod yanlış. Tekrar deneyin.',
    'code_expired' => 'Kodun süresi doldu. Yeni kod isteyin.',
    'too_many_attempts' =>
      'Çok fazla deneme yapıldı. Biraz bekleyip yeniden deneyin.',
    'login_disabled' => 'Giriş şu an kapalı.',
    'invalid_phone' =>
      '5 ile başlayan 10 haneli cep telefonu numarasını girin.',
    'own_number' => 'Kendi numaranızı ekleyemezsiniz.',
    'already_registered' => 'Bu numara zaten bir grupta kayıtlı.',
    'number_in_another_group' => 'Bu numara başka bir grupta kayıtlı.',
    'plan_limit' =>
      'Paketteki yer doldu. Önce kişi çıkarın ya da paketi değiştirin.',
    'plan_not_available' => 'Bu paket seçilemez.',
    'not_allowed' => 'Bu işlem için yetkiniz yok.',
    'declaration_required' => 'Eklemek için bu kutuyu işaretleyin.',
    'no_group' ||
    'unknown_person' ||
    'unknown_event' => 'Kayıt bulunamadı. Ekranı yenileyin.',
    _ => 'Bir sorun oluştu. Yeniden deneyin.',
  };

  @override
  String toString() => 'ApiException($status, $code)';
}

/// Giriş cevabı. [role]: `owner`, `admin`, `protected`; numara hiçbir grupta
/// değilse null.
class LoginResult {
  const LoginResult({
    required this.token,
    required this.expiresAt,
    required this.role,
  });

  final String token;
  final DateTime expiresAt;
  final String? role;
}

Role _roleOf(String wire) => switch (wire) {
  'owner' => Role.founder,
  'admin' => Role.admin,
  _ => Role.protectedPerson,
};

String _wireOfRole(Role role) => switch (role) {
  Role.founder => 'owner',
  Role.admin => 'admin',
  Role.protectedPerson => 'protected',
};

Plan _planOf(String? wire) => switch (wire) {
  'large_family' => Plan.largeFamily,
  'corporate' => Plan.corporate,
  _ => Plan.free,
};

String wireOfPlan(Plan plan) => switch (plan) {
  Plan.free => 'free',
  Plan.largeFamily => 'large_family',
  Plan.corporate => 'corporate',
};

/// Sunucu UTC yazar; bölge eki yoksa da UTC sayılır.
DateTime _time(String value) {
  final hasZone =
      value.endsWith('Z') || RegExp(r'[+-]\d\d:?\d\d$').hasMatch(value);
  return DateTime.parse(hasZone ? value : '${value}Z').toLocal();
}

class RemotePerson {
  const RemotePerson({
    required this.id,
    required this.phone,
    required this.name,
    required this.role,
    required this.approved,
  });

  factory RemotePerson.fromJson(Map<String, dynamic> json) => RemotePerson(
    id: json['id'] as String,
    phone: normalizePhone(json['phone'] as String?) ?? '',
    name: (json['name'] as String?) ?? '',
    role: _roleOf(json['role'] as String? ?? 'protected'),
    approved: json['approved'] == true,
  );

  final String id;

  /// 5 ile başlayan 10 hane.
  final String phone;
  final String name;
  final Role role;
  final bool approved;

  Person toPerson() => Person(
    id: id,
    name: name,
    phone: phone,
    role: role == Role.founder ? Role.protectedPerson : role,
    approved: approved,
  );
}

class RemoteGroup {
  const RemoteGroup({
    required this.id,
    required this.plan,
    required this.viewerRole,
    required this.owner,
    required this.people,
  });

  factory RemoteGroup.fromJson(Map<String, dynamic> json) => RemoteGroup(
    id: json['id'] as String,
    plan: _planOf(json['plan'] as String?),
    viewerRole: _roleOf(json['viewer_role'] as String? ?? 'protected'),
    owner: RemotePerson.fromJson(json['owner'] as Map<String, dynamic>),
    people: [
      for (final person in (json['people'] as List? ?? const []))
        RemotePerson.fromJson(person as Map<String, dynamic>),
    ],
  );

  final String id;
  final Plan plan;
  final Role viewerRole;
  final RemotePerson owner;
  final List<RemotePerson> people;
}

class RemoteEvent {
  const RemoteEvent({
    required this.id,
    required this.who,
    required this.phone,
    required this.level,
    required this.title,
    required this.at,
    this.detail,
    this.advice,
    this.actor,
    this.calledBy,
    this.calledAt,
  });

  factory RemoteEvent.fromJson(Map<String, dynamic> json) => RemoteEvent(
    id: json['id'] as String,
    who: (json['who'] as String?) ?? '',
    phone: normalizePhone(json['phone'] as String?) ?? '',
    level: switch (json['level']) {
      'high_risk' => AlertLevel.high,
      'suspicious' => AlertLevel.suspicious,
      _ => null,
    },
    title: (json['title'] as String?) ?? '',
    detail: json['detail'] as String?,
    advice: json['advice'] as String?,
    actor: json['actor'] as String?,
    at: _time(json['at'] as String),
    calledBy: json['called_by'] as String?,
    calledAt: json['called_at'] == null
        ? null
        : _time(json['called_at'] as String),
  );

  final String id;
  final String who;

  /// Gruptan silinen kişide boş.
  final String phone;

  /// Uyarı seviyesi; grup kayıtlarında null.
  final AlertLevel? level;
  final String title;
  final String? detail;
  final String? advice;
  final String? actor;
  final DateTime at;
  final String? calledBy;
  final DateTime? calledAt;

  GroupEvent toEvent() =>
      GroupEvent(
          id: id,
          phone: phone,
          who: who,
          when: at,
          title: title,
          detail: detail,
          advice: advice,
          level: level,
          actor: actor,
        )
        ..calledBy = calledBy
        ..calledAt = calledAt;
}

/// Kullanıcının kendi metin onayları ve grubun kişi ekleme beyanları.
class RemoteAgreements {
  const RemoteAgreements({required this.documents, required this.declarations});

  factory RemoteAgreements.fromJson(Map<String, dynamic> json) {
    Agreement agreement(Map<String, dynamic> item) {
      final notice = item['document'] == 'notice';
      return Agreement(
        title: notice ? noticeTitle : termsTitle,
        version: (item['version'] as String?) ?? '',
        when: _time(item['at'] as String),
        action: item['action'] == 'accepted' ? 'Kabul edildi' : 'Gösterildi',
      );
    }

    return RemoteAgreements(
      documents: [
        for (final item in (json['documents'] as List? ?? const []))
          agreement(item as Map<String, dynamic>),
      ],
      declarations: [
        for (final item in (json['declarations'] as List? ?? const []))
          Declaration(
            by: ((item as Map<String, dynamic>)['by'] as String?) ?? '',
            name: (item['name'] as String?) ?? '',
            phoneEnding: (item['phone_ending'] as String?) ?? '',
            when: _time(item['at'] as String),
          ),
      ],
    );
  }

  final List<Agreement> documents;
  final List<Declaration> declarations;
}

class SavedEvent {
  const SavedEvent({required this.eventId, required this.shared});

  /// Kişi davete henüz “Evet” dememişse null: kayıt saklanmaz.
  final String? eventId;
  final bool shared;
}

/// Mobil uygulamanın konuştuğu API. Giriş yapılınca [token] dolar; uygulama
/// başka kimlik göndermez.
abstract interface class Backend {
  Uri get baseUrl;

  /// Giriş yoksa null.
  String? get token;

  Future<void> requestCode(String phone);
  Future<LoginResult> verify(String phone, String code);
  Future<void> logout();

  /// Numaranın grubu ya da yöneticisi olduğu grup; yoksa null.
  Future<RemoteGroup?> group();
  Future<RemoteGroup> saveGroup({String? name, Plan? plan});
  Future<void> deleteGroup();

  Future<RemotePerson> addPerson({required String phone, required String name});
  Future<RemotePerson> changePerson(String id, {String? name, Role? role});
  Future<void> removePerson(String id);

  /// [after]: bir kaydın `at` değeri ya da kimliği; yalnızca sonrakiler gelir.
  Future<List<RemoteEvent>> events({String? after});
  Future<RemoteEvent> calling(String eventId);

  Future<RemoteAgreements> agreements();
  Future<void> putAgreement({
    required String document,
    required String version,
    required String action,
  });

  /// Kontrol sonucunun özetini kaydeder. Ham metin gönderilmez.
  Future<SavedEvent> saveEvent({
    required AlertLevel level,
    required List<String> ruleIds,
    required Map<String, List<String>> indicators,
    bool shareWithAdmin = false,
  });
}

class HttpBackend implements Backend {
  HttpBackend({required this.baseUrl});

  @override
  final Uri baseUrl;

  static const _timeout = Duration(seconds: 30);

  String? _token;

  @override
  String? get token => _token;

  Future<Object?> _send(
    String method,
    String path, {
    Object? body,
    Map<String, String>? query,
    bool auth = true,
  }) async {
    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 10);
    try {
      final uri = baseUrl.replace(
        path: path,
        queryParameters: query?.isEmpty ?? true ? null : query,
      );
      final request = await client.openUrl(method, uri).timeout(_timeout);
      request.headers.set(HttpHeaders.acceptHeader, 'application/json');
      if (auth && _token != null) {
        request.headers.set(HttpHeaders.authorizationHeader, 'Bearer $_token');
      }
      if (body != null) {
        request.headers.contentType = ContentType.json;
        request.add(utf8.encode(jsonEncode(body)));
      }
      final response = await request.close().timeout(_timeout);
      final text = await response
          .transform(utf8.decoder)
          .join()
          .timeout(_timeout);

      if (response.statusCode >= 400) {
        final error = _errorCode(text);
        if (response.statusCode == 401 && error == 'unauthorized') {
          _token = null;
        }
        throw ApiException(response.statusCode, error);
      }
      return text.isEmpty ? null : jsonDecode(text);
    } on ApiException {
      rethrow;
    } on FormatException {
      throw const ApiException(502, 'invalid_response');
    } on IOException {
      throw const ApiException.network();
    } on TimeoutException {
      throw const ApiException.network();
    } finally {
      client.close(force: true);
    }
  }

  static String _errorCode(String text) {
    try {
      return (jsonDecode(text) as Map)['error'] as String? ?? 'unknown';
    } on Object {
      return 'unknown';
    }
  }

  Map<String, dynamic> _map(Object? json) => json is Map<String, dynamic>
      ? json
      : throw const ApiException(502, 'invalid_response');

  @override
  Future<void> requestCode(String phone) async {
    await _send('POST', '/auth/code', body: {'phone': phone}, auth: false);
  }

  @override
  Future<LoginResult> verify(String phone, String code) async {
    final json = _map(
      await _send(
        'POST',
        '/auth/verify',
        body: {'phone': phone, 'code': code},
        auth: false,
      ),
    );
    final token = json['token'] as String?;
    if (token == null || token.isEmpty) {
      throw const ApiException(502, 'invalid_response');
    }
    _token = token;
    return LoginResult(
      token: token,
      expiresAt: _time(json['expires_at'] as String),
      role: json['role'] as String?,
    );
  }

  @override
  Future<void> logout() async {
    try {
      if (_token != null) await _send('POST', '/auth/logout');
    } finally {
      _token = null;
    }
  }

  @override
  Future<RemoteGroup?> group() async {
    try {
      return RemoteGroup.fromJson(_map(await _send('GET', '/app/group')));
    } on ApiException catch (error) {
      if (error.status == 404 && error.code == 'no_group') return null;
      rethrow;
    }
  }

  @override
  Future<RemoteGroup> saveGroup({String? name, Plan? plan}) async =>
      RemoteGroup.fromJson(
        _map(
          await _send(
            'PUT',
            '/app/group',
            body: {'name': ?name, if (plan != null) 'plan': wireOfPlan(plan)},
          ),
        ),
      );

  @override
  Future<void> deleteGroup() async {
    await _send('DELETE', '/app/group');
  }

  @override
  Future<RemotePerson> addPerson({
    required String phone,
    required String name,
  }) async => RemotePerson.fromJson(
    _map(
      await _send(
        'POST',
        '/app/people',
        body: {'phone': phone, 'name': name, 'declared': true},
      ),
    ),
  );

  @override
  Future<RemotePerson> changePerson(
    String id, {
    String? name,
    Role? role,
  }) async => RemotePerson.fromJson(
    _map(
      await _send(
        'PATCH',
        '/app/people/${Uri.encodeComponent(id)}',
        body: {'name': ?name, if (role != null) 'role': _wireOfRole(role)},
      ),
    ),
  );

  @override
  Future<void> removePerson(String id) async {
    await _send('DELETE', '/app/people/${Uri.encodeComponent(id)}');
  }

  @override
  Future<List<RemoteEvent>> events({String? after}) async {
    final json = await _send('GET', '/app/events', query: {'after': ?after});
    if (json is! List) throw const ApiException(502, 'invalid_response');
    return [
      for (final item in json)
        RemoteEvent.fromJson(item as Map<String, dynamic>),
    ];
  }

  @override
  Future<RemoteEvent> calling(String eventId) async => RemoteEvent.fromJson(
    _map(
      await _send(
        'POST',
        '/app/events/${Uri.encodeComponent(eventId)}/calling',
      ),
    ),
  );

  @override
  Future<RemoteAgreements> agreements() async =>
      RemoteAgreements.fromJson(_map(await _send('GET', '/app/agreements')));

  @override
  Future<void> putAgreement({
    required String document,
    required String version,
    required String action,
  }) async {
    await _send(
      'PUT',
      '/app/agreements',
      body: {'document': document, 'version': version, 'action': action},
    );
  }

  @override
  Future<SavedEvent> saveEvent({
    required AlertLevel level,
    required List<String> ruleIds,
    required Map<String, List<String>> indicators,
    bool shareWithAdmin = false,
  }) async {
    final json = _map(
      await _send(
        'POST',
        '/app/events',
        body: {
          'level': level == AlertLevel.high ? 'high_risk' : 'suspicious',
          'rule_ids': ruleIds,
          'indicators': indicators,
          'share_with_admin': shareWithAdmin,
        },
      ),
    );
    return SavedEvent(
      eventId: json['event_id'] as String?,
      shared: json['shared'] == true,
    );
  }
}
