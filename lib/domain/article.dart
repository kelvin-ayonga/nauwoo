/// A web article captured as a small structured document the app owns.
///
/// The body is a list of [ArticleBlock]s made of plain text and a handful of
/// inline styles. Nothing here is HTML, so nothing from the page can run or be
/// rendered as markup. Pictures are referenced by their local file name once
/// they have been downloaded.
library;

import 'dart:typed_data';

/// A run of text with the styles it carries.
class Span {
  const Span(
    this.text, {
    this.bold = false,
    this.italic = false,
    this.code = false,
    this.href,
  });

  final String text;
  final bool bold, italic, code;

  /// An http(s) address this text links to.
  final String? href;

  bool sameStyle(Span o) =>
      bold == o.bold && italic == o.italic && code == o.code && href == o.href;

  Map<String, dynamic> toJson() => {
    't': text,
    if (bold) 'b': true,
    if (italic) 'i': true,
    if (code) 'c': true,
    if (href != null) 'h': href,
  };

  static Span? fromJson(Object? j) {
    if (j is! Map) return null;
    final t = j['t'];
    if (t is! String || t.isEmpty) return null;
    final h = j['h'];
    return Span(
      t,
      bold: j['b'] == true,
      italic: j['i'] == true,
      code: j['c'] == true,
      href: h is String && isWebUrl(h) ? h : null,
    );
  }
}

/// True for an absolute http or https address.
bool isWebUrl(String s) {
  final u = Uri.tryParse(s.trim());
  return u != null &&
      (u.scheme == 'http' || u.scheme == 'https') &&
      u.hasAuthority;
}

String spansText(List<Span> spans) => spans.map((s) => s.text).join();

List<Span> _spansFrom(Object? j) => [
  for (final s in (j is List ? j : const [])) ?Span.fromJson(s),
];

enum BlockType {
  heading,
  paragraph,
  bulletList,
  numberedList,
  quote,
  code,
  image,
  table,
  rule,
}

/// One piece of the article body. Which fields matter depends on [type].
class ArticleBlock {
  const ArticleBlock._(
    this.type, {
    this.level = 2,
    this.spans = const [],
    this.items = const [],
    this.text = '',
    this.src = '',
    this.name,
    this.alt = '',
    this.caption = const [],
    this.rows = const [],
    this.header = false,
  });

  const ArticleBlock.heading(int level, List<Span> spans)
    : this._(BlockType.heading, level: level, spans: spans);
  const ArticleBlock.paragraph(List<Span> spans)
    : this._(BlockType.paragraph, spans: spans);
  const ArticleBlock.list(List<List<Span>> items, {bool numbered = false})
    : this._(
        numbered ? BlockType.numberedList : BlockType.bulletList,
        items: items,
      );
  const ArticleBlock.quote(List<Span> spans)
    : this._(BlockType.quote, spans: spans);
  const ArticleBlock.code(String text) : this._(BlockType.code, text: text);
  const ArticleBlock.image({
    required String src,
    String? name,
    String alt = '',
    List<Span> caption = const [],
  }) : this._(
         BlockType.image,
         src: src,
         name: name,
         alt: alt,
         caption: caption,
       );
  const ArticleBlock.table(List<List<List<Span>>> rows, {bool header = false})
    : this._(BlockType.table, rows: rows, header: header);
  const ArticleBlock.rule() : this._(BlockType.rule);

  final BlockType type;

  /// Heading level 1-4.
  final int level;
  final List<Span> spans;

  /// List items.
  final List<List<Span>> items;

  /// Code block text.
  final String text;

  /// Image: the address it came from, the local file once saved, its
  /// description and caption.
  final String src;
  final String? name;
  final String alt;
  final List<Span> caption;

  /// Table cells: rows of cells of spans; [header] when the first row is one.
  final List<List<List<Span>>> rows;
  final bool header;

  ArticleBlock withImageName(String? name) =>
      ArticleBlock.image(src: src, name: name, alt: alt, caption: caption);

  /// The words of this block with no markup, for search and AI prompts.
  String get plainText => switch (type) {
    BlockType.heading ||
    BlockType.paragraph ||
    BlockType.quote => spansText(spans),
    BlockType.bulletList ||
    BlockType.numberedList => items.map((i) => '- ${spansText(i)}').join('\n'),
    BlockType.code => text,
    // Captions describe a picture; they stay out of AI prompts.
    BlockType.image => '',
    BlockType.table => rows.map((r) => r.map(spansText).join(' | ')).join('\n'),
    BlockType.rule => '',
  };

  Map<String, dynamic> toJson() => switch (type) {
    BlockType.heading => {
      'type': 'h',
      'level': level,
      's': [for (final s in spans) s.toJson()],
    },
    BlockType.paragraph => {
      'type': 'p',
      's': [for (final s in spans) s.toJson()],
    },
    BlockType.quote => {
      'type': 'q',
      's': [for (final s in spans) s.toJson()],
    },
    BlockType.bulletList || BlockType.numberedList => {
      'type': type == BlockType.bulletList ? 'ul' : 'ol',
      'items': [
        for (final i in items) [for (final s in i) s.toJson()],
      ],
    },
    BlockType.code => {'type': 'code', 'text': text},
    BlockType.image => {
      'type': 'img',
      'src': src,
      if (name != null) 'name': name,
      if (alt.isNotEmpty) 'alt': alt,
      if (caption.isNotEmpty) 'cap': [for (final s in caption) s.toJson()],
    },
    BlockType.table => {
      'type': 'table',
      if (header) 'header': true,
      'rows': [
        for (final r in rows)
          [
            for (final c in r) [for (final s in c) s.toJson()],
          ],
      ],
    },
    BlockType.rule => {'type': 'hr'},
  };

  /// Reads a block, or null when it is not one this app understands.
  static ArticleBlock? fromJson(Object? j) {
    if (j is! Map) return null;
    switch (j['type']) {
      case 'h':
        final lv = j['level'];
        return ArticleBlock.heading(
          lv is int ? lv.clamp(1, 4) : 2,
          _spansFrom(j['s']),
        );
      case 'p':
        return ArticleBlock.paragraph(_spansFrom(j['s']));
      case 'q':
        return ArticleBlock.quote(_spansFrom(j['s']));
      case 'ul' || 'ol':
        final items = [
          for (final i in (j['items'] is List ? j['items'] as List : const []))
            _spansFrom(i),
        ].where((i) => i.isNotEmpty).toList();
        return ArticleBlock.list(items, numbered: j['type'] == 'ol');
      case 'code':
        final t = j['text'];
        return t is String ? ArticleBlock.code(t) : null;
      case 'img':
        final src = j['src'];
        if (src is! String) return null;
        final n = j['name'];
        final a = j['alt'];
        return ArticleBlock.image(
          src: src,
          name: n is String ? n : null,
          alt: a is String ? a : '',
          caption: _spansFrom(j['cap']),
        );
      case 'table':
        final rows = <List<List<Span>>>[];
        for (final r in (j['rows'] is List ? j['rows'] as List : const [])) {
          if (r is! List) continue;
          rows.add([for (final c in r) _spansFrom(c)]);
        }
        return ArticleBlock.table(rows, header: j['header'] == true);
      case 'hr':
        return const ArticleBlock.rule();
    }
    return null;
  }
}

/// A captured article, as kept with a deck.
class Article {
  Article({
    required this.url,
    required this.fetchedAt,
    required this.title,
    this.byline = '',
    this.siteName = '',
    this.published = '',
    required this.blocks,
  });

  /// The live page, opened by "Open original".
  final String url;
  final DateTime fetchedAt;
  final String title;
  final String byline;
  final String siteName;

  /// The publication date as the page gave it (shown as is when it is not
  /// a date we can parse).
  final String published;

  final List<ArticleBlock> blocks;

  /// Local file names of every picture this article uses.
  Set<String> get imageNames => {
    for (final b in blocks)
      if (b.type == BlockType.image) ?b.name,
  };

  /// The article as plain paragraphs: what AI prompts and search read.
  String get plainText => blocks
      .map((b) => b.plainText)
      .where((t) => t.trim().isNotEmpty)
      .join('\n\n');

  Map<String, dynamic> toJson() => {
    'url': url,
    'fetchedAt': fetchedAt.millisecondsSinceEpoch,
    'title': title,
    if (byline.isNotEmpty) 'byline': byline,
    if (siteName.isNotEmpty) 'site': siteName,
    if (published.isNotEmpty) 'published': published,
    'blocks': [for (final b in blocks) b.toJson()],
  };

  static Article? fromJson(Object? j) {
    if (j is! Map) return null;
    final url = j['url'];
    final title = j['title'];
    if (url is! String || title is! String) return null;
    String s(String k) => j[k] is String ? j[k] as String : '';
    final at = j['fetchedAt'];
    return Article(
      url: url,
      fetchedAt: DateTime.fromMillisecondsSinceEpoch(at is int ? at : 0),
      title: title,
      byline: s('byline'),
      siteName: s('site'),
      published: s('published'),
      blocks: [
        for (final b in (j['blocks'] is List ? j['blocks'] as List : const []))
          ?ArticleBlock.fromJson(b),
      ],
    );
  }

  Article copyWith({List<ArticleBlock>? blocks, DateTime? fetchedAt}) =>
      Article(
        url: url,
        fetchedAt: fetchedAt ?? this.fetchedAt,
        title: title,
        byline: byline,
        siteName: siteName,
        published: published,
        blocks: blocks ?? this.blocks,
      );
}

/// A picture downloaded for an article, held in memory until the deck that
/// owns it is created.
class CapturedImage {
  const CapturedImage(this.bytes, this.extension);
  final Uint8List bytes;

  /// File extension with its dot, such as `.jpg`.
  final String extension;
}

/// A freshly fetched article together with its downloaded pictures, keyed by
/// the address in each image block's `src`.
class ArticleCapture {
  const ArticleCapture(this.article, this.images);
  final Article article;
  final Map<String, CapturedImage> images;
}
