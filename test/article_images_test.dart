import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:nauwoo/services/article_images.dart';

Uint8List pngOf(int size) => Uint8List.fromList([
  0x89, 0x50, 0x4e, 0x47, ...List.filled(size - 4, 7), //
]);

http.StreamedResponse image(
  Uint8List body, {
  String type = 'image/png',
  int status = 200,
  Map<String, String> extra = const {},
}) => http.StreamedResponse(
  Stream.value(body),
  status,
  contentLength: body.length,
  headers: {'content-type': type, ...extra},
);

void main() {
  test('isPublicWebUrl blocks private and local hosts', () {
    for (final u in [
      'http://localhost/a.png',
      'http://127.0.0.1/a.png',
      'http://10.1.2.3/a.png',
      'http://172.20.0.1/a.png',
      'http://192.168.1.5/a.png',
      'http://169.254.169.254/latest',
      'http://[::1]/a.png',
      'http://[fd00::1]/a.png',
      'http://[::ffff:127.0.0.1]/a.png',
      'http://printer.local/a.png',
      'http://intranet/a.png',
      'ftp://example.com/a.png',
      'file:///etc/passwd',
    ]) {
      expect(isPublicWebUrl(Uri.parse(u)), isFalse, reason: u);
    }
    for (final u in ['https://example.com/a.png', 'http://8.8.8.8/a.png']) {
      expect(isPublicWebUrl(Uri.parse(u)), isTrue, reason: u);
    }
  });

  test('downloads good pictures and skips every kind of bad one', () async {
    final seen = <String>[];
    final client = MockClient.streaming((req, _) async {
      seen.add(req.url.toString());
      switch (req.url.path) {
        case '/ok.png':
          return image(pngOf(3000));
        case '/big.png':
          return image(pngOf(4 * 1024 * 1024));
        case '/tiny.png':
          return image(pngOf(100));
        case '/page.png':
          return image(pngOf(3000), type: 'text/html');
        case '/lie.png':
          return image(Uint8List(3000)); // says image, is not one
        case '/missing.png':
          return image(pngOf(3000), status: 404);
        case '/boom.png':
          throw const SocketException('offline');
        case '/hop.png':
          return image(
            Uint8List(0),
            status: 302,
            extra: {'location': '/ok2.png'},
          );
        case '/ok2.png':
          return image(pngOf(2000), type: 'image/jpeg');
        case '/evil.png':
          return image(
            Uint8List(0),
            status: 302,
            extra: {'location': 'http://127.0.0.1/secret.png'},
          );
      }
      return image(Uint8List(0), status: 500);
    });
    final got = await downloadArticleImages([
      'https://img.example.com/ok.png',
      'https://img.example.com/big.png',
      'https://img.example.com/tiny.png',
      'https://img.example.com/page.png',
      'https://img.example.com/lie.png',
      'https://img.example.com/missing.png',
      'https://img.example.com/boom.png',
      'https://img.example.com/hop.png',
      'https://img.example.com/evil.png',
      'http://localhost/inside.png',
      'https://img.example.com/ok.png', // duplicate
    ], client);
    expect(got.keys, [
      'https://img.example.com/ok.png',
      'https://img.example.com/hop.png',
    ]);
    expect(got['https://img.example.com/ok.png']!.extension, '.png');
    expect(seen, isNot(contains('http://localhost/inside.png')));
    expect(seen, isNot(contains('http://127.0.0.1/secret.png')));
  });

  test('stops at the count and total size limits', () async {
    final client = MockClient.streaming((req, _) async => image(pngOf(3000)));
    final urls = [for (var i = 0; i < 10; i++) 'https://x.example.com/$i.png'];
    final few = await downloadArticleImages(
      urls,
      client,
      limits: const ImageLimits(maxImages: 3),
    );
    expect(few.length, 3);
    final small = await downloadArticleImages(
      urls,
      client,
      limits: const ImageLimits(maxTotalBytes: 7000),
    );
    expect(small.length, 2);
  });

  test('a slow server is given up on', () async {
    final client = MockClient.streaming((req, _) async {
      await Future<void>.delayed(const Duration(milliseconds: 300));
      return image(pngOf(3000));
    });
    final got = await downloadArticleImages(
      ['https://slow.example.com/a.png'],
      client,
      limits: const ImageLimits(timeout: Duration(milliseconds: 50)),
    );
    expect(got, isEmpty);
  });

  test('too many redirects gives up', () async {
    final client = MockClient.streaming(
      (req, _) async =>
          image(Uint8List(0), status: 302, extra: {'location': '/again'}),
    );
    expect(
      await downloadArticleImages(['https://x.example.com/a.png'], client),
      isEmpty,
    );
  });
}
