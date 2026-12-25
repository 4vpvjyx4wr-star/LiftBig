import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:liftbig/catalog/liftbig_catalog.dart';
import 'package:liftbig/data/app_database.dart';
import 'package:liftbig/journal/journal_repository.dart';
import 'package:liftbig/plans/pasted_plan.dart';
import 'package:liftbig/plans/plan_drafts.dart';
import 'package:liftbig/theme.dart';
import 'package:liftbig/ui/build_plan_sheet.dart';
import 'package:liftbig/ui/liftbig_sheet.dart';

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

Future<void> _pumpHost(
  WidgetTester tester, {
  required JournalRepository journal,
  required VoidCallback onOpen,
}) async {
  tester.view.physicalSize = const Size(400, 900);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(
    MaterialApp(
      theme: buildLiftBigTheme(),
      home: Scaffold(
        body: Builder(
          builder: (context) {
            return TextButton(onPressed: onOpen, child: const Text('Open'));
          },
        ),
      ),
    ),
  );
}

void main() {
  test('paste and builder drafts round-trip through JSON', () {
    const paste = PasteDraft(
      text: 'Day: Push\nBench Press 3x8 @ 185',
      mode: PasteMode.multipleWorkouts,
    );
    final restoredPaste = PasteDraft.decode(paste.encode());
    expect(restoredPaste, isNotNull);
    expect(restoredPaste!.text, paste.text);
    expect(restoredPaste.mode, PasteMode.multipleWorkouts);
    expect(parsePastedPlan('Rest 90s', const []), isNull);

    final builder = PlanBuilderDraft(
      name: 'Hotel week',
      workouts: [
        PlanBuilderDraftWorkout(
          name: 'Push',
          notes: '',
          collapsed: false,
          showNotes: false,
          exercises: [
            PlanBuilderDraftExercise(
              libraryId: 'bench-press',
              sets: '3',
              reps: '8',
              weight: '185',
            ),
          ],
        ),
      ],
    );
    final restoredBuilder = PlanBuilderDraft.decode(builder.encode());
    expect(restoredBuilder, isNotNull);
    expect(restoredBuilder!.name, 'Hotel week');
    expect(restoredBuilder.workouts.single.exercises.single.weight, '185');
    expect(
      PlanBuilderDraft.decode(
        const PlanBuilderDraft(name: '', workouts: []).encode(),
      ),
      isNull,
    );
  });

  testWidgets('a 48px pull does not dismiss the paste sheet', (tester) async {
    final journal = await _journal();
    addTearDown(journal.db.close);
    final catalog = _catalog();

    await _pumpHost(tester, journal: journal, onOpen: () {});
    await tester.pumpWidget(
      MaterialApp(
        theme: buildLiftBigTheme(),
        home: Scaffold(
          body: Builder(
            builder: (context) {
              return TextButton(
                onPressed: () => showPastePlanSheet(
                  context,
                  catalog: catalog,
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
    expect(find.text('Paste a plan'), findsOneWidget);

    await tester.tapAt(const Offset(20, 8));
    await tester.pumpAndSettle();
    expect(find.text('Paste a plan'), findsOneWidget);

    await tester.drag(find.byType(SingleChildScrollView), const Offset(0, 64));
    await tester.pumpAndSettle();
    expect(find.text('Paste a plan'), findsOneWidget);

    await tester.drag(find.text('Paste a plan'), const Offset(0, 80));
    await tester.pumpAndSettle();
    expect(find.text('Paste a plan'), findsOneWidget);
  });

  testWidgets(
    'paste draft restores after the sheet is closed without discarding',
    (tester) async {
      final journal = await _journal();
      addTearDown(journal.db.close);
      await journal.setLocalDraftJson(
        SettingKeys.pastePlanDraft,
        const PasteDraft(
          text: 'Bench Press 3x8 @ 185',
          mode: PasteMode.auto,
        ).encode(),
      );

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
      expect(find.text('Bench Press 3x8 @ 185'), findsOneWidget);
    },
  );

  testWidgets('closing a non-empty paste asks before discarding', (
    tester,
  ) async {
    final journal = await _journal();
    addTearDown(journal.db.close);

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
    await tester.enterText(find.byType(TextField), 'Bench Press 3x8 @ 185');
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Close'));
    await tester.pumpAndSettle();
    expect(find.text('Discard this paste?'), findsOneWidget);

    await tester.tap(find.text('Keep editing'));
    await tester.pumpAndSettle();
    expect(find.text('Paste a plan'), findsOneWidget);
    expect(find.text('Bench Press 3x8 @ 185'), findsOneWidget);

    await tester.tap(find.byTooltip('Close'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Discard'));
    await tester.pumpAndSettle();
    expect(find.text('Paste a plan'), findsNothing);
    expect(
      PasteDraft.decode(
        await journal.localDraftJson(SettingKeys.pastePlanDraft),
      ),
      isNull,
    );
  });

  testWidgets('a failed parse reopens the same paste text', (tester) async {
    final journal = await _journal();
    addTearDown(journal.db.close);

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
    await tester.enterText(find.byType(TextField), 'Rest 90s');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Read plan'));
    await tester.pumpAndSettle();

    expect(find.text('No exercises were found in that text.'), findsOneWidget);
    expect(find.text('Paste a plan'), findsOneWidget);
    expect(find.text('Rest 90s'), findsOneWidget);
  });

  testWidgets('builder draft restores and a short pull does not close it', (
    tester,
  ) async {
    final journal = await _journal();
    addTearDown(journal.db.close);
    await journal.setLocalDraftJson(
      SettingKeys.planBuilderDraft,
      PlanBuilderDraft(
        name: 'Saved scratch',
        workouts: [
          PlanBuilderDraftWorkout(
            name: 'Push',
            notes: '',
            collapsed: false,
            showNotes: false,
            exercises: [
              PlanBuilderDraftExercise(
                libraryId: 'bench-press',
                sets: '3',
                reps: '8',
                weight: '185',
              ),
            ],
          ),
        ],
      ).encode(),
    );

    await tester.pumpWidget(
      MaterialApp(
        theme: buildLiftBigTheme(),
        home: Scaffold(
          body: Builder(
            builder: (context) {
              return TextButton(
                onPressed: () => showBuildPlanSheet(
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
    expect(find.text('Build Your Own Plan'), findsOneWidget);
    expect(find.text('Saved scratch'), findsOneWidget);
    expect(find.text('Bench Press'), findsOneWidget);

    await tester.drag(find.byType(ListView), const Offset(0, 64));
    await tester.pumpAndSettle();
    expect(find.text('Build Your Own Plan'), findsOneWidget);

    await tester.tap(find.byTooltip('Close'));
    await tester.pumpAndSettle();
    expect(find.text('Discard this plan?'), findsOneWidget);
    await tester.tap(find.text('Keep editing'));
    await tester.pumpAndSettle();
    expect(find.text('Saved scratch'), findsOneWidget);
  });

  testWidgets('other sheets still close after a short pull-down', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: buildLiftBigTheme(),
        home: Scaffold(
          body: Builder(
            builder: (context) {
              return TextButton(
                onPressed: () => showLiftBigSheet<void>(
                  context,
                  builder: (context) => SizedBox(
                    height: 320,
                    child: ListView(
                      children: const [
                        SizedBox(height: 24),
                        Text('Plain sheet'),
                        SizedBox(height: 800),
                      ],
                    ),
                  ),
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
    expect(find.text('Plain sheet'), findsOneWidget);
    await tester.drag(find.byType(ListView), const Offset(0, 80));
    await tester.pumpAndSettle();
    expect(find.text('Plain sheet'), findsNothing);
  });
}
