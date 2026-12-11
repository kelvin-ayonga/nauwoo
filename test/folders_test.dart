import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:nauwoo/ai/ai_service.dart';
import 'package:nauwoo/data/store.dart';
import 'package:nauwoo/state/app_state.dart';

Future<AppState> newState({Store? store}) async {
  final s = AppState(
    store: store ?? MemoryStore(),
    ai: MockAiService(delay: Duration.zero),
    clock: () => DateTime(2026, 5, 1, 9),
  );
  await s.init();
  return s;
}

Future<String> deck(AppState s, String title) async {
  final m = await s.addTextNote(title, '');
  await Future<void>.delayed(const Duration(milliseconds: 10));
  return m.id;
}

void main() {
  group('creating and naming', () {
    test(
      'trims, rejects empty / too long / duplicate (case-insensitive) names',
      () async {
        final s = await newState();
        expect((await s.addFolder('  Biology  '))!.name, 'Biology');
        expect(await s.addFolder('   '), isNull);
        expect(await s.addFolder('x' * 61), isNull);
        expect((await s.addFolder('x' * 60)), isNotNull);
        expect(await s.addFolder('biology'), isNull);
        expect(s.folders.length, 2);
      },
    );

    test('folders are listed alphabetically regardless of case', () async {
      final s = await newState();
      for (final n in ['zebra', 'Apple', 'mango']) {
        await s.addFolder(n);
      }
      expect(s.sortedFolders.map((f) => f.name), ['Apple', 'mango', 'zebra']);
    });

    test(
      'rename: allows own name and new names, rejects clashes and blanks',
      () async {
        final s = await newState();
        final a = (await s.addFolder('A'))!;
        await s.addFolder('B');
        expect(
          await s.renameFolder(a.id, 'a'),
          isTrue,
          reason: 'same folder, new casing',
        );
        expect(a.name, 'a');
        expect(await s.renameFolder(a.id, 'b'), isFalse);
        expect(await s.renameFolder(a.id, '  '), isFalse);
        expect(await s.renameFolder('missing', 'Z'), isFalse);
        expect(await s.renameFolder(a.id, 'Chem'), isTrue);
        expect(a.name, 'Chem');
      },
    );
  });

  group('membership', () {
    test(
      'a deck can be in several folders and folders hold several decks',
      () async {
        final s = await newState();
        final d1 = await deck(s, 'D1');
        final d2 = await deck(s, 'D2');
        final f1 = (await s.addFolder('F1'))!;
        final f2 = (await s.addFolder('F2'))!;

        await s.setDeckFolders(d1, {f1.id, f2.id});
        await s.setDeckFolders(d2, {f2.id});
        expect(s.foldersOf(d1).map((f) => f.name), ['F1', 'F2']);
        expect(s.decksIn(f2.id).map((m) => m.id).toSet(), {d1, d2});
        expect(s.decksIn(f1.id).map((m) => m.id), [d1]);

        await s.setDeckFolders(d1, {f1.id});
        expect(s.decksIn(f2.id).map((m) => m.id), [d2]);
      },
    );

    test(
      'setDeckFolders ignores unknown ids; setFolderDecks adds and removes',
      () async {
        final s = await newState();
        final d1 = await deck(s, 'D1');
        final d2 = await deck(s, 'D2');
        final f = (await s.addFolder('F'))!;
        await s.setDeckFolders(d1, {f.id, 'ghost'});
        expect(s.materialById(d1)!.folderIds, {f.id});

        await s.setFolderDecks(f.id, {d2});
        expect(s.materialById(d1)!.folderIds, isEmpty);
        expect(s.materialById(d2)!.folderIds, {f.id});
        await s.setFolderDecks('ghost', {d1});
        expect(s.materialById(d1)!.folderIds, isEmpty);
      },
    );

    test(
      'deleting a folder keeps its decks; deleting a deck empties the folder',
      () async {
        final s = await newState();
        final d1 = await deck(s, 'D1');
        final d2 = await deck(s, 'D2');
        final f = (await s.addFolder('F'))!;
        final g = (await s.addFolder('G'))!;
        await s.setFolderDecks(f.id, {d1, d2});
        await s.setDeckFolders(d1, {f.id, g.id});

        await s.deleteMaterial(d2);
        expect(s.decksIn(f.id).map((m) => m.id), [d1]);

        await s.deleteFolder(f.id);
        expect(s.folderById(f.id), isNull);
        expect(s.materialById(d1), isNotNull);
        expect(s.materialById(d1)!.folderIds, {g.id});
        expect(s.foldersOf(d1).map((x) => x.name), ['G']);
      },
    );
  });

  group('persistence', () {
    test('folders and memberships survive a restart', () async {
      final dir = await Directory.systemTemp.createTemp('nauwoo_folders');
      addTearDown(() => dir.delete(recursive: true));
      final file = File('${dir.path}/data.json');
      final s = await newState(store: FileStore(file));
      final d = await deck(s, 'D');
      final f1 = (await s.addFolder('One'))!;
      final f2 = (await s.addFolder('Two'))!;
      await s.setDeckFolders(d, {f1.id, f2.id});

      final s2 = await newState(store: FileStore(file));
      expect(s2.sortedFolders.map((f) => f.name), ['One', 'Two']);
      expect(s2.materialById(d)!.folderIds, {f1.id, f2.id});
      expect(s2.folderById(f1.id)!.createdAt, DateTime(2026, 5, 1, 9));
    });

    test('data saved before folders existed still loads', () async {
      final dir = await Directory.systemTemp.createTemp('nauwoo_legacy');
      addTearDown(() => dir.delete(recursive: true));
      final file = File('${dir.path}/data.json')
        ..writeAsStringSync(
          jsonEncode({
            'version': 1,
            'materials': [
              {
                'id': 'm1',
                'title': 'Old deck',
                'kind': 'textNote',
                'createdAt': 0,
                'status': 'ready',
              },
            ],
            'cards': [],
            'reviewDays': [],
          }),
        );
      final s = await newState(store: FileStore(file));
      expect(s.materials.single.title, 'Old deck');
      expect(s.materials.single.folderIds, isEmpty);
      expect(s.folders, isEmpty);
    });
  });
}
