import 'package:desktop_drop/desktop_drop.dart';
import 'package:flutter/material.dart';

import '../core/tokens.dart';
import '../theme/app_tokens.dart';

import 'package:provider/provider.dart';

import '../core/layout.dart';
import '../core/theme.dart';
import '../domain/cloze.dart';
import '../domain/models.dart';
import '../state/app_state.dart';
import 'common.dart';
import 'image_pick.dart';
import 'occlusion.dart';
import '../theme/app_color_scheme.dart';

String cardTypeLabel(CardType t) => switch (t) {
  CardType.basic => 'Basic',
  CardType.cloze => 'Cloze',
  CardType.imageOcclusion => 'Image',
};

IconData cardTypeIcon(CardType t) => switch (t) {
  CardType.basic => Icons.flip_outlined,
  CardType.cloze => Icons.edit_note,
  CardType.imageOcclusion => Icons.image_outlined,
};

/// Create a card of any type, or edit an existing one (its type is fixed).
class CardEditorScreen extends StatefulWidget {
  const CardEditorScreen({
    super.key,
    required this.materialId,
    this.editing,
    this.pickImage = pickImageFromGallery,
    this.loadImage = stageDroppedImage,
  });
  final String materialId;
  final Flashcard? editing;
  final ImagePickFn pickImage;

  /// Reads a dropped file; replaceable in tests.
  final ImageLoadFn loadImage;

  @override
  State<CardEditorScreen> createState() => _CardEditorScreenState();
}

class _CardEditorScreenState extends State<CardEditorScreen> {
  final _front = TextEditingController();
  final _back = TextEditingController();
  final _cloze = TextEditingController();
  CardType _type = CardType.basic;
  bool _submitted = false;
  bool _saving = false;
  String? _error;

  String? _imagePath;
  double _aspect = 1;
  List<OcclusionMask> _masks = [];
  bool _dropping = false;

  bool get _isEdit => widget.editing != null;

  @override
  void initState() {
    super.initState();
    final c = widget.editing;
    if (c == null) return;
    _type = c.type;
    switch (c.type) {
      case CardType.basic:
        _front.text = c.front;
        _back.text = c.back;
      case CardType.cloze:
        // Cards made before cloze markers existed only have the rendered text.
        _cloze.text =
            c.clozeText ?? c.front.replaceFirst('[…]', '{{c1::${c.back}}}');
      case CardType.imageOcclusion:
        _imagePath = context.read<AppState>().mediaPath(c.imageName!);
        _aspect = c.imageAspect ?? 1;
        _masks = List.of(c.masks);
    }
  }

  @override
  void dispose() {
    _front.dispose();
    _back.dispose();
    _cloze.dispose();
    super.dispose();
  }

  void _hideSelection({required bool sameAsLast}) {
    final sel = _cloze.selection;
    final text = _cloze.text;
    final nums = clozeNumbers(text);
    final num = sameAsLast && nums.isNotEmpty
        ? nums.last
        : nextClozeNumber(text);
    final r = wrapCloze(text, sel.start, sel.end, num);
    if (r == null) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(
            content: Text('Select the text you want to hide first.'),
          ),
        );
      return;
    }
    setState(() {
      _cloze.value = TextEditingValue(
        text: r.text,
        selection: TextSelection.collapsed(offset: r.cursor),
      );
    });
  }

  Future<void> _editMask(int i) async {
    final r = await showModalBottomSheet<_MaskEdit>(
      context: context,
      isScrollControlled: true,
      builder: (_) => _MaskSheet(index: i, mask: _masks[i]),
    );
    if (r == null || !mounted) return;
    setState(() {
      final next = [..._masks];
      if (r.delete) {
        next.removeAt(i);
      } else {
        next[i] = next[i].copyWith(question: r.question, answer: r.answer);
      }
      _masks = next;
    });
  }

  /// Files dropped onto the image area (desktop only).
  Future<void> _onDropped(List<String> paths) async {
    setState(() => _dropping = false);
    final path = firstImagePath(paths);
    if (path == null) {
      _say('Drop an image file (PNG, JPG, GIF, WebP or BMP).');
      return;
    }
    try {
      final picked = await widget.loadImage(path);
      if (picked == null || !mounted) return;
      setState(() {
        _imagePath = picked.path;
        _aspect = picked.aspect;
        _masks = [];
      });
    } catch (_) {
      _say('Could not open that image.');
    }
  }

  void _say(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  Future<void> _choose() async {
    try {
      final picked = await widget.pickImage();
      if (picked == null || !mounted) return;
      setState(() {
        _imagePath = picked.path;
        _aspect = picked.aspect;
        _masks = [];
      });
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Could not open that image.')),
      );
    }
  }

  Future<void> _save() async {
    if (_saving) return;
    final s = context.read<AppState>();
    setState(() {
      _submitted = true;
      _error = null;
    });
    String? error;
    int created = 0;
    _saving = true;
    try {
      switch (_type) {
        case CardType.basic:
          if (_front.text.trim().isEmpty || _back.text.trim().isEmpty) return;
          if (_isEdit) {
            await s.updateBasicCard(widget.editing!, _front.text, _back.text);
          } else {
            await s.addCard(widget.materialId, _front.text, _back.text);
            created = 1;
          }
        case CardType.cloze:
          if (!hasCloze(_cloze.text)) {
            error = 'Hide at least one word: select it, then tap "Hide".';
          } else if (_isEdit) {
            await s.updateClozeGroup(widget.editing!, _cloze.text);
          } else {
            created = await s.addClozeCards(widget.materialId, _cloze.text);
          }
        case CardType.imageOcclusion:
          if (_imagePath == null) {
            error = 'Choose an image first.';
          } else if (_masks.isEmpty) {
            error = 'Drag on the image to hide at least one area.';
          } else if (_isEdit) {
            await s.updateOcclusionMasks(widget.editing!, _masks);
          } else {
            created = await s.addImageOcclusion(
              widget.materialId,
              _imagePath!,
              _aspect,
              _masks,
            );
          }
      }
    } finally {
      _saving = false;
    }
    if (!mounted) return;
    if (error != null) {
      setState(() => _error = error);
      return;
    }
    Navigator.of(context).pop(created);
  }

  @override
  Widget build(BuildContext context) => PaperBackground(
    child: Scaffold(
      appBar: AppBar(
        title: Text(_isEdit ? 'Edit card' : 'New card'),
        actions: [
          TextButton(onPressed: _save, child: Text(_isEdit ? 'Save' : 'Add')),
        ],
      ),
      body: ListView(
        padding: contentPadding(context, top: 8, bottom: 32),
        children: [
          if (!_isEdit) ...[
            SizedBox(
              width: double.infinity,
              child: SegmentedButton<CardType>(
                showSelectedIcon: false,
                segments: [
                  for (final t in CardType.values)
                    ButtonSegment(
                      value: t,
                      icon: Icon(cardTypeIcon(t), size: 18),
                      label: Text(cardTypeLabel(t)),
                    ),
                ],
                selected: {_type},
                onSelectionChanged: (v) => setState(() {
                  _type = v.first;
                  _error = null;
                }),
              ),
            ),
            const SizedBox(height: 20),
          ],
          if (_error != null)
            Padding(
              padding: const EdgeInsets.only(bottom: Space.compact),
              child: Text(
                _error!,
                style: context.text.bodyMedium!.copyWith(
                  color: Theme.of(context).colorScheme.error,
                ),
              ),
            ),
          switch (_type) {
            CardType.basic => _basicForm(),
            CardType.cloze => _clozeForm(),
            CardType.imageOcclusion => _imageForm(),
          },
          const SizedBox(height: 20),
          FilledButton(
            onPressed: _save,
            child: Text(_isEdit ? 'Save changes' : 'Add card'),
          ),
        ],
      ),
    ),
  );

  Widget _hint(String text) => Padding(
    padding: const EdgeInsets.only(bottom: Space.compact),
    child: Text(
      text,
      style: context.text.bodyMedium!.copyWith(
        color: context.colors.onSurfaceVariant,
      ),
    ),
  );

  Widget _basicForm() => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      _hint('A classic question and answer pair.'),
      TextField(
        controller: _front,
        minLines: 2,
        maxLines: 5,
        decoration: InputDecoration(
          labelText: 'Front',
          border: const OutlineInputBorder(),
          errorText: _submitted && _front.text.trim().isEmpty
              ? 'Required'
              : null,
        ),
        onChanged: (_) => setState(() {}),
      ),
      const SizedBox(height: Space.compact),
      TextField(
        controller: _back,
        minLines: 2,
        maxLines: 5,
        decoration: InputDecoration(
          labelText: 'Back',
          border: const OutlineInputBorder(),
          errorText: _submitted && _back.text.trim().isEmpty
              ? 'Required'
              : null,
        ),
        onChanged: (_) => setState(() {}),
      ),
    ],
  );

  Widget _clozeForm() {
    final nums = clozeNumbers(_cloze.text);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _hint(
          'Hide words inside a sentence. Select a word and tap Hide. '
          'Or type {{c1::answer}} yourself; add ::hint for a clue.',
        ),
        TextField(
          controller: _cloze,
          minLines: 4,
          maxLines: 8,
          decoration: const InputDecoration(
            labelText: 'Text',
            alignLabelWithHint: true,
            border: OutlineInputBorder(),
          ),
          onChanged: (_) => setState(() {}),
        ),
        const SizedBox(height: Space.compact),
        Row(
          children: [
            Expanded(
              child: FilledButton.tonalIcon(
                onPressed: () => _hideSelection(sameAsLast: false),
                icon: const Icon(Icons.visibility_off_outlined, size: 18),
                label: Text('Hide (c${nextClozeNumber(_cloze.text)})'),
              ),
            ),
            if (nums.isNotEmpty) ...[
              const SizedBox(width: Space.sm),
              Expanded(
                child: OutlinedButton(
                  onPressed: () => _hideSelection(sameAsLast: true),
                  child: Text('Same card (c${nums.last})'),
                ),
              ),
            ],
          ],
        ),
        const SizedBox(height: Space.md),
        if (nums.isEmpty)
          Text(
            'No hidden words yet.',
            style: context.text.bodyMedium!.copyWith(
              color: context.colors.onSurfaceVariant,
            ),
          )
        else ...[
          Text(
            '${nums.length} ${nums.length == 1 ? 'card' : 'cards'} will be created',
            style: context.text.titleSmall,
          ),
          const SizedBox(height: Space.sm),
          for (final n in nums)
            Padding(
              padding: const EdgeInsets.only(bottom: Space.sm),
              child: SoftCard(
                child: Text.rich(
                  TextSpan(
                    children: [
                      TextSpan(
                        text: 'Card $n  ',
                        style: context.text.bodySmall!.copyWith(
                          color: context.colors.onSurfaceVariant,
                        ),
                      ),
                      TextSpan(text: clozeFront(_cloze.text, n)),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ],
    );
  }

  Widget _imageForm() {
    final body = _imageFormBody();
    // A new image can only be dropped while creating, on desktop.
    if (!isDesktop || _isEdit) return body;
    return DropTarget(
      onDragEntered: (_) => setState(() => _dropping = true),
      onDragExited: (_) => setState(() => _dropping = false),
      onDragDone: (d) => _onDropped([for (final f in d.files) f.path]),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 120),
        padding: const EdgeInsets.all(Space.xs),
        decoration: BoxDecoration(
          color: _dropping
              ? context.colors.secondaryContainer.withValues(alpha: 0.3)
              : null,
          border: Border.all(
            color: _dropping
                ? context.colors.secondary
                : context.colors.secondary.withValues(alpha: 0),
            width: 2,
          ),
          borderRadius: AppShape.largeBorder,
        ),
        child: body,
      ),
    );
  }

  Widget _imageFormBody() => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      _hint(
        'Hide parts of a diagram. Each hidden area becomes its own card. '
        'Drag on the image to hide an area; tap a hidden area to add a question or remove it.',
      ),
      if (_imagePath == null)
        SoftCard(
          onTap: _choose,
          padding: const EdgeInsets.symmetric(vertical: Space.xxl),
          child: Column(
            children: [
              Icon(
                Icons.add_photo_alternate_outlined,
                size: 40,
                color: context.colors.secondary,
              ),
              const SizedBox(height: Space.sm),
              Text(
                isDesktop && !_isEdit
                    ? 'Choose an image, or drop one here'
                    : 'Choose image',
              ),
            ],
          ),
        )
      else ...[
        Row(
          children: [
            Text(
              '${_masks.length} hidden ${_masks.length == 1 ? 'area' : 'areas'}',
              style: context.text.titleSmall,
            ),
            const Spacer(),
            TextButton.icon(
              onPressed: _masks.isEmpty
                  ? null
                  : () => setState(
                      () => _masks = _masks.sublist(0, _masks.length - 1),
                    ),
              icon: const Icon(Icons.undo, size: 18),
              label: const Text('Undo'),
            ),
            TextButton(
              onPressed: _masks.isEmpty
                  ? null
                  : () => setState(() => _masks = []),
              child: const Text('Clear'),
            ),
            if (!_isEdit)
              TextButton(onPressed: _choose, child: const Text('Change')),
          ],
        ),
        const SizedBox(height: Space.sm),
        OcclusionCanvas(
          imagePath: _imagePath!,
          aspect: _aspect,
          masks: _masks,
          onChanged: (m) => setState(() => _masks = m),
          onTapMask: _editMask,
        ),
        if (_masks.isNotEmpty) ...[
          const SizedBox(height: Space.md),
          Text('Questions for hidden areas', style: context.text.titleSmall),
          const SizedBox(height: Space.sm),
          for (var i = 0; i < _masks.length; i++)
            Padding(
              padding: const EdgeInsets.only(bottom: Space.sm),
              child: SoftCard(
                onTap: () => _editMask(i),
                padding: const EdgeInsets.symmetric(
                  horizontal: Space.compact,
                  vertical: Space.compact,
                ),
                child: Row(
                  children: [
                    CircleAvatar(
                      radius: 12,
                      backgroundColor: context.colors.primary,
                      child: Text(
                        '${i + 1}',
                        style: context.text.bodySmall!.copyWith(
                          color: context.colors.onPrimary,
                        ),
                      ),
                    ),
                    const SizedBox(width: Space.compact),
                    Expanded(
                      child: Text(
                        _masks[i].question.trim().isEmpty
                            ? 'Add a question'
                            : _masks[i].question.trim(),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: context.text.bodyMedium!.copyWith(
                          color: _masks[i].question.trim().isEmpty
                              ? context.colors.onSurfaceVariant
                              : context.colors.onSurface,
                        ),
                      ),
                    ),
                    Icon(
                      Icons.edit_outlined,
                      size: 18,
                      color: context.colors.onSurfaceVariant,
                    ),
                  ],
                ),
              ),
            ),
        ],
      ],
    ],
  );
}

class _MaskEdit {
  const _MaskEdit({this.delete = false, this.question = '', this.answer = ''});
  final bool delete;
  final String question;
  final String answer;
}

/// Edits the question and answer of one hidden area. Owns its controllers.
class _MaskSheet extends StatefulWidget {
  const _MaskSheet({required this.index, required this.mask});
  final int index;
  final OcclusionMask mask;

  @override
  State<_MaskSheet> createState() => _MaskSheetState();
}

class _MaskSheetState extends State<_MaskSheet> {
  late final _question = TextEditingController(text: widget.mask.question);
  late final _answer = TextEditingController(text: widget.mask.answer);

  @override
  void dispose() {
    _question.dispose();
    _answer.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.fromLTRB(
      20,
      20,
      20,
      20 + MediaQuery.of(context).viewInsets.bottom,
    ),
    child: SafeArea(
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Hidden area ${widget.index + 1}',
              style: context.text.titleMedium!,
            ),
            const SizedBox(height: Space.xs),
            Text(
              'The question is shown on the card instead of a number. '
              'The answer is optional; the image itself is revealed either way.',
              style: context.text.bodyMedium!.copyWith(
                color: context.colors.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: Space.md),
            TextField(
              controller: _question,
              autofocus: true,
              maxLength: 200,
              minLines: 1,
              maxLines: 3,
              textInputAction: TextInputAction.next,
              decoration: const InputDecoration(
                labelText: 'Question',
                hintText: 'e.g. Which organelle produces ATP?',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: Space.sm),
            TextField(
              controller: _answer,
              maxLength: 120,
              minLines: 1,
              maxLines: 2,
              decoration: const InputDecoration(
                labelText: 'Answer (optional)',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: Space.compact),
            FilledButton(
              onPressed: () => Navigator.pop(
                context,
                _MaskEdit(
                  question: _question.text.trim(),
                  answer: _answer.text.trim(),
                ),
              ),
              child: const Text('Save'),
            ),
            TextButton.icon(
              onPressed: () async {
                final ok = await confirmAction(
                  context,
                  title: 'Delete this area?',
                  message: 'The hidden area and its question will be removed.',
                );
                if (ok && context.mounted) {
                  Navigator.pop(context, const _MaskEdit(delete: true));
                }
              },
              icon: Icon(
                Icons.delete_outline,
                color: Theme.of(context).colorScheme.error,
              ),
              label: Text(
                'Delete this area',
                style: context.text.bodyMedium!.copyWith(
                  color: Theme.of(context).colorScheme.error,
                ),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}
