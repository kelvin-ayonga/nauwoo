import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

import '../theme/app_tokens.dart';

/// Widest the main content gets; wider screens (tablets, desktop windows)
/// get extra side margin instead of stretched cards.
const double kContentMaxWidth = 640;

/// For pages that show a grid of cards (three columns fit).
const double kWideContentMaxWidth = 1120;

/// At least [min] on phones; grows to center content on wide screens.
double sidePadding(
  BuildContext context, {
  double min = 16,
  double maxWidth = kContentMaxWidth,
}) {
  final width = MediaQuery.sizeOf(context).width;
  return math.max(min, (width - maxWidth) / 2);
}

/// Side margin of a top-level page: one value on every page, so content
/// starts at the same x whichever destination you open.
double pageGutter(BuildContext context) => WindowSize.ofContext(context).margin;

/// Padding for scrollable screens: scrolling still spans the full width,
/// only the content is centered.
EdgeInsets contentPadding(
  BuildContext context, {
  double side = 16,
  double top = 0,
  double bottom = 0,
  double maxWidth = kContentMaxWidth,
}) {
  final s = sidePadding(context, min: side, maxWidth: maxWidth);
  return EdgeInsets.fromLTRB(s, top, s, bottom);
}

/// Centers [child] and limits its width, for non-scrolling layouts.
class ContentWidth extends StatelessWidget {
  const ContentWidth({
    super.key,
    required this.child,
    this.maxWidth = kContentMaxWidth,
  });
  final Widget child;
  final double maxWidth;

  @override
  Widget build(BuildContext context) => Align(
    alignment: Alignment.topCenter,
    child: ConstrainedBox(
      constraints: BoxConstraints(maxWidth: maxWidth),
      child: child,
    ),
  );
}

/// True on macOS, Windows and Linux (where keyboard hints make sense).
bool get isDesktop =>
    !kIsWeb &&
    const {
      TargetPlatform.macOS,
      TargetPlatform.windows,
      TargetPlatform.linux,
    }.contains(defaultTargetPlatform);

/// Columns for a card grid in [width]: 1 on phones, 2 on tablets, 3-4 on desktop.
int gridColumns(double width) =>
    width >= 1080 ? 4 : (width >= 880 ? 3 : (width >= 560 ? 2 : 1));
