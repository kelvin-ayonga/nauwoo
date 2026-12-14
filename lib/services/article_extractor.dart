import 'package:html/dom.dart' as dom;
import 'package:html/parser.dart' as html;

import '../domain/article.dart';

/// Turns the HTML of a web page into an [Article]: the main text and pictures
/// as structured blocks, with navigation, ads, scripts and comments dropped.
///
/// A conservative readability pass: it trusts `<article>` / `<main>` when they
/// hold enough text and otherwise picks the block with the most paragraph text.
/// Only a fixed set of tags is ever turned into blocks, links are kept only
/// when they are http(s), and no attribute other than `href`, `src`, `alt` and
/// size hints is read.
Article extractArticle(
  String source,
  Uri pageUrl, {
  DateTime? fetchedAt,
  int maxBlocks = 1500,
}) {
  final doc = html.parse(source);
  final base = _baseOf(doc, pageUrl);

  String? meta(String key) {
    for (final m in doc.querySelectorAll('meta')) {
      final k = m.attributes['property'] ?? m.attributes['name'];
      if (k?.toLowerCase() == key) {
        final c = m.attributes['content']?.trim();
        if (c != null && c.isNotEmpty) return c;
      }
    }
    return null;
  }

  final site = meta('og:site_name') ?? '';
  var pageTitle =
      meta('og:title') ??
      meta('twitter:title') ??
      doc.querySelector('title')?.text.trim() ??
      '';
  final byline = _byline(doc, meta);
  final published =
      meta('article:published_time') ??
      meta('og:article:published_time') ??
      meta('date') ??
      meta('datepublished') ??
      doc.querySelector('time[datetime]')?.attributes['datetime']?.trim() ??
      '';
  final ogImage = meta('og:image') ?? meta('twitter:image');

  for (final tag in _junkTags) {
    for (final e in doc.querySelectorAll(tag)) {
      e.remove();
    }
  }
  for (final e in doc.querySelectorAll('[hidden], [aria-hidden="true"]')) {
    // aria-hidden is also used on decorative icons inside content, which have
    // no text anyway; hidden containers are dropped whole.
    if (e.attributes.containsKey('hidden') || _textLen(e) < 40) e.remove();
  }

  final root = _pickRoot(doc);
  _stripBoilerplate(root);

  // The article's own headline beats the page title, which usually ends in
  // "| Site name".
  var title = _clean(pageTitle);
  final h1 = root.querySelector('h1');
  final h1Text = _clean(h1?.text ?? '');
  if (h1Text.length >= 3 && h1Text.length <= 200) title = h1Text;
  if (title.isEmpty) title = _clean(doc.querySelector('h1')?.text ?? '');
  if (title.isEmpty) title = pageUrl.host;

  final conv = _Converter(base, maxBlocks);
  conv.block(root);
  var blocks = conv.finish();

  // The headline is shown by the reader itself.
  if (blocks.isNotEmpty &&
      blocks.first.type == BlockType.heading &&
      blocks.first.level == 1 &&
      _norm(blocks.first.plainText) == _norm(title)) {
    blocks = blocks.sublist(1);
  }

  // No picture in the body: the page's lead picture stands in.
  if (!blocks.any((b) => b.type == BlockType.image) && ogImage != null) {
    final u = _resolve(base, ogImage);
    if (u != null) blocks = [ArticleBlock.image(src: u), ...blocks];
  }

  return Article(
    url: pageUrl.toString(),
    fetchedAt: fetchedAt ?? DateTime.now(),
    title: title,
    byline: byline,
    siteName: site,
    published: published,
    blocks: blocks,
  );
}

const _junkTags = [
  'script',
  'style',
  'noscript',
  'template',
  'iframe',
  'object',
  'embed',
  'form',
  'button',
  'input',
  'select',
  'textarea',
  'svg',
  'canvas',
  'nav',
  'aside',
  'footer',
  'dialog',
  'audio',
  'video',
  'link',
  'meta',
];

const _boilerWords = {
  'comment',
  'comments',
  'sidebar',
  'share',
  'sharing',
  'social',
  'related',
  'newsletter',
  'subscribe',
  'subscription',
  'promo',
  'advert',
  'advertisement',
  'ad',
  'ads',
  'adslot',
  'banner',
  'cookie',
  'cookies',
  'consent',
  'popup',
  'modal',
  'breadcrumb',
  'breadcrumbs',
  'toolbar',
  'recommended',
  'outbrain',
  'taboola',
  'paywall',
  'signup',
  'masthead',
  'skip',
  'menu',
  'dropdown',
  'navbox',
  'toc',
  'pagination',
  'pager',
  'metadata',
  'hatnote',
  'sitesub',
};

const _boilerRoles = {
  'complementary',
  'navigation',
  'banner',
  'dialog',
  'search',
};

Uri _baseOf(dom.Document doc, Uri page) {
  final href = doc.querySelector('base[href]')?.attributes['href']?.trim();
  if (href != null && href.isNotEmpty) {
    final b = Uri.tryParse(href);
    if (b != null) return page.resolveUri(b);
  }
  return page;
}

String _byline(dom.Document doc, String? Function(String) meta) {
  final fromMeta =
      meta('author') ?? meta('article:author') ?? meta('parsely-author');
  if (fromMeta != null && !isWebUrl(fromMeta)) return _clean(fromMeta);
  final el =
      doc.querySelector('[rel="author"]') ??
      doc.querySelector('[itemprop="author"]') ??
      doc.querySelector('.byline, .author, [class*="byline"]');
  final t = _clean(el?.text ?? '')
      .replaceFirst(RegExp(r'^by\s+', caseSensitive: false), '');
  return t.length <= 120 ? t : '';
}

String _clean(String s) => s.replaceAll(RegExp(r'\s+'), ' ').trim();
String _norm(String s) => _clean(s).toLowerCase();
int _textLen(dom.Element e) => _clean(e.text).length;

/// Resolves [raw] against [base]; null unless the result is http(s).
String? _resolve(Uri base, String raw) {
  final t = raw.trim();
  if (t.isEmpty || t.startsWith('data:') || t.startsWith('javascript:')) {
    return null;
  }
  final u = Uri.tryParse(t);
  if (u == null) return null;
  final r = base.resolveUri(u);
  if (!(r.scheme == 'http' || r.scheme == 'https') || r.host.isEmpty) {
    return null;
  }
  return r.removeFragment().toString();
}

dom.Element _pickRoot(dom.Document doc) {
  final body = doc.body ?? doc.documentElement!;
  final preferred = <dom.Element>[
    ...doc.querySelectorAll('[itemprop="articleBody"]'),
    ...doc.querySelectorAll('article'),
    ...doc.querySelectorAll('main, [role="main"]'),
  ];
  dom.Element? best;
  var bestLen = 0;
  for (final e in preferred) {
    final len = _textLen(e);
    if (len > bestLen) {
      best = e;
      bestLen = len;
    }
  }
  // A semantic container is trusted when it carries real text.
  if (best != null && bestLen >= 400) return best;

  // Otherwise score containers by the paragraph text they hold directly,
  // discounting link-heavy ones (menus, tag clouds).
  var top = best ?? body;
  var topScore = 0.0;
  for (final e in doc.querySelectorAll('div, section, td')) {
    var own = 0;
    var paragraphs = 0;
    for (final c in e.children) {
      if (c.localName == 'p') {
        final len = _textLen(c);
        if (len >= 40) {
          own += len;
          paragraphs++;
        }
      }
    }
    if (paragraphs < 2) continue;
    final total = _textLen(e);
    var links = 0;
    for (final a in e.querySelectorAll('a')) {
      links += _textLen(a);
    }
    final density = total == 0 ? 1.0 : links / total;
    final score = own * (1 - density);
    if (score > topScore) {
      top = e;
      topScore = score;
    }
  }
  return top;
}

bool _looksLikeBoilerplate(dom.Element e) {
  final role = e.attributes['role'];
  if (role != null && _boilerRoles.contains(role)) return true;
  final tokens = '${e.attributes['class'] ?? ''} ${e.id}'.toLowerCase().split(
    RegExp(r'\s+'),
  );
  for (final t in tokens) {
    if (t.isEmpty) continue;
    for (final part in t.split(RegExp(r'[-_:]'))) {
      if (_boilerWords.contains(part)) return true;
    }
  }
  return false;
}

void _stripBoilerplate(dom.Element root) {
  final total = _textLen(root);
  final doomed = <dom.Element>[];
  void visit(dom.Element e) {
    for (final c in e.children) {
      // A wrapper such as "has-sidebar" may hold the article itself; only
      // small pieces are dropped on the strength of their name.
      if (_looksLikeBoilerplate(c) && _textLen(c) < total * 0.5) {
        doomed.add(c);
      } else {
        visit(c);
      }
    }
  }

  visit(root);
  for (final e in doomed) {
    e.remove();
  }
  // Long lists made only of short links are menus (language pickers, tag
  // clouds, "more from this site"), not reading matter.
  for (final list in root.querySelectorAll('ul, ol').toList()) {
    final items = list.children.where((c) => c.localName == 'li').toList();
    if (items.length < 6) continue;
    var text = 0, links = 0;
    for (final li in items) {
      text += _textLen(li);
      for (final a in li.querySelectorAll('a')) {
        links += _textLen(a);
      }
    }
    if (text > 0 && links / text > 0.85 && text / items.length < 40) {
      list.remove();
    }
  }
}

const _skipImageHints = [
  'pixel',
  'beacon',
  'tracking',
  'tracker',
  'spacer',
  '1x1',
  'doubleclick',
  'analytics',
  'adserver',
  '/ads/',
  'sprite',
  'emoji',
  'avatar',
  'gravatar',
  'favicon',
];

/// The best address for [img], looking past lazy-loading placeholders.
String? _imageSource(dom.Element img, Uri base) {
  String? fromSrcset(String? set) {
    if (set == null || set.trim().isEmpty) return null;
    String? best;
    var bestW = -1.0;
    for (final part in set.split(',')) {
      final bits = part.trim().split(RegExp(r'\s+'));
      if (bits.isEmpty || bits.first.isEmpty) continue;
      var w = 1.0;
      if (bits.length > 1) {
        final d = bits[1];
        final n = double.tryParse(d.substring(0, d.length - 1));
        if (n != null) w = d.endsWith('x') ? n * 1000 : n;
      }
      if (w > bestW) {
        bestW = w;
        best = bits.first;
      }
    }
    return best;
  }

  final candidates = <String?>[];
  final parent = img.parent;
  if (parent?.localName == 'picture') {
    for (final s in parent!.children.where((c) => c.localName == 'source')) {
      candidates.add(
        fromSrcset(s.attributes['srcset'] ?? s.attributes['data-srcset']),
      );
    }
  }
  final a = img.attributes;
  candidates
    ..add(fromSrcset(a['srcset']))
    ..add(fromSrcset(a['data-srcset']))
    ..add(a['data-src'])
    ..add(a['data-lazy-src'])
    ..add(a['data-original'])
    ..add(a['src']);
  for (final c in candidates) {
    if (c == null) continue;
    final u = _resolve(base, c);
    if (u != null) return u;
  }
  return null;
}

bool _isContentImage(dom.Element img, String url) {
  int? dim(String k) =>
      int.tryParse((img.attributes[k] ?? '').replaceAll(RegExp(r'[^0-9]'), ''));
  final w = dim('width'), h = dim('height');
  if ((w != null && w < 64) || (h != null && h < 64)) return false;
  final lower = url.toLowerCase();
  final path = Uri.tryParse(lower)?.path ?? lower;
  if (path.endsWith('.svg') || path.endsWith('.ico')) return false;
  final cls = (img.attributes['class'] ?? '').toLowerCase();
  for (final hint in _skipImageHints) {
    if (lower.contains(hint) || cls.contains(hint)) return false;
  }
  return true;
}

class _Converter {
  _Converter(this.base, this.max);
  final Uri base;
  final int max;
  final blocks = <ArticleBlock>[];
  final _seenImages = <String>{};

  // The inline run being collected between block elements.
  var _run = <Span>[];

  List<ArticleBlock> finish() {
    _flush();
    // A paragraph that is only boilerplate such as "Advertisement" goes.
    return blocks.where((b) {
      if (b.type != BlockType.paragraph) return true;
      final t = _norm(b.plainText);
      return !const {
        'advertisement',
        'share',
        'read more',
        'sponsored',
        'subscribe',
        'related articles',
      }.contains(t);
    }).toList();
  }

  void _add(ArticleBlock b) {
    if (blocks.length < max) blocks.add(b);
  }

  void _flush() {
    final spans = _tidy(_run);
    _run = [];
    if (spans.isNotEmpty) _add(ArticleBlock.paragraph(spans));
  }

  void block(dom.Element e) {
    final tag = e.localName ?? '';
    switch (tag) {
      case 'h1' || 'h2' || 'h3' || 'h4' || 'h5' || 'h6':
        _flush();
        final spans = _tidy(_inline(e));
        if (spans.isNotEmpty) {
          _add(ArticleBlock.heading(int.parse(tag[1]).clamp(1, 4), spans));
        }
      case 'p':
        _flush();
        final spans = _tidy(_inline(e));
        if (spans.isNotEmpty) _add(ArticleBlock.paragraph(spans));
        for (final img in e.querySelectorAll('img')) {
          _image(img, null);
        }
      case 'ul' || 'ol':
        _flush();
        final items = <List<Span>>[];
        _listItems(e, items);
        if (items.isNotEmpty) {
          _add(ArticleBlock.list(items, numbered: tag == 'ol'));
        }
      case 'blockquote':
        _flush();
        final parts = <List<Span>>[];
        final inner = dom.Element.tag('div');
        for (final n in e.nodes) {
          inner.append(n.clone(true));
        }
        final sub = _Converter(base, max)..block(inner);
        for (final b in sub.finish()) {
          final t = b.plainText;
          if (t.trim().isNotEmpty && b.type != BlockType.image) {
            parts.add(b.spans.isNotEmpty ? b.spans : [Span(t)]);
          }
        }
        final joined = <Span>[];
        for (final p in parts) {
          if (joined.isNotEmpty) joined.add(const Span('\n\n'));
          joined.addAll(p);
        }
        if (joined.isNotEmpty) _add(ArticleBlock.quote(_tidy(joined)));
      case 'pre':
        _flush();
        final t = e.text
            .replaceAll('\r', '')
            .replaceAll(RegExp(r'^\n+|\s+$'), '');
        if (t.trim().isNotEmpty) _add(ArticleBlock.code(t));
      case 'figure':
        _flush();
        final img = e.querySelector('img');
        if (img != null) {
          _image(img, e.querySelector('figcaption'));
        } else {
          for (final c in e.children) {
            if (c.localName != 'figcaption') block(c);
          }
        }
      case 'img':
        _flush();
        _image(e, null);
      case 'picture':
        _flush();
        final img = e.querySelector('img');
        if (img != null) _image(img, null);
      case 'table':
        _flush();
        _table(e);
      case 'hr':
        _flush();
        _add(const ArticleBlock.rule());
      case 'br':
        _run.add(const Span('\n'));
      default:
        if (_isInline(tag)) {
          _run.addAll(_inline(e));
          return;
        }
        // A generic container: its text nodes and inline children form
        // paragraphs, its block children are handled one by one.
        for (final n in e.nodes) {
          if (n is dom.Text) {
            _run.add(Span(n.text));
          } else if (n is dom.Element) {
            block(n);
          }
        }
        _flush();
    }
  }

  void _listItems(dom.Element list, List<List<Span>> out) {
    for (final li in list.children.where((c) => c.localName == 'li')) {
      final own = <Span>[];
      final nested = <dom.Element>[];
      for (final n in li.nodes) {
        if (n is dom.Element && (n.localName == 'ul' || n.localName == 'ol')) {
          nested.add(n);
        } else {
          own.addAll(_inlineNode(n));
        }
      }
      final spans = _tidy(own);
      if (spans.isNotEmpty) out.add(spans);
      for (final n in nested) {
        _listItems(n, out);
      }
    }
  }

  void _table(dom.Element t) {
    final rows = <List<List<Span>>>[];
    var header = false;
    for (final tr in t.querySelectorAll('tr').take(40)) {
      final cells = [
        for (final c
            in tr.children
                .where((c) => c.localName == 'td' || c.localName == 'th')
                .take(12))
          _tidy(_inline(c)),
      ];
      if (cells.every((c) => c.isEmpty)) continue;
      if (rows.isEmpty && tr.children.any((c) => c.localName == 'th')) {
        header = true;
      }
      rows.add(cells);
    }
    if (rows.isNotEmpty) _add(ArticleBlock.table(rows, header: header));
  }

  void _image(dom.Element img, dom.Element? figcaption) {
    final url = _imageSource(img, base);
    if (url == null || !_isContentImage(img, url) || !_seenImages.add(url)) {
      return;
    }
    final cap = figcaption == null ? <Span>[] : _tidy(_inline(figcaption));
    _add(
      ArticleBlock.image(
        src: url,
        alt: _clean(img.attributes['alt'] ?? ''),
        caption: cap,
      ),
    );
  }

  static const _inlineTags = {
    'a',
    'span',
    'b',
    'strong',
    'i',
    'em',
    'u',
    's',
    'small',
    'mark',
    'code',
    'kbd',
    'samp',
    'tt',
    'sup',
    'sub',
    'abbr',
    'cite',
    'q',
    'time',
    'del',
    'ins',
    'font',
    'label',
    'var',
    'dfn',
    'wbr',
    'bdi',
    'bdo',
  };
  bool _isInline(String tag) => _inlineTags.contains(tag);

  List<Span> _inline(dom.Element e) => _inlineNode(e);

  List<Span> _inlineNode(
    dom.Node n, {
    bool bold = false,
    bool italic = false,
    bool code = false,
    String? href,
  }) {
    if (n is dom.Text) {
      final t = code ? n.text : n.text.replaceAll(RegExp(r'\s+'), ' ');
      return t.isEmpty
          ? const []
          : [Span(t, bold: bold, italic: italic, code: code, href: href)];
    }
    if (n is! dom.Element) return const [];
    final tag = n.localName ?? '';
    if (tag == 'br') return const [Span('\n')];
    if (tag == 'img' || tag == 'picture') return const [];
    var b = bold, i = italic, c = code;
    var h = href;
    switch (tag) {
      case 'b' || 'strong':
        b = true;
      case 'i' || 'em' || 'cite':
        i = true;
      case 'code' || 'kbd' || 'samp' || 'tt':
        c = true;
      case 'a':
        final raw = n.attributes['href'];
        h = raw == null ? href : _resolve(base, raw);
    }
    return [
      for (final child in n.nodes)
        ..._inlineNode(child, bold: b, italic: i, code: c, href: h),
    ];
  }
}

/// Merges neighbouring spans with the same style, collapses runs of
/// whitespace across span borders and trims the ends.
List<Span> _tidy(List<Span> spans) {
  final out = <Span>[];
  for (final s in spans) {
    if (s.text.isEmpty) continue;
    if (out.isNotEmpty && out.last.sameStyle(s)) {
      final l = out.removeLast();
      out.add(
        Span(
          l.text + s.text,
          bold: l.bold,
          italic: l.italic,
          code: l.code,
          href: l.href,
        ),
      );
    } else {
      out.add(s);
    }
  }
  // Collapse a space that follows a space or newline in the previous span.
  for (var i = 1; i < out.length; i++) {
    final prev = out[i - 1].text;
    final s = out[i];
    if (!s.code &&
        s.text.startsWith(' ') &&
        (prev.endsWith(' ') || prev.endsWith('\n'))) {
      out[i] = Span(
        s.text.substring(1),
        bold: s.bold,
        italic: s.italic,
        code: s.code,
        href: s.href,
      );
    }
  }
  while (out.isNotEmpty && out.first.text.trimLeft().isEmpty) {
    out.removeAt(0);
  }
  while (out.isNotEmpty && out.last.text.trimRight().isEmpty) {
    out.removeLast();
  }
  if (out.isNotEmpty) {
    final f = out.first;
    out[0] = Span(
      f.text.trimLeft(),
      bold: f.bold,
      italic: f.italic,
      code: f.code,
      href: f.href,
    );
    final l = out.last;
    out[out.length - 1] = Span(
      l.text.trimRight(),
      bold: l.bold,
      italic: l.italic,
      code: l.code,
      href: l.href,
    );
  }
  return out.where((s) => s.text.isNotEmpty).toList();
}
