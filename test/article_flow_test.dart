import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:nauwoo/ai/ai_service.dart';
import 'package:nauwoo/data/store.dart';
import 'package:nauwoo/data/woo.dart';
import 'package:nauwoo/domain/article.dart';
import 'package:nauwoo/domain/models.dart';
import 'package:nauwoo/services/sources.dart';
import 'package:nauwoo/state/app_state.dart';

const para =
    'Salt marshes slow the incoming water and let sediment settle out of it. '
    'Their roots bind the soil, which protects the coast in storms and '
    'gives young fish somewhere to hide while they grow up and then swim out.';

final pageHtml =
    '''
<html><head><title>Marshes | Example</title></head><body>
<article><h1>Marshes</h1><p>$para</p>
<figure><img src="/pic.png" alt="A marsh"><figcaption>Marsh at dawn</figcaption></figure>
<p>$para</p><p><img src="/gone.png"></p></article></body></html>''';

Uint8List png() =>
    Uint8List.fromList([0x89, 0x50, 0x4e, 0x47, ...List.filled(3000, 5)]);

MockClient fakeWeb() => MockClient.streaming((req, _) async {
  http.StreamedResponse ok(List<int> b, String type) => http.StreamedResponse(
    Stream.value(b),
    200,
    contentLength: b.length,
    headers: {'content-type': type},
    request: req,
  );
  if (req.url.path == '/pic.png') return ok(png(), 'image/png');
  if (req.url.path == '/story') {
    return ok(utf8.encode(pageHtml), 'text/html; charset=utf-8');
  }
  return http.StreamedResponse(const Stream.empty(), 404, request: req);
});

Future<AppState> newState(SourceReader sources) async {
  final s = AppState(
    store: MemoryStore(),
    ai: MockAiService(delay: Duration.zero),
    sources: sources,
  );
  await s.init();
  return s;
}

void main() {
  test(
    'webArticle returns a formatted article with its downloaded pictures',
    () async {
      final r = await DeviceSourceReader(client: fakeWeb())
          .webArticle('https://example.com/story');
      expect(r.title, 'Marshes');
      expect(r.text, contains('Salt marshes'));
      expect(r.text, isNot(contains('<')));
      final cap = r.article!;
      final imgs = cap.article.blocks.where((b) => b.type == BlockType.image);
      expect(imgs.length, 2);
      expect(cap.images.keys, [
        'https://example.com/pic.png',
      ]); // /gone.png 404s
    },
  );

  test('the deck keeps the article, its pictures and a placeholder for a failed one', () async {
    final s = await newState(DeviceSourceReader(client: fakeWeb()));
    final r = await s.sources.webArticle('https://example.com/story');
    final m = await s.addMaterial(
      MaterialKind.webArticle,
      r.title,
      r.text,
      sourceRef: 'https://example.com/story',
      article: r.article,
    );
    final a = m.article!;
    final imgs = a.blocks.where((b) => b.type == BlockType.image).toList();
    expect(imgs[0].name, isNotNull);
    expect(imgs[1].name, isNull);
    expect(await s.store.readMedia(imgs[0].name!), isNotNull);
    expect(m.sourceText, r.text);

    // Survives the JSON on disk; old decks have no article and still load.
    final back = StudyMaterial.fromJson(
      jsonDecode(jsonEncode(m.toJson())) as Map<String, dynamic>,
    );
    expect(back.article!.toJson(), a.toJson());
    final old = m.toJson()..remove('article');
    expect(StudyMaterial.fromJson(old).article, isNull);
  });

  test('.woo export and import carry the article and its pictures', () async {
    final s = await newState(DeviceSourceReader(client: fakeWeb()));
    final r = await s.sources.webArticle('https://example.com/story');
    final m = await s.addMaterial(
      MaterialKind.webArticle,
      r.title,
      r.text,
      sourceRef: 'https://example.com/story',
      article: r.article,
    );
    final bytes = await s.exportWoo(m.id);

    final d = decodeWoo(bytes);
    expect(d.article, isNotNull);
    expect(d.article!.url, 'https://example.com/story');
    expect(
      d.media.keys.any((k) => k.startsWith('assets/media/article_')),
      isTrue,
    );

    final t = await newState(DeviceSourceReader(client: fakeWeb()));
    final copy = await t.importWoo(d);
    final imgs = copy.article!.blocks
        .where((b) => b.type == BlockType.image)
        .toList();
    expect(imgs[0].name, isNotNull);
    expect(await t.store.readMedia(imgs[0].name!), png());
    expect(imgs[1].name, isNull);
    expect(copy.article!.plainText, m.article!.plainText);
  });

  test('a .woo file with a hostile article path or picture is tolerated', () {
    final bad = jsonEncode({
      'title': 'T',
      'notes': 'a b c d e f',
      'article': '../../etc/passwd',
    });
    // A bad path is simply ignored; the archive path check rejects real traversal.
    expect(decodeWoo(_zip({'deck.json': bad})).article, isNull);
  });

  test(
    'refresh replaces the article and removes pictures no longer used',
    () async {
      final s = await newState(DeviceSourceReader(client: fakeWeb()));
      final r = await s.sources.webArticle('https://example.com/story');
      final m = await s.addMaterial(
        MaterialKind.webArticle,
        r.title,
        r.text,
        sourceRef: 'https://example.com/story',
        article: r.article,
      );
      final first = m.article!.imageNames;
      expect(await s.refreshArticle(m.id), isNull);
      final second = m.article!.imageNames;
      expect(second, isNotEmpty);
      expect(second.intersection(first), isEmpty);
      expect(await s.store.readMedia(first.first), isNull);

      final offline = await newState(
        DeviceSourceReader(
          client: MockClient((_) async => throw Exception('offline')),
        ),
      );
      final deck = await offline.addMaterial(
        MaterialKind.webArticle,
        'x',
        'y',
        article: r.article,
      );
      expect(
        await offline.refreshArticle(deck.id),
        contains('Could not reach'),
      );
      expect(deck.article, isNotNull); // the saved copy stays
    },
  );

  test('deleting the deck removes its article pictures', () async {
    final s = await newState(DeviceSourceReader(client: fakeWeb()));
    final r = await s.sources.webArticle('https://example.com/story');
    final m = await s.addMaterial(
      MaterialKind.webArticle,
      r.title,
      r.text,
      article: r.article,
    );
    final name = m.article!.imageNames.first;
    await s.deleteMaterial(m.id);
    expect(await s.store.readMedia(name), isNull);
  });
}

Uint8List _zip(Map<String, String> files) {
  final a = Archive();
  files.forEach((n, c) {
    final b = utf8.encode(c);
    a.addFile(ArchiveFile(n, b.length, b));
  });
  return Uint8List.fromList(ZipEncoder().encode(a));
}
