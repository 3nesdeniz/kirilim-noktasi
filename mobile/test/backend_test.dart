import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:kalkanmobile/account/account.dart';
import 'package:kalkanmobile/api/backend.dart';
import 'package:kalkanmobile/api/remote_account.dart';

/// Backend’in bildirdiği sözleşmeyi taklit eden küçük bir yerel sunucu.
/// İstekleri kaydeder; cevapları testler belirler.
class _Server {
  _Server(this._http) {
    _http.listen((request) async {
      final body = await utf8.decoder.bind(request).join();
      requests.add((
        method: request.method,
        path: request.uri.path,
        query: request.uri.queryParameters,
        authorization: request.headers.value('authorization'),
        legacy: [
          request.headers.value('x-kalkan-key'),
          request.headers.value('x-kalkan-phone'),
        ].nonNulls.toList(),
        body: body.isEmpty ? null : jsonDecode(body),
      ));
      final answer = answers['${request.method} ${request.uri.path}'];
      final (status, json) = answer ?? (404, {'error': 'not_found'});
      request.response.statusCode = status;
      if (json != null) {
        request.response.headers.contentType = ContentType.json;
        request.response.write(jsonEncode(json));
      }
      await request.response.close();
    });
  }

  static Future<_Server> start() async =>
      _Server(await HttpServer.bind(InternetAddress.loopbackIPv4, 0));

  final HttpServer _http;
  final answers = <String, (int, Object?)>{};
  final requests =
      <
        ({
          String method,
          String path,
          Map<String, String> query,
          String? authorization,
          List<String> legacy,
          Object? body,
        })
      >[];

  Uri get url => Uri.parse('http://127.0.0.1:${_http.port}');

  Future<void> stop() => _http.close(force: true);
}

const _owner = {
  'id': 'm1',
  'phone': '+905000000100',
  'name': 'Zeynep',
  'role': 'owner',
  'approved': true,
  'notify': true,
};

const _anne = {
  'id': 'm2',
  'phone': '+905000000001',
  'name': 'Anne',
  'role': 'protected',
  'approved': true,
  'notify': true,
};

const _groupJson = {
  'id': 'g1',
  'plan': 'large_family',
  'viewer_role': 'owner',
  'owner': _owner,
  'people': [
    _anne,
    {
      'id': 'm3',
      'phone': '+905000000003',
      'name': '',
      'role': 'admin',
      'approved': false,
      'notify': false,
    },
  ],
};

void main() {
  late _Server server;
  late HttpBackend backend;

  setUp(() async {
    server = await _Server.start();
    backend = HttpBackend(baseUrl: server.url);
  });

  tearDown(() => server.stop());

  Future<void> login() async {
    server.answers['POST /auth/verify'] = (
      200,
      {'token': 'tok-1', 'expires_at': '2026-12-06T10:00:00Z', 'role': 'owner'},
    );
    await backend.verify('5000000100', '123456');
  }

  test(
    'login sends the phone and code, then every call carries the token',
    () async {
      server.answers['POST /auth/code'] = (204, null);
      await backend.requestCode('5000000100');
      expect(server.requests.single.body, {'phone': '5000000100'});
      expect(server.requests.single.authorization, isNull);

      await login();
      final result = await backend.verify('5000000100', '123456');
      expect(result.token, 'tok-1');
      expect(result.role, 'owner');
      expect(result.expiresAt.toUtc(), DateTime.utc(2026, 12, 6, 10));
      expect(backend.token, 'tok-1');

      server.answers['GET /app/group'] = (200, _groupJson);
      await backend.group();
      final call = server.requests.last;
      expect(call.authorization, 'Bearer tok-1');
      // Paylaşılan anahtar ve telefon başlığı uygulamadan hiç gitmez.
      expect(
        server.requests.every((request) => request.legacy.isEmpty),
        isTrue,
      );
    },
  );

  test('a wrong code is reported with its code and no token is kept', () async {
    server.answers['POST /auth/verify'] = (401, {'error': 'wrong_code'});
    await expectLater(
      backend.verify('5000000100', '000000'),
      throwsA(
        isA<ApiException>()
            .having((e) => e.code, 'code', 'wrong_code')
            .having((e) => e.message, 'message', 'Kod yanlış. Tekrar deneyin.'),
      ),
    );
    expect(backend.token, isNull);
  });

  test('every documented error code has a readable message', () {
    for (final code in [
      'wrong_code',
      'code_expired',
      'too_many_attempts',
      'login_disabled',
      'invalid_phone',
      'own_number',
      'already_registered',
      'number_in_another_group',
      'plan_limit',
      'plan_not_available',
      'not_allowed',
      'declaration_required',
      'no_group',
      'unknown_person',
      'unknown_event',
      'unauthorized',
    ]) {
      final message = ApiException(400, code).message;
      expect(
        message,
        isNot('Bir sorun oluştu. Yeniden deneyin.'),
        reason: code,
      );
      expect(message, isNot(contains('_')), reason: code);
    }
    expect(
      const ApiException(500, 'whatever').message,
      'Bir sorun oluştu. Yeniden deneyin.',
    );
  });

  test(
    'an expired session clears the token and asks to log in again',
    () async {
      await login();
      server.answers['GET /app/group'] = (401, {'error': 'unauthorized'});
      await expectLater(
        backend.group(),
        throwsA(
          isA<ApiException>().having((e) => e.isUnauthorized, 'auth', true),
        ),
      );
      expect(backend.token, isNull);
    },
  );

  test('an unreachable server is a network error, not a crash', () async {
    final dead = HttpBackend(baseUrl: Uri.parse('http://127.0.0.1:1'));
    await expectLater(
      dead.group(),
      throwsA(isA<ApiException>().having((e) => e.isNetwork, 'network', true)),
    );
  });

  test(
    'the group becomes an account with roles, ids and local phones',
    () async {
      await login();
      server.answers['GET /app/group'] = (200, _groupJson);
      server.answers['GET /app/events'] = (
        200,
        [
          {
            'id': 'e2',
            'member_id': 'm2',
            'who': 'Anne',
            'phone': '+905000000001',
            'level': 'high_risk',
            'title': 'Yüksek riskli mesaj',
            'detail': 'Özet',
            'advice': 'Arayın',
            'actor': null,
            // Bölge eki yok: UTC sayılır.
            'at': '2026-12-05T10:00:00',
            'called_by': 'Mehmet',
            'called_at': '2026-12-05T10:05:00Z',
          },
          {
            'id': 'e1',
            'member_id': 'm2',
            'who': 'Anne',
            'phone': null,
            'level': null,
            'title': 'Gruba eklendi',
            'detail': null,
            'advice': null,
            'actor': 'Zeynep',
            'at': '2026-12-04T09:00:00Z',
            'called_by': null,
            'called_at': null,
          },
        ],
      );
      server.answers['GET /app/agreements'] = (
        200,
        {
          'documents': [
            {
              'document': 'terms',
              'version': 'Taslak 0.1',
              'action': 'accepted',
              'at': '2026-12-04T08:00:00Z',
            },
            {
              'document': 'notice',
              'version': 'Taslak 0.1',
              'action': 'shown',
              'at': '2026-12-04T08:00:00Z',
            },
          ],
          'declarations': [
            {
              'member_id': 'm2',
              'name': 'Anne',
              'phone_ending': '01',
              'by': 'Zeynep',
              'at': '2026-12-04T09:00:00Z',
            },
          ],
        },
      );

      final account = (await RemoteAccount(backend).load())!;
      expect(account.phone, '5000000100');
      expect(account.name, 'Zeynep');
      expect(account.plan, Plan.largeFamily);
      expect(account.people.map((p) => (p.id, p.phone, p.role)), [
        ('m2', '5000000001', Role.protectedPerson),
        ('m3', '5000000003', Role.admin),
      ]);
      expect(account.people.last.approved, isFalse);

      expect(account.events.map((e) => e.id), ['e2', 'e1']);
      final alert = account.events.first;
      expect(alert.level, AlertLevel.high);
      expect(alert.when.toUtc(), DateTime.utc(2026, 12, 5, 10));
      expect(alert.calledBy, 'Mehmet');
      expect(account.openAlerts, isEmpty);
      expect(account.events.last.level, isNull);
      expect(account.events.last.phone, isEmpty);

      expect(account.agreements.map((a) => (a.title, a.action)), [
        ('Kullanım koşulları', 'Kabul edildi'),
        ('Aydınlatma metni', 'Gösterildi'),
      ]);
      expect(account.declarations.single.phoneEnding, '01');
      expect(account.declarations.single.by, 'Zeynep');
    },
  );

  test('a number with no group gives no account', () async {
    await login();
    server.answers['GET /app/group'] = (404, {'error': 'no_group'});
    expect(await RemoteAccount(backend).load(), isNull);
  });

  test('group and people calls use the documented paths and bodies', () async {
    await login();
    server.answers['PUT /app/group'] = (201, _groupJson);
    await backend.saveGroup(name: 'Zeynep', plan: Plan.largeFamily);
    expect(server.requests.last.body, {
      'name': 'Zeynep',
      'plan': 'large_family',
    });

    server.answers['POST /app/people'] = (201, _anne);
    final person = await backend.addPerson(phone: '5000000001', name: 'Anne');
    expect(server.requests.last.body, {
      'phone': '5000000001',
      'name': 'Anne',
      'declared': true,
    });
    expect(person.id, 'm2');

    server.answers['PATCH /app/people/m2'] = (200, _anne);
    await backend.changePerson('m2', role: Role.admin);
    expect(server.requests.last.body, {'role': 'admin'});
    await backend.changePerson('m2', name: 'Anneannem');
    expect(server.requests.last.body, {'name': 'Anneannem'});

    server.answers['DELETE /app/people/m2'] = (204, null);
    await backend.removePerson('m2');
    expect(server.requests.last.method, 'DELETE');

    server.answers['DELETE /app/group'] = (204, null);
    await backend.deleteGroup();
    expect(server.requests.last.path, '/app/group');

    server.answers['POST /app/people'] = (409, {'error': 'plan_limit'});
    await expectLater(
      backend.addPerson(phone: '5000000009', name: ''),
      throwsA(isA<ApiException>().having((e) => e.code, 'code', 'plan_limit')),
    );
  });

  test('refresh asks only for events after the newest one', () async {
    await login();
    server.answers['GET /app/group'] = (200, _groupJson);
    server.answers['GET /app/agreements'] = (
      200,
      {'documents': [], 'declarations': []},
    );
    server.answers['GET /app/events'] = (
      200,
      [
        {
          'id': 'e1',
          'who': 'Anne',
          'level': 'suspicious',
          'title': 'Şüpheli mesaj',
          'at': '2026-12-05T10:00:00Z',
        },
      ],
    );
    final remote = RemoteAccount(backend);
    final account = (await remote.load())!;
    expect(account.events.single.id, 'e1');

    server.answers['GET /app/events'] = (
      200,
      [
        {
          'id': 'e2',
          'who': 'Anne',
          'level': 'high_risk',
          'title': 'Yüksek riskli mesaj',
          'at': '2026-12-05T11:00:00Z',
        },
        // Eski kayıt sonradan “ARIYOR” aldı.
        {
          'id': 'e1',
          'who': 'Anne',
          'level': 'suspicious',
          'title': 'Şüpheli mesaj',
          'at': '2026-12-05T10:00:00Z',
          'called_by': 'Mehmet',
          'called_at': '2026-12-05T11:05:00Z',
        },
      ],
    );
    expect(await remote.addNewEvents(account), isTrue);
    expect(server.requests.last.query, {'after': 'e1'});
    expect(account.events.map((e) => e.id), ['e2', 'e1']);
    expect(account.events.last.calledBy, 'Mehmet');

    server.answers['GET /app/events'] = (200, <Object>[]);
    expect(await remote.addNewEvents(account), isFalse);
    expect(server.requests.last.query, {'after': 'e2'});
  });

  test('calling and agreements use their own paths', () async {
    await login();
    server.answers['POST /app/events/e1/calling'] = (
      200,
      {
        'id': 'e1',
        'who': 'Anne',
        'level': 'high_risk',
        'title': 'x',
        'at': '2026-12-05T10:00:00Z',
        'called_by': 'Zeynep',
        'called_at': '2026-12-05T10:01:00Z',
      },
    );
    final event = await backend.calling('e1');
    expect(event.calledBy, 'Zeynep');

    server.answers['PUT /app/agreements'] = (200, {'document': 'terms'});
    await backend.putAgreement(
      document: 'terms',
      version: 'Taslak 0.1',
      action: 'accepted',
    );
    expect(server.requests.last.body, {
      'document': 'terms',
      'version': 'Taslak 0.1',
      'action': 'accepted',
    });
  });

  test('a check summary carries ids and hashes only, never text', () async {
    await login();
    server.answers['POST /app/events'] = (
      201,
      {'event_id': 'e9', 'shared': true},
    );
    final saved = await backend.saveEvent(
      level: AlertLevel.high,
      ruleIds: const ['R15', 'D1'],
      indicators: const {
        'domains': ['ornek.example'],
        'ibans': <String>[],
        'phones': <String>[],
      },
    );
    expect(saved.eventId, 'e9');
    expect(saved.shared, isTrue);
    expect(server.requests.last.body, {
      'level': 'high_risk',
      'rule_ids': ['R15', 'D1'],
      'indicators': {
        'domains': ['ornek.example'],
        'ibans': <String>[],
        'phones': <String>[],
      },
      'share_with_admin': false,
    });

    // Davete henüz “Evet” denmemişse sunucu saklamaz.
    server.answers['POST /app/events'] = (
      200,
      {'event_id': null, 'shared': false},
    );
    final dropped = await backend.saveEvent(
      level: AlertLevel.suspicious,
      ruleIds: const [],
      indicators: const {},
    );
    expect(dropped.eventId, isNull);
  });

  test('logging out forgets the token even if the server is down', () async {
    await login();
    await server.stop();
    await expectLater(backend.logout(), throwsA(isA<ApiException>()));
    expect(backend.token, isNull);
  });
}
