import 'dart:convert';
import 'dart:io';

import 'package:html/dom.dart' as dom;
import 'package:html/parser.dart' as html;
import 'package:http/http.dart' as http;
import 'package:syncfusion_flutter_pdf/pdf.dart';
import 'package:youtube_explode_dart/youtube_explode_dart.dart';

import '../domain/article.dart';
import 'article_extractor.dart';
import 'article_images.dart';

/// Something went wrong getting text out of a source; [message] is safe to
/// show the person as it is.
class SourceException implements Exception {
  SourceException(this.message);
  final String message;
  @override
  String toString() => message;
}

/// Text taken from a source, ready to be reviewed and turned into a deck.
class ExtractedSource {
  const ExtractedSource({
    required this.title,
    required this.text,
    this.article,
  });
  final String title;
  final String text;

  /// For a web page: the formatted copy with its pictures, kept with the deck
  /// so it can be read offline. [text] is its plain-text form.
  final ArticleCapture? article;
}

/// Gets text out of the sources that need no AI: PDFs, web pages and YouTube
/// captions. Audio and images go through the AI service instead.
abstract class SourceReader {
  Future<ExtractedSource> pdf(String path);
  Future<ExtractedSource> webArticle(String url);
  Future<ExtractedSource> youtube(String url);
}

/// Adds https:// when a pasted address has no scheme.
Uri? parseWebAddress(String raw) {
  var t = raw.trim();
  if (t.isEmpty || t.contains(' ')) return null;
  if (!t.contains('://')) t = 'https://$t';
  final u = Uri.tryParse(t);
  if (u == null || !(u.scheme == 'http' || u.scheme == 'https')) return null;
  if (!u.host.contains('.')) return null;
  return u;
}

/// The video id in a youtube.com / youtu.be link, or null.
String? youtubeVideoId(String raw) {
  final u = parseWebAddress(raw);
  if (u == null) return null;
  final host = u.host.replaceFirst('www.', '').replaceFirst('m.', '');
  String? id;
  if (host == 'youtu.be') {
    id = u.pathSegments.firstOrNull;
  } else if (host == 'youtube.com' || host == 'music.youtube.com') {
    if (u.path == '/watch') {
      id = u.queryParameters['v'];
    } else if (u.pathSegments.length >= 2 &&
        const {'embed', 'shorts', 'live', 'v'}.contains(u.pathSegments[0])) {
      id = u.pathSegments[1];
    }
  }
  return id != null && RegExp(r'^[\w-]{11}$').hasMatch(id) ? id : null;
}

/// The readable part of a web page: its title and the text of the main
/// article (or the whole body when the page has no article tag).
ExtractedSource htmlToArticle(String source, {String fallbackTitle = ''}) {
  final doc = html.parse(source);
  for (final tag in const [
    'script',
    'style',
    'noscript',
    'nav',
    'header',
    'footer',
    'aside',
    'form',
    'iframe',
    'svg',
    'button',
  ]) {
    for (final e in doc.querySelectorAll(tag)) {
      e.remove();
    }
  }
  String? meta(String property) => doc
      .querySelector('meta[property="$property"]')
      ?.attributes['content']
      ?.trim();
  final title =
      (meta('og:title') ??
              doc.querySelector('title')?.text.trim() ??
              doc.querySelector('h1')?.text.trim() ??
              fallbackTitle)
          .replaceAll(RegExp(r'\s+'), ' ');
  final root =
      doc.querySelector('article') ??
      doc.querySelector('main') ??
      doc.body ??
      doc.documentElement!;
  final lines = <String>[];
  void walk(dom.Element e) {
    final tag = e.localName;
    if (const {'p', 'h1', 'h2', 'h3', 'h4', 'li', 'blockquote'}.contains(tag)) {
      final t = e.text.replaceAll(RegExp(r'\s+'), ' ').trim();
      if (t.isEmpty) return;
      if (tag == 'h1' || tag == 'h2' || tag == 'h3' || tag == 'h4') {
        lines.add('');
        lines.add(t);
      } else if (tag == 'li') {
        // Short list items are navigation, not content.
        if (t.split(' ').length >= 4) lines.add('- $t');
      } else if (t.split(' ').length >= 5) {
        lines.add(t);
      }
      return;
    }
    for (final c in e.children) {
      walk(c);
    }
  }

  walk(root);
  final text = lines.join('\n').replaceAll(RegExp(r'\n{3,}'), '\n\n').trim();
  return ExtractedSource(title: title, text: text);
}

/// Tidies text pulled out of a PDF: joins lines broken mid-sentence, drops
/// page-number-only lines and repeated blank lines.
String cleanPdfText(String raw) {
  final lines = raw.replaceAll('\r', '').split('\n');
  final out = StringBuffer();
  for (final l in lines) {
    final t = l.trim();
    if (t.isEmpty) {
      out.write('\n\n');
    } else if (RegExp(r'^\d{1,4}$').hasMatch(t)) {
      continue;
    } else {
      final prev = out.toString();
      final endsSentence = RegExp(r'[.!?:]$').hasMatch(prev.trimRight());
      final newPara = prev.isEmpty || prev.endsWith('\n');
      out.write(newPara ? t : (endsSentence ? '\n$t' : ' $t'));
    }
  }
  return out.toString().replaceAll(RegExp(r'\n{3,}'), '\n\n').trim();
}

const _userAgent = 'Mozilla/5.0 Nauwoo';

/// The page text, decoded as UTF-8 unless the server names another charset.
String _decodeBody(http.Response res) {
  final type = res.headers['content-type'] ?? '';
  if (type.toLowerCase().contains('charset=')) return res.body;
  return utf8.decode(res.bodyBytes, allowMalformed: true);
}

/// The real thing: reads files and the network.
class DeviceSourceReader implements SourceReader {
  DeviceSourceReader({this.client});
  final http.Client? client;

  @override
  Future<ExtractedSource> pdf(String path) async {
    final PdfDocument doc;
    try {
      doc = PdfDocument(inputBytes: await File(path).readAsBytes());
    } catch (_) {
      throw SourceException(
        'That PDF could not be opened. It may be damaged or password protected.',
      );
    }
    try {
      final text = cleanPdfText(PdfTextExtractor(doc).extractText());
      if (text.length < 40) {
        throw SourceException(
          'This PDF has no text Nauwoo can read. Scanned pages are pictures, '
          'which need the AI service to read.',
        );
      }
      final name = path.split(Platform.pathSeparator).last;
      return ExtractedSource(
        title: name.replaceFirst(RegExp(r'\.pdf$', caseSensitive: false), ''),
        text: text,
      );
    } finally {
      doc.dispose();
    }
  }

  @override
  Future<ExtractedSource> webArticle(String url) async {
    final uri = parseWebAddress(url);
    if (uri == null) {
      throw SourceException('That does not look like a web address.');
    }
    final c = client ?? http.Client();
    try {
      final res = await c
          .get(uri, headers: const {'User-Agent': _userAgent})
          .timeout(const Duration(seconds: 20));
      if (res.statusCode != 200) {
        throw SourceException(
          'The page answered with error ${res.statusCode}. Check the address and try again.',
        );
      }
      final pageUrl = res.request?.url ?? uri;
      final body = _decodeBody(res);
      final article = extractArticle(body, pageUrl);
      final text = article.plainText;
      if (text.split(RegExp(r'\s+')).length < 40) {
        throw SourceException(
          'Not enough readable text on that page. It may need you to sign in, '
          'or build itself in the browser.',
        );
      }
      // Pictures are a bonus: failures leave the article without them.
      var images = <String, CapturedImage>{};
      try {
        images = await downloadArticleImages(
          [
            for (final b in article.blocks)
              if (b.type == BlockType.image) b.src,
          ],
          c,
          headers: {'Referer': pageUrl.toString(), 'User-Agent': _userAgent},
        );
      } catch (_) {}
      return ExtractedSource(
        title: article.title,
        text: text,
        article: ArticleCapture(article, images),
      );
    } on SourceException {
      rethrow;
    } catch (_) {
      throw SourceException(
        'Could not reach that page. Check your connection and the address.',
      );
    } finally {
      if (client == null) c.close();
    }
  }

  @override
  Future<ExtractedSource> youtube(String url) async {
    final id = youtubeVideoId(url);
    if (id == null) {
      throw SourceException('That does not look like a YouTube link.');
    }
    final yt = YoutubeExplode();
    try {
      final video = await yt.videos.get(id);
      final manifest = await yt.videos.closedCaptions.getManifest(id);
      if (manifest.tracks.isEmpty) {
        throw SourceException(
          'This video has no captions to read. Try another video, or paste '
          'its transcript as a text note.',
        );
      }
      final track = manifest.tracks.firstWhere(
        (t) => t.language.code.startsWith('en'),
        orElse: () => manifest.tracks.first,
      );
      final captions = await yt.videos.closedCaptions.get(track);
      final text = captions.captions
          .map((c) => c.text.replaceAll('\n', ' ').trim())
          .where((t) => t.isNotEmpty)
          .join(' ');
      return ExtractedSource(title: video.title, text: text);
    } on SourceException {
      rethrow;
    } catch (_) {
      throw SourceException(
        'Could not get that video. Check the link and your connection.',
      );
    } finally {
      yt.close();
    }
  }
}
