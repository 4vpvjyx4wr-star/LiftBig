import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:liftbig/catalog/liftbig_catalog.dart';
import 'package:liftbig/data/app_database.dart';
import 'package:liftbig/journal/journal_repository.dart';
import 'package:liftbig/theme.dart';
import 'package:liftbig/ui/build_plan_sheet.dart';

LibraryLift _lift(String id, String name) {
  return LibraryLift(
    id: id,
    name: name,
    muscleGroups: const [],
    tags: const [],
    equipment: '',
    summary: '',
    instructions: const [],
    tips: const [],
    cues: const [],
    tutorialUrl: '',
    isCardio: false,
    repBasedCore: false,
  );
}

LiftBigCatalog _catalog() {
  return LiftBigCatalog(
    lifts: [_lift('bench-press', 'Bench Press')],
    plans: const [],
    starterWorkouts: const [],
    quiz: const [],
  );
}

Future<JournalRepository> _journal() async {
  return JournalRepository(AppDatabase(NativeDatabase.memory()));
}

Future<void> _openPaste(
  WidgetTester tester, {
  required JournalRepository journal,
  Size size = const Size(400, 900),
  double keyboard = 0,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  tester.view.viewInsets = FakeViewPadding(bottom: keyboard);
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  addTearDown(tester.view.resetViewInsets);

  await tester.pumpWidget(
    MaterialApp(
      theme: buildLiftBigTheme(),
      home: Scaffold(
        body: Builder(
          builder: (context) {
            return TextButton(
              onPressed: () => showPastePlanSheet(
                context,
                catalog: _catalog(),
                journal: journal,
              ),
              child: const Text('Open'),
            );
          },
        ),
      ),
    ),
  );
  await tester.tap(find.text('Open'));
  await tester.pumpAndSettle();
}

double _gap(Rect above, Rect below) => below.top - above.bottom;

void _expectEvenGaps(List<double> gaps) {
  expect(gaps, isNotEmpty);
  for (final gap in gaps) {
    expect(gap, closeTo(12, 1.5), reason: 'gaps were $gaps');
  }
}

void main() {
  testWidgets('paste sheet keeps even gaps with the keyboard open', (
    tester,
  ) async {
    final journal = await _journal();
    addTearDown(() async {
      await tester.pumpWidget(const SizedBox.shrink());
      await journal.db.close();
    });
    await _openPaste(tester, journal: journal, keyboard: 300);

    expect(find.text('Paste a plan'), findsOneWidget);
    expect(tester.takeException(), isNull);

    final titleRow = tester.getRect(
      find.byKey(const ValueKey('paste-title-row')),
    );
    final helper = tester.getRect(find.byKey(const ValueKey('paste-helper')));
    final mode = tester.getRect(find.byKey(const ValueKey('paste-mode')));
    final field = tester.getRect(find.byKey(const ValueKey('paste-field')));
    final count = tester.getRect(
      find.byKey(const ValueKey('paste-line-count')),
    );
    final read = tester.getRect(find.widgetWithText(FilledButton, 'Read plan'));

    _expectEvenGaps([
      _gap(titleRow, helper),
      _gap(helper, mode),
      _gap(mode, field),
      _gap(field, count),
      _gap(count, read),
    ]);
    expect(field.height, greaterThan(48));

    await tester.enterText(
      find.byKey(const ValueKey('paste-field')),
      'Day: Push\nBench Press 3x8 @ 185',
    );
    await tester.pumpAndSettle();

    final filledTitle = tester.getRect(
      find.byKey(const ValueKey('paste-title-row')),
    );
    final filledHelper = tester.getRect(
      find.byKey(const ValueKey('paste-helper')),
    );
    final filledMode = tester.getRect(find.byKey(const ValueKey('paste-mode')));
    final filledField = tester.getRect(
      find.byKey(const ValueKey('paste-field')),
    );
    final filledCount = tester.getRect(
      find.byKey(const ValueKey('paste-line-count')),
    );
    final filledRead = tester.getRect(
      find.widgetWithText(FilledButton, 'Read plan'),
    );
    _expectEvenGaps([
      _gap(filledTitle, filledHelper),
      _gap(filledHelper, filledMode),
      _gap(filledMode, filledField),
      _gap(filledField, filledCount),
      _gap(filledCount, filledRead),
    ]);
    expect(find.text('2 lines pasted'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'paste sheet stays overflow-free on a short keyboard-open screen',
    (tester) async {
      final journal = await _journal();
      addTearDown(() async {
        await tester.pumpWidget(const SizedBox.shrink());
        await journal.db.close();
      });
      await _openPaste(
        tester,
        journal: journal,
        size: const Size(390, 700),
        keyboard: 320,
      );

      expect(find.text('Paste a plan'), findsOneWidget);
      expect(find.text('Read plan'), findsOneWidget);
      expect(tester.takeException(), isNull);

      final titleRow =
          tester.getRect(find.byKey(const ValueKey('paste-title-row')));
      final helper = tester.getRect(find.byKey(const ValueKey('paste-helper')));
      final mode = tester.getRect(find.byKey(const ValueKey('paste-mode')));
      final field = tester.getRect(find.byKey(const ValueKey('paste-field')));
      final count =
          tester.getRect(find.byKey(const ValueKey('paste-line-count')));
      final read =
          tester.getRect(find.widgetWithText(FilledButton, 'Read plan'));
      _expectEvenGaps([
        _gap(titleRow, helper),
        _gap(helper, mode),
        _gap(mode, field),
        _gap(field, count),
        _gap(count, read),
      ]);
    },
  );

  testWidgets('info sheet preview aligns with the 20px padding and Copy gap', (
    tester,
  ) async {
    final journal = await _journal();
    addTearDown(() async {
      await tester.pumpWidget(const SizedBox.shrink());
      await journal.db.close();
    });
    await _openPaste(tester, journal: journal);

    await tester.tap(find.byTooltip('AI prompt and format'));
    await tester.pumpAndSettle();
    expect(find.text('AI prompt builder'), findsOneWidget);

    await tester.ensureVisible(find.text('Preview prompt'));
    await tester.pumpAndSettle();

    final copyFinder = find.widgetWithText(FilledButton, 'Copy AI prompt');
    final tileFinder = find.byType(ExpansionTile);
    final collapsedCopy = tester.getRect(copyFinder);
    final collapsedTile = tester.getRect(tileFinder);
    expect(collapsedCopy.left, closeTo(20, 1));
    expect(collapsedTile.left, closeTo(20, 1));
    expect(collapsedCopy.top - collapsedTile.bottom, closeTo(12, 2));

    await tester.tap(find.text('Preview prompt'));
    await tester.pumpAndSettle();
    final promptScroll = tester.state<ScrollableState>(
      find
          .descendant(
            of: find.byKey(const ValueKey('paste-prompt-scroll')),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    promptScroll.position.jumpTo(promptScroll.position.maxScrollExtent);
    await tester.pumpAndSettle();

    final preview = tester.getRect(
      find.byKey(const ValueKey('paste-prompt-preview')),
    );
    final expandedCopy = tester.getRect(copyFinder);
    final scrollBox = tester.getRect(
      find.byKey(const ValueKey('paste-prompt-scroll')),
    );
    expect(preview.left, closeTo(expandedCopy.left, 2));
    expect(preview.right, closeTo(expandedCopy.right, 2));
    expect(expandedCopy.left, closeTo(20, 1));
    expect(expandedCopy.top - scrollBox.bottom, closeTo(12, 2));

    final tile = tester.widget<ExpansionTile>(tileFinder);
    expect(tile.childrenPadding, EdgeInsets.zero);
  });
}
