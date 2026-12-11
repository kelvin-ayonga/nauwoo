import 'package:flutter/foundation.dart';

import '../data/prefs.dart';
import 'dark_mode.dart';

/// Rows and cards sit closer together when true (more on screen at once).
final ValueNotifier<bool> compactDensity = ValueNotifier(false);

/// Multiplies every font size; 1 is the system size.
final ValueNotifier<double> textScale = ValueNotifier(1);

/// Whether the Library's list pane is showing (it can be folded away to give
/// the deck detail the whole width).
final ValueNotifier<bool> libraryListOpen = ValueNotifier(true);

const double minTextScale = 0.9;
const double maxTextScale = 1.4;

/// Reads the saved appearance, and saves each change from now on.
void bindAppearance(Prefs prefs) {
  darkMode.value = prefs['dark'] == true;
  compactDensity.value = prefs['compact'] == true;
  libraryListOpen.value = prefs['listPane'] != false;
  final saved = prefs['textScale'];
  textScale.value = saved is num
      ? saved.toDouble().clamp(minTextScale, maxTextScale)
      : 1;
}

void setDark(Prefs prefs, bool on) {
  darkMode.value = on;
  prefs['dark'] = on;
}

void setCompact(Prefs prefs, bool on) {
  compactDensity.value = on;
  prefs['compact'] = on;
}

void setTextScale(Prefs prefs, double scale) {
  final s = (scale * 20).round() / 20; // steps of 5%
  textScale.value = s.clamp(minTextScale, maxTextScale);
  prefs['textScale'] = textScale.value;
}

void setListOpen(Prefs prefs, bool open) {
  libraryListOpen.value = open;
  prefs['listPane'] = open;
}
