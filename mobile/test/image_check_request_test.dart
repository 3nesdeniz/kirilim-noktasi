import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:kalkanmobile/check/message_checker.dart';

import 'check_test.dart' show tinyPng;

void main() {
  test('image_check goes only on the first call of the photo screen', () async {
    final bodies = <Map<String, dynamic>>[];
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    addTearDown(() => server.close(force: true));
    server.listen((request) async {
      bodies.add(
        jsonDecode(await utf8.decoder.bind(request).join())
            as Map<String, dynamic>,
      );
      request.response.headers.contentType = ContentType.json;
      request.response.write(
        jsonEncode({'status': 'unreadable', 'ai_image_failed': true}),
      );
      await request.response.close();
    });
    final checker = HttpMessageChecker(
      baseUrl: Uri.parse('http://127.0.0.1:${server.port}'),
    );

    final photo = CheckMessage.image(tinyPng, imageCheck: true);
    expect((await checker.check(photo)).aiImageFailed, isTrue);
    await checker.check(photo, extraction: const {'text': 'x'});
    await checker.check(CheckMessage.image(tinyPng));
    await checker.check(const CheckMessage.text('Merhaba'));

    expect(bodies.map((body) => body['image_check']), [true, null, null, null]);
  });
}
