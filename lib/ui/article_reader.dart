import 'dart:io';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/tokens.dart';
import '../domain/article.dart';
import '../services/url_opener.dart';
import '../state/app_state.dart';
import '../theme/app_color_scheme.dart';
import '../theme/app_tokens.dart';
import 'common.dart';

/// The widest a line of reading text gets.
const double kReadingWidth = 680;

/// Opens the saved copy of deck [materialId]'s web article.
Future<void> openArticleReader(BuildContext context, String materialId) =>
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => ArticleReaderScreen(materialId: materialId),
      ),
    );

/// Reads the article saved with a deck, fully offline: a title and byline,
/// then the body as headings, paragraphs, lists, quotes, code, tables and
/// pictures with captions. "Open original" goes to the live page.
class ArticleReaderScreen extends StatefulWidget {
  const ArticleReaderScreen({super.key, required this.materialId});
  final String materialId;

  @override
  State<ArticleReaderScreen> createState() => _ArticleReaderScreenState();
}

class _ArticleReaderScreenState extends State<ArticleReaderScreen> {
  bool _refreshing = false;

  Future<void> _openOriginal(String url) async {
    final ok = await UrlOpener.open(url);
    if (!ok && mounted) _say('Could not open the page in a browser.');
  }

  void _say(String m) => ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(m)));

  Future<void> _refresh() async {
    final app = context.read<AppState>();
    final sure = await confirmAction(
      context,
      title: 'Refresh from the web?',
      message:
          'The saved copy is replaced by the page as it is now. This needs '
          'a connection.',
      confirmLabel: 'Refresh',
    );
    if (!sure || !mounted) return;
    setState(() => _refreshing = true);
    final problem = await app.refreshArticle(widget.materialId);
    if (!mounted) return;
    setState(() => _refreshing = false);
    _say(problem ?? 'Saved copy updated.');
  }

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    final article = app.materialById(widget.materialId)?.article;
    final colors = context.colors;
    if (article == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Saved article')),
        body: Center(
          child: Text(
            'This deck has no saved article.',
            style: context.text.bodyLarge,
          ),
        ),
      );
    }
    final wide = MediaQuery.sizeOf(context).width >= 600;
    final margin = wide ? Space.lg : Space.md;
    return Scaffold(
      backgroundColor: colors.surface,
      appBar: AppBar(
        scrolledUnderElevation: AppElevation.level2,
        title: Text(
          article.siteName.isNotEmpty ? article.siteName : _host(article.url),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        actions: [
          IconButton(
            tooltip: 'Open original',
            icon: const Icon(Icons.open_in_new),
            onPressed: () => _openOriginal(article.url),
          ),
          IconButton(
            tooltip: 'Refresh from web',
            icon: const Icon(Icons.refresh),
            onPressed: _refreshing ? null : _refresh,
          ),
          const SizedBox(width: Space.xs),
        ],
        bottom: _refreshing
            ? const PreferredSize(
                preferredSize: Size.fromHeight(4),
                child: LinearProgressIndicator(),
              )
            : null,
      ),
      body: SelectionArea(
        child: CustomScrollView(
          slivers: [
            SliverToBoxAdapter(
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: kReadingWidth),
                  child: Padding(
                    padding: EdgeInsets.fromLTRB(
                      margin,
                      Space.md,
                      margin,
                      Space.xxl,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _Header(
                          article: article,
                          onOpen: () => _openOriginal(article.url),
                        ),
                        const SizedBox(height: Space.lg),
                        for (final b in article.blocks) _BlockView(block: b),
                        const SizedBox(height: Space.lg),
                        const Divider(),
                        const SizedBox(height: Space.sm),
                        Text(
                          'Saved on ${shortDate(article.fetchedAt, year: true)} '
                          'from ${_host(article.url)}. This copy is kept on '
                          'this device and reads without a connection.',
                          style: context.text.bodySmall!.copyWith(
                            color: colors.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

String _host(String url) =>
    (Uri.tryParse(url)?.host ?? url).replaceFirst(RegExp(r'^www\.'), '');

/// "Mar 3, 2026" when [raw] is a date, otherwise [raw] as the page wrote it.
String _prettyDate(String raw) {
  final d = DateTime.tryParse(raw);
  return d == null ? raw : shortDate(d.toLocal(), year: true);
}

class _Header extends StatelessWidget {
  const _Header({required this.article, required this.onOpen});
  final Article article;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final wide = MediaQuery.sizeOf(context).width >= 600;
    final meta = [
      if (article.byline.isNotEmpty) article.byline,
      if (article.published.isNotEmpty) _prettyDate(article.published),
    ].join(' · ');
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          article.title,
          style:
              (wide ? context.text.headlineLarge : context.text.headlineMedium)!
                  .copyWith(color: colors.onSurface),
        ),
        if (meta.isNotEmpty) ...[
          const SizedBox(height: Space.sm),
          Text(
            meta,
            style: context.text.bodyMedium!.copyWith(
              color: colors.onSurfaceVariant,
            ),
          ),
        ],
        const SizedBox(height: Space.md),
        FilledButton.tonalIcon(
          onPressed: onOpen,
          icon: const Icon(Icons.open_in_new, size: AppControl.buttonIconSize),
          label: const Text('Open original'),
        ),
      ],
    );
  }
}

class _BlockView extends StatelessWidget {
  const _BlockView({required this.block});
  final ArticleBlock block;

  @override
  Widget build(BuildContext context) {
    final t = context.text;
    final colors = context.colors;
    final body = t.bodyLarge!.copyWith(color: colors.onSurface, height: 1.6);
    Widget gap(Widget w, {double top = Space.md}) => Padding(
      padding: EdgeInsets.only(top: top),
      child: w,
    );

    switch (block.type) {
      case BlockType.heading:
        final style = switch (block.level) {
          1 => t.headlineSmall!,
          2 => t.titleLarge!,
          3 => t.titleMedium!,
          _ => t.titleSmall!,
        };
        return gap(
          Semantics(
            header: true,
            child: _Rich(
              spans: block.spans,
              style: style.copyWith(color: colors.onSurface),
            ),
          ),
          top: Space.lg,
        );
      case BlockType.paragraph:
        return gap(_Rich(spans: block.spans, style: body));
      case BlockType.quote:
        return gap(
          Container(
            padding: const EdgeInsets.only(left: Space.md),
            decoration: BoxDecoration(
              border: Border(
                left: BorderSide(color: colors.outlineVariant, width: 4),
              ),
            ),
            child: _Rich(
              spans: block.spans,
              style: body.copyWith(
                fontStyle: FontStyle.italic,
                color: colors.onSurfaceVariant,
              ),
            ),
          ),
        );
      case BlockType.bulletList || BlockType.numberedList:
        final numbered = block.type == BlockType.numberedList;
        return gap(
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (var i = 0; i < block.items.length; i++)
                Padding(
                  padding: const EdgeInsets.only(bottom: Space.sm),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      SizedBox(
                        width: Space.lg + Space.xs,
                        child: Text(
                          numbered ? '${i + 1}.' : '•',
                          style: body.copyWith(color: colors.onSurfaceVariant),
                        ),
                      ),
                      Expanded(
                        child: _Rich(spans: block.items[i], style: body),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        );
      case BlockType.code:
        return gap(
          Container(
            width: double.infinity,
            decoration: BoxDecoration(
              color: colors.surfaceContainerHighest,
              borderRadius: AppShape.mediumBorder,
            ),
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.all(Space.md),
              child: Text(
                block.text,
                style: t.bodyMedium!.copyWith(
                  fontFamily: 'Menlo',
                  fontFamilyFallback: const ['Roboto Mono', 'monospace'],
                  color: colors.onSurface,
                ),
              ),
            ),
          ),
        );
      case BlockType.image:
        return gap(_ArticleImage(block: block), top: Space.lg);
      case BlockType.table:
        return gap(_ArticleTable(block: block));
      case BlockType.rule:
        return gap(const Divider(), top: Space.lg);
    }
  }
}

/// Styled text with links; owns its tap recognizers so they are disposed.
class _Rich extends StatefulWidget {
  const _Rich({required this.spans, required this.style});
  final List<Span> spans;
  final TextStyle style;

  @override
  State<_Rich> createState() => _RichState();
}

class _RichState extends State<_Rich> {
  final _recognizers = <TapGestureRecognizer>[];

  void _clear() {
    for (final r in _recognizers) {
      r.dispose();
    }
    _recognizers.clear();
  }

  TapGestureRecognizer? _linkTap(String? href) {
    if (href == null) return null;
    final r = TapGestureRecognizer()..onTap = () => UrlOpener.open(href);
    _recognizers.add(r);
    return r;
  }

  @override
  void dispose() {
    _clear();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    _clear();
    final colors = context.colors;
    return Text.rich(
      TextSpan(
        style: widget.style,
        children: [
          for (final s in widget.spans)
            TextSpan(
              text: s.text,
              style: TextStyle(
                fontWeight: s.bold ? FontWeight.w700 : null,
                fontStyle: s.italic ? FontStyle.italic : null,
                fontFamily: s.code ? 'Menlo' : null,
                fontFamilyFallback: s.code
                    ? const ['Roboto Mono', 'monospace']
                    : null,
                backgroundColor: s.code ? colors.surfaceContainerHighest : null,
                color: s.href != null ? colors.primary : null,
                decoration: s.href != null ? TextDecoration.underline : null,
                decorationColor: colors.primary,
              ),
              recognizer: _linkTap(s.href),
            ),
        ],
      ),
    );
  }
}

class _ArticleImage extends StatelessWidget {
  const _ArticleImage({required this.block});
  final ArticleBlock block;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final name = block.name;
    final label = block.alt.isNotEmpty ? block.alt : spansText(block.caption);
    Widget placeholder() => Container(
      height: 160,
      width: double.infinity,
      decoration: BoxDecoration(
        color: colors.surfaceContainerLow,
        borderRadius: AppShape.mediumBorder,
      ),
      padding: const EdgeInsets.all(Space.md),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(
            Icons.image_not_supported_outlined,
            color: colors.onSurfaceVariant,
          ),
          const SizedBox(height: Space.sm),
          Text(
            label.isEmpty ? 'Picture not saved' : 'Picture not saved: $label',
            textAlign: TextAlign.center,
            maxLines: 3,
            overflow: TextOverflow.ellipsis,
            style: context.text.bodySmall!.copyWith(
              color: colors.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );

    Widget picture() {
      if (name == null) return placeholder();
      final path = context.read<AppState>().mediaPath(name);
      return Semantics(
        image: true,
        label: label.isEmpty ? null : label,
        button: true,
        child: InkWell(
          borderRadius: AppShape.mediumBorder,
          onTap: () => _enlarge(context, path, label),
          child: ClipRRect(
            borderRadius: AppShape.mediumBorder,
            child: Image.file(
              File(path),
              width: double.infinity,
              fit: BoxFit.fitWidth,
              errorBuilder: (_, _, _) => placeholder(),
            ),
          ),
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        picture(),
        if (block.caption.isNotEmpty) ...[
          const SizedBox(height: Space.sm),
          _Rich(
            spans: block.caption,
            style: context.text.bodySmall!.copyWith(
              color: colors.onSurfaceVariant,
            ),
          ),
        ],
      ],
    );
  }

  void _enlarge(BuildContext context, String path, String label) {
    showDialog<void>(
      context: context,
      builder: (c) => Dialog.fullscreen(
        backgroundColor: c.colors.scrim,
        child: Stack(
          children: [
            Positioned.fill(
              child: InteractiveViewer(
                maxScale: 5,
                child: Center(
                  child: Image.file(
                    File(path),
                    fit: BoxFit.contain,
                    errorBuilder: (_, _, _) => const SizedBox(),
                  ),
                ),
              ),
            ),
            SafeArea(
              child: Align(
                alignment: Alignment.topRight,
                child: Padding(
                  padding: const EdgeInsets.all(Space.sm),
                  child: IconButton.filledTonal(
                    tooltip: 'Close',
                    icon: const Icon(Icons.close),
                    onPressed: () => Navigator.pop(c),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ArticleTable extends StatelessWidget {
  const _ArticleTable({required this.block});
  final ArticleBlock block;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final cols = block.rows.fold<int>(0, (m, r) => r.length > m ? r.length : m);
    if (cols == 0) return const SizedBox();
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Table(
        defaultColumnWidth: const IntrinsicColumnWidth(),
        border: TableBorder.all(color: colors.outlineVariant),
        children: [
          for (var r = 0; r < block.rows.length; r++)
            TableRow(
              decoration: block.header && r == 0
                  ? BoxDecoration(color: colors.surfaceContainerHigh)
                  : null,
              children: [
                for (var c = 0; c < cols; c++)
                  Padding(
                    padding: const EdgeInsets.all(Space.sm),
                    child: _Rich(
                      spans: c < block.rows[r].length
                          ? block.rows[r][c]
                          : const [],
                      style:
                          (block.header && r == 0
                                  ? context.text.labelLarge!
                                  : context.text.bodyMedium!)
                              .copyWith(color: colors.onSurface),
                    ),
                  ),
              ],
            ),
        ],
      ),
    );
  }
}
