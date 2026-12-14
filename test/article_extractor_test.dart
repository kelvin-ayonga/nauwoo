import 'package:flutter_test/flutter_test.dart';
import 'package:nauwoo/domain/article.dart';
import 'package:nauwoo/services/article_extractor.dart';

final page = Uri.parse('https://news.example.com/2026/tides/story.html');

const longText =
    'Salt marshes slow the incoming water and let sediment settle out of it. '
    'Their roots bind the soil, which protects the coast in storms and '
    'gives young fish somewhere to hide while they grow up.';

String wrap(String body, {String head = ''}) =>
    '<html><head><title>Tides | Example News</title>$head</head>'
    '<body>$body</body></html>';

void main() {
  group('extractArticle', () {
    test('keeps the article and drops navigation, ads, comments, scripts', () {
      final a = extractArticle(
        wrap('''
        <nav><a href="/">Home</a><a href="/world">World</a></nav>
        <div class="cookie-banner">We use cookies. Accept all the things please.</div>
        <article>
          <h1>Why marshes matter</h1>
          <p>$longText</p>
          <div class="ad-slot"><p>Buy a boat today from our sponsor, it is wonderful.</p></div>
          <script>alert('x')</script>
          <p>Second paragraph with <strong>bold</strong>, <em>italic</em> and <code>code()</code>.</p>
          <aside>Related stories you might like</aside>
          <div id="comments"><p>First! Great article, thanks so much for sharing it.</p></div>
        </article>
        <footer>Copyright</footer>
        '''),
        page,
      );
      final text = a.plainText;
      expect(text, contains('Salt marshes slow'));
      expect(text, contains('Second paragraph'));
      expect(text, isNot(contains('Home')));
      expect(text, isNot(contains('cookies')));
      expect(text, isNot(contains('sponsor')));
      expect(text, isNot(contains('alert')));
      expect(text, isNot(contains('Related stories')));
      expect(text, isNot(contains('First!')));
      expect(text, isNot(contains('Copyright')));
      // The h1 equal to the title is shown by the reader, not repeated.
      expect(a.blocks.first.type, BlockType.paragraph);
      expect(a.title, 'Why marshes matter');
    });

    test('keeps inline styles, links, lists, quotes, code and tables', () {
      final a = extractArticle(
        wrap('''
        <article>
          <h2>Heading two</h2>
          <p>$longText Read <a href="/more">the <b>full</b> report</a> and <a href="https://other.org/x#top">this</a>.</p>
          <ul><li>one</li><li>two<ul><li>nested</li></ul></li></ul>
          <ol><li>first</li><li>second</li></ol>
          <blockquote><p>To be, or not to be.</p><p>That is the question.</p></blockquote>
          <pre><code>int x = 1;
int y = 2;</code></pre>
          <table><tr><th>Name</th><th>Depth</th></tr><tr><td>Bay</td><td>3 m</td></tr></table>
          <hr>
        </article>
        '''),
        page,
      );
      final types = a.blocks.map((b) => b.type).toList();
      expect(types, [
        BlockType.heading,
        BlockType.paragraph,
        BlockType.bulletList,
        BlockType.numberedList,
        BlockType.quote,
        BlockType.code,
        BlockType.table,
        BlockType.rule,
      ]);
      final para = a.blocks[1];
      final links = para.spans.where((s) => s.href != null).toList();
      expect(links.first.href, 'https://news.example.com/more');
      expect(links.first.text, 'the ');
      expect(links[1].bold, isTrue);
      expect(links.last.href, 'https://other.org/x');
      expect(a.blocks[2].items.map(spansText), ['one', 'two', 'nested']);
      expect(
        a.blocks[4].plainText,
        'To be, or not to be.\n\nThat is the question.',
      );
      expect(a.blocks[5].text, 'int x = 1;\nint y = 2;');
      expect(a.blocks[6].header, isTrue);
      expect(spansText(a.blocks[6].rows[1][1]), '3 m');
    });

    test(
      'resolves relative, srcset, lazy and picture images against <base>',
      () {
        final a = extractArticle(
          wrap('''
        <article>
          <p>$longText</p>
          <figure>
            <img src="data:image/gif;base64,R0lGOD" data-src="/img/lazy.jpg" alt="Lazy one">
            <figcaption>A <i>lazy</i> caption</figcaption>
          </figure>
          <img src="small.jpg" srcset="small.jpg 480w, big.jpg 1200w, mid.jpg 800w" alt="Sets">
          <picture><source srcset="wide.webp 2x, wide1.webp 1x"><img src="fallback.jpg"></picture>
          <img src="https://cdn.example.org/pixel.gif" width="1" height="1">
          <img src="/tracking/beacon.png">
          <img src="logo.svg">
          <img src="javascript:alert(1)">
          <p>Another paragraph that is long enough to count as text, truly.</p>
        </article>
        ''', head: '<base href="https://static.example.com/assets/">'),
          page,
        );
        final imgs = a.blocks.where((b) => b.type == BlockType.image).toList();
        expect(imgs.map((i) => i.src), [
          'https://static.example.com/img/lazy.jpg',
          'https://static.example.com/assets/big.jpg',
          'https://static.example.com/assets/wide.webp',
        ]);
        expect(imgs.first.alt, 'Lazy one');
        expect(spansText(imgs.first.caption), 'A lazy caption');
        expect(imgs.first.caption.any((s) => s.italic), isTrue);
      },
    );

    test('uses og:image as the lead picture when the body has none', () {
      final a = extractArticle(
        wrap(
          '<article><p>$longText</p></article>',
          head:
              '<meta property="og:image" content="/cover.jpg">'
              '<meta property="og:site_name" content="Example News">'
              '<meta name="author" content="Ada Lovelace">'
              '<meta property="article:published_time" content="2026-03-04T10:00:00Z">',
        ),
        page,
      );
      expect(a.blocks.first.type, BlockType.image);
      expect(a.blocks.first.src, 'https://news.example.com/cover.jpg');
      expect(a.siteName, 'Example News');
      expect(a.byline, 'Ada Lovelace');
      expect(a.published, '2026-03-04T10:00:00Z');
    });

    test('never keeps scripts, handlers or non-http links', () {
      final a = extractArticle(
        wrap('''
        <article>
          <p onclick="steal()">$longText
            <a href="javascript:alert(1)">click me</a>
            <a href="data:text/html,<script>x</script>">data link</a>
            <a href="mailto:a@b.c">mail</a>
            <a href="ftp://x.org/f">ftp</a>
            <a href="http://ok.org/p">fine</a></p>
          <p><img src="x.jpg" onerror="steal()"></p>
          <iframe src="https://evil.example/frame"></iframe>
          <style>body{display:none}</style>
          <p>Text after the junk, long enough to survive the cut for sure.</p>
        </article>
        '''),
        page,
      );
      final hrefs = [
        for (final b in a.blocks)
          for (final s in b.spans) ?s.href,
      ];
      expect(hrefs, ['http://ok.org/p']);
      final dump = a.blocks.map((b) => b.toJson().toString()).join();
      expect(dump, isNot(contains('onclick')));
      expect(dump, isNot(contains('steal')));
      expect(dump, isNot(contains('<script')));
      expect(a.plainText, contains('click me'));
      expect(a.plainText, isNot(contains('display:none')));
    });

    test('without <article>, picks the paragraph-heavy container', () {
      final a = extractArticle(
        wrap('''
        <div class="menu"><a href="/a">A link</a><a href="/b">B link</a></div>
        <div class="content">
          <p>$longText</p><p>$longText More and more words follow here.</p>
          <p>$longText Even more words so that it is the biggest block.</p>
        </div>
        <div class="foot"><p>Short.</p></div>
        '''),
        page,
      );
      expect(a.plainText, contains('Even more words'));
      expect(a.plainText, isNot(contains('A link')));
    });

    test('a wrapper named like boilerplate does not delete the article', () {
      final a = extractArticle(
        wrap(
          '<main><div class="has-sidebar"><p>$longText</p><p>$longText</p></div></main>',
        ),
        page,
      );
      expect(a.plainText, contains('Salt marshes'));
    });

    test('drops menu-like lists of short links but keeps real lists', () {
      final langs = [
        for (var i = 0; i < 20; i++) '<li><a href="/l$i">Lang$i</a></li>',
      ].join();
      final a = extractArticle(
        wrap('''
        <main><div><ul>$langs</ul></div>
        <p>$longText</p><p>$longText</p>
        <ul><li>A plain item that is more than a link.</li><li>Another item.</li></ul>
        </main>'''),
        page,
      );
      expect(a.plainText, isNot(contains('Lang3')));
      expect(a.plainText, contains('A plain item'));
    });

    test('round-trips through json', () {
      final a = extractArticle(
        wrap(
          '<article><h2>H</h2><p>$longText <a href="/x">l</a></p><img src="/i.jpg" alt="a"></article>',
        ),
        page,
      );
      final b = Article.fromJson(a.toJson())!;
      expect(b.toJson(), a.toJson());
      expect(b.url, page.toString());
    });
  });
}
