import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// Opens one of the Library's views ("All decks", "Folders" or "Audio") the way
/// a person does: the Library menu on the rail, or the tab on a phone.
Future<void> openLibraryView(WidgetTester tester, String view) async {
  if (find.byType(NavigationRail).evaluate().isNotEmpty) {
    final icon = find.descendant(
      of: find.byType(NavigationRail),
      matching: find.byWidgetPredicate(
        (w) =>
            w is Icon &&
            (w.icon == Icons.menu_book || w.icon == Icons.menu_book_outlined),
      ),
    );
    await tester.tap(icon.first);
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(MenuItemButton, view));
  } else {
    await tester.tap(find.text(view).first);
  }
  await tester.pumpAndSettle();
}
