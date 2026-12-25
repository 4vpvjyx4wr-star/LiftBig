import 'package:flutter_test/flutter_test.dart';
import 'package:liftbig/catalog/liftbig_catalog.dart';
import 'package:liftbig/plans/pasted_plan.dart';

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

void main() {
  test('a two-day note keeps sets, weight, a weekday, and an unmatched name', () {
    final parsed = parsePastedPlan(
      '''
Push
Bench Press 3x5 @ 185
Rest 90s

Monday
Pull-Ups 4x6
Mystery Move 3 sets of 8
''',
      [
        _lift('bench-press', 'Bench Press'),
        _lift('pull-up', 'Pull-Up'),
      ],
    );

    expect(parsed, isNotNull);
    expect(parsed!.name, 'My Plan');
    expect(parsed.workouts, hasLength(2));
    expect(parsed.workouts.first.name, 'Push');
    final bench = parsed.workouts.first.exercises.single;
    expect(bench.lift?.id, 'bench-press');
    expect(bench.setCount, 3);
    expect(bench.targetReps, '5');
    expect(bench.targetWeight, '185');
    expect(parsed.workouts[1].name, 'Monday');
    expect(parsed.workouts[1].exercises.first.lift?.id, 'pull-up');
    expect(parsed.workouts[1].exercises.first.setCount, 4);
    expect(parsed.workouts[1].exercises.last.lift, isNull);
    expect(parsed.workouts[1].exercises.last.customName, 'Mystery Move');
    expect(parsed.workouts[1].exercises.last.targetReps, '8');
    expect(parsed.workouts.first.exercises.single.targetRestSeconds, 90);
  });

  test('a block, a superset, and a hold stay with the right workout', () {
    final parsed = parsePastedPlan(
      '''
Day 1: Upper
Bench Press
4 sets
8-12 reps
185 lb
Rest 2 min

Superset:
A1. Pull-Up 4x8
A2. Barbell Row 4x8 @ 135

Monday - Push
- Plank 3x45s
Wall Sit 3 x 30 sec
Dead Hang 3x1:00
''',
      [
        _lift('bench-press', 'Bench Press'),
        _lift('pull-up', 'Pull-Up'),
        _lift('barbell-row', 'Barbell Row'),
      ],
    );

    expect(parsed, isNotNull);
    expect(parsed!.workouts, hasLength(2));
    final upper = parsed.workouts.first;
    expect(upper.name, 'Day 1: Upper');
    final bench = upper.exercises.first;
    expect(bench.lift?.id, 'bench-press');
    expect(bench.setCount, 4);
    expect(bench.targetReps, '8-12');
    expect(bench.targetWeight, '185');
    expect(bench.targetRestSeconds, 120);
    expect(upper.exercises[1].lift?.id, 'pull-up');
    expect(upper.exercises[1].supersetGroupId, isNotNull);
    expect(upper.exercises[2].lift?.id, 'barbell-row');
    expect(upper.exercises[2].supersetGroupId, upper.exercises[1].supersetGroupId);
    expect(upper.exercises[1].supersetOrder, 1);
    expect(upper.exercises[2].supersetOrder, 2);

    final holds = parsed.workouts[1];
    expect(holds.name, 'Monday - Push');
    expect(holds.exercises.map((exercise) => exercise.customName).toList(), [
      'Plank',
      'Wall Sit',
      'Dead Hang',
    ]);
    expect(holds.exercises[0].holdSeconds, 45);
    expect(holds.exercises[0].setCount, 3);
    expect(holds.exercises[1].holdSeconds, 30);
    expect(holds.exercises[2].holdSeconds, 60);
  });

  test('a circuit, a giant set, a drop, and a pyramid keep their structure', () {
    final parsed = parsePastedPlan(
      '''
Giant set:
Bench Press 3x8 @ 185
Incline Press 3x10 @ 135
Fly 3x12 @ 25

Circuit:
Dragon Flags 5-8
Weighted Russian Twist 20 @ 20
RKC Plank 30-45 sec

Squat 5x5 @ 225
Drop to 185

Curl pyramid 12-6 @ 30
''',
      [
        _lift('bench-press', 'Bench Press'),
        _lift('squat', 'Squat'),
      ],
    );

    expect(parsed, isNotNull);
    final giant = parsed!.workouts.first.exercises;
    expect(giant[0].lift?.id, 'bench-press');
    expect(giant[0].supersetGroupId, isNotNull);
    expect(giant[1].supersetGroupId, giant[0].supersetGroupId);
    expect(giant[2].supersetGroupId, giant[0].supersetGroupId);
    expect(giant[2].supersetOrder, 3);

    final circuit = giant.sublist(3, 6);
    expect(circuit.every((exercise) => exercise.isCircuit), isTrue);
    expect(circuit[0].customName, 'Dragon Flags');
    expect(circuit[0].setCount, 3);
    expect(circuit[0].targetReps, '5-8');
    expect(circuit[1].targetReps, '20');
    expect(circuit[1].targetWeight, '20');
    expect(circuit[2].targetReps, '30-45 sec');

    final squat = giant[6];
    expect(squat.lift?.id, 'squat');
    expect(squat.prescribedSets, isNotNull);
    expect(squat.prescribedSets!.last.isDrop, isTrue);
    expect(squat.prescribedSets!.last.weight, '185');

    final curl = giant.last;
    expect(curl.customName, 'Curl');
    expect(curl.prescribedSets!.map((set) => set.reps).toList(), [
      '12',
      '10',
      '8',
      '6',
    ]);
    expect(curl.prescribedSets!.first.weight, '30');
  });

  final library = [
    _lift('bench-press', 'Bench Press'),
    _lift('barbell-row', 'Barbell Row'),
    _lift('pull-up', 'Pull-Up'),
    _lift('squat', 'Squat'),
  ];

  test('two letter pairs in one day stay two supersets', () {
    final parsed = parsePastedPlan(
      '''
Day: Upper
A1. Bench Press 3x8
A2. Barbell Row 3x8
A1. Pull-Up 3x6
A2. Curl 3x12
''',
      library,
    )!;
    final lifts = parsed.workouts.single.exercises;
    expect(parsed.workouts.single.name, 'Upper');
    expect(lifts[0].supersetGroupId, lifts[1].supersetGroupId);
    expect(lifts[2].supersetGroupId, lifts[3].supersetGroupId);
    expect(lifts[0].supersetGroupId, isNot(lifts[2].supersetGroupId));
    expect([for (final lift in lifts) lift.supersetOrder], [1, 2, 1, 2]);
    expect(lifts[0].supersetLabel, 'A');
    expect(lifts[2].supersetLabel, 'B');
  });

  test('the same pair on two days gets two group ids', () {
    final parsed = parsePastedPlan(
      '''
Day: Monday
A1. Bench Press 3x8
A2. Barbell Row 3x8

Day: Thursday
A1. Bench Press 3x8
A2. Barbell Row 3x8
''',
      library,
    )!;
    expect(parsed.workouts, hasLength(2));
    final first = parsed.workouts[0].exercises;
    final second = parsed.workouts[1].exercises;
    expect(first[0].supersetGroupId, first[1].supersetGroupId);
    expect(second[0].supersetGroupId, second[1].supersetGroupId);
    expect(first[0].supersetGroupId, isNot(second[0].supersetGroupId));
    expect(second[1].supersetOrder, 2);
  });

  test('a one-line superset header holds both lifts and then closes', () {
    final parsed = parsePastedPlan(
      'Superset: Bench Press 3x8 + Barbell Row 3x8\nSquat 5x5 @ 225',
      library,
    )!;
    final lifts = parsed.workouts.single.exercises;
    expect(lifts, hasLength(3));
    expect(lifts[0].lift?.id, 'bench-press');
    expect(lifts[1].lift?.id, 'barbell-row');
    expect(lifts[0].supersetGroupId, lifts[1].supersetGroupId);
    expect(lifts[2].supersetGroupId, isNull);
  });

  test('a superset header without a blank line does not swallow the next lift', () {
    final parsed = parsePastedPlan(
      'Superset:\nBench Press 3x8\nBarbell Row 3x8\nSquat 5x5',
      library,
    )!;
    final lifts = parsed.workouts.single.exercises;
    expect(lifts[1].supersetOrder, 2);
    expect(lifts[2].supersetGroupId, isNull);
  });

  test('a split name such as Heavy Chest and Back starts a workout', () {
    final parsed = parsePastedPlan(
      '''
Heavy Chest and Back
Bench Press 4x6 @ 185
Barbell Row 4x8 @ 135

Leg Day 2
Squat 5x5 @ 225
''',
      library,
    )!;
    expect(parsed.workouts.map((workout) => workout.name), [
      'Heavy Chest and Back',
      'Leg Day 2',
    ]);
    expect(parsed.workouts.first.exercises, hasLength(2));
  });

  test('multiple-workout mode reads a plain title at the top of a block', () {
    final parsed = parsePastedPlan(
      'Monster Monday\nBench Press 4x6\n\nThor Thursday\nSquat 5x5',
      library,
      mode: PasteMode.multipleWorkouts,
    )!;
    expect(parsed.workouts.map((workout) => workout.name), [
      'Monster Monday',
      'Thor Thursday',
    ]);
  });

  test('single-workout mode never splits and uses the title as the name', () {
    final parsed = parsePastedPlan(
      'Heavy Chest and Back\nBench Press 4x6\n\nDay 2\nBarbell Row 4x8',
      library,
      mode: PasteMode.singleWorkout,
    )!;
    expect(parsed.workouts, hasLength(1));
    expect(parsed.workouts.single.name, 'Heavy Chest and Back');
    expect(parsed.workouts.single.exercises, hasLength(2));
  });

  test('day title dashes and coaching lines become workout notes', () {
    final parsed = parsePastedPlan(
      '''
Day: Push - Keep rest short and push the last set hard
A1. Bench Press 3x8 @ 185
A2. Barbell Row 3x8 @ 135
''',
      library,
    )!;
    expect(parsed.workouts, hasLength(1));
    expect(parsed.workouts.single.name, 'Push');
    expect(
      parsed.workouts.single.notes,
      'Keep rest short and push the last set hard',
    );
    expect(parsed.workouts.single.exercises.map((e) => e.name), [
      'Bench Press',
      'Barbell Row',
    ]);
  });

  test('an unlabeled coaching line under a day is a note, not a new title', () {
    final parsed = parsePastedPlan(
      '''
Day: Push
Keep rest short and push the last set hard
A1. Bench Press 3x8
A2. Barbell Row 3x8
''',
      library,
    )!;
    expect(parsed.workouts, hasLength(1));
    expect(parsed.workouts.single.name, 'Push');
    expect(
      parsed.workouts.single.notes,
      contains('Keep rest short and push the last set hard'),
    );
    expect(parsed.workouts.single.exercises, hasLength(2));
  });

  test('and and slash pairs become two lifts in a superset', () {
    final andPair = parsePastedPlan(
      'Bench Press and Barbell Row 3x8 @ 135',
      library,
    )!;
    expect(andPair.workouts.single.exercises.map((e) => e.name), [
      'Bench Press',
      'Barbell Row',
    ]);
    expect(
      andPair.workouts.single.exercises[0].supersetGroupId,
      andPair.workouts.single.exercises[1].supersetGroupId,
    );

    final slash = parsePastedPlan(
      'Day: Push\nBench Press / Barbell Row 3x10',
      library,
    )!;
    expect(slash.workouts.single.exercises.map((e) => e.name), [
      'Bench Press',
      'Barbell Row',
    ]);

    final header = parsePastedPlan(
      'Superset: Bench Press and Barbell Row 3x8',
      library,
    )!;
    expect(header.workouts.single.exercises.map((e) => e.name), [
      'Bench Press',
      'Barbell Row',
    ]);
  });

  test('1a and 1b mark a numbered superset pair', () {
    final parsed = parsePastedPlan(
      '1a. Bench Press 3x8\n1b. Barbell Row 3x8',
      library,
    )!;
    final lifts = parsed.workouts.single.exercises;
    expect(lifts.map((e) => e.name), ['Bench Press', 'Barbell Row']);
    expect(lifts[0].supersetGroupId, lifts[1].supersetGroupId);
    expect(lifts[0].supersetOrder, 1);
    expect(lifts[1].supersetOrder, 2);
  });

  test('RPE, tempo, percentages, and Note lines become notes', () {
    final parsed = parsePastedPlan(
      '''
Day: Lower
Day note: Deload week
Squat 5x5 @ 225 RPE 8
Note: pause at the bottom
Bench Press 3x5 @ 75% (tempo 3-1-1)
''',
      library,
    )!;
    final workout = parsed.workouts.single;
    expect(workout.notes, 'Deload week');
    final squat = workout.exercises[0];
    expect(squat.lift?.id, 'squat');
    expect(squat.setCount, 5);
    expect(squat.targetWeight, '225');
    expect(squat.notes, 'RPE 8\npause at the bottom');
    final bench = workout.exercises[1];
    expect(bench.lift?.id, 'bench-press');
    expect(bench.targetReps, '5');
    expect(bench.notes, contains('75%'));
    expect(bench.notes, contains('tempo 3-1-1'));
  });

  test('per-set reps and weights keep every row', () {
    final parsed = parsePastedPlan(
      'Romanian Deadlift 12@135, 10@155, 8@175',
      library,
    )!;
    final rdl = parsed.workouts.single.exercises.single;
    expect(rdl.customName, 'Romanian Deadlift');
    expect(rdl.prescribedSets!.map((set) => '${set.reps}@${set.weight}'), [
      '12@135',
      '10@155',
      '8@175',
    ]);
  });

  test('Circuit: 4 rounds counts rounds instead of adding a lift', () {
    final parsed = parsePastedPlan(
      'Circuit: 4 rounds\nPlank 1x45s\nWalking Lunge 1x12',
      library,
    )!;
    final lifts = parsed.workouts.single.exercises;
    expect(lifts, hasLength(2));
    expect(lifts.every((lift) => lift.isCircuit), isTrue);
    expect(lifts.first.customName, 'Plank');
  });

  test('a drop without a weight is about 20% lighter', () {
    final parsed = parsePastedPlan('Squat 3x8 @ 200\nDrop', library)!;
    final squat = parsed.workouts.single.exercises.single;
    expect(squat.prescribedSets!.last.isDrop, isTrue);
    expect(squat.prescribedSets!.last.weight, '160');
  });

  test('the prompt explains LiftBig and follows the chosen options', () {
    final many = buildLiftBigPrompt();
    expect(many, contains('LiftBig is a strength-training app'));
    expect(many, contains('Day: <name>'));
    expect(many, contains('Note:'));
    expect(
      many,
      contains(
        'Write exactly one exercise on each physical line. Never join exercises with "+", "/", "&", "and", commas, or semicolons.',
      ),
    );
    expect(
      many,
      contains(
        'Superset, tri-set, or giant set: put every member on its own separate line, labeled A1., A2., A3., then B1., B2., etc. Never write an inline form such as "Superset: Bench Press + Barbell Row".',
      ),
    );
    final one = buildLiftBigPrompt(
      const PromptOptions(
        multipleWorkouts: false,
        keepNotes: false,
        keepWeights: false,
        source: PromptSource.image,
      ),
    );
    expect(one, contains('This is ONE workout'));
    expect(one, contains('Leave every weight off'));
    expect(one, contains('attached image'));
    expect(one, isNot(contains('Plan:')));
    final stored = const PromptOptions(units: PromptUnits.kg).toJson();
    expect(PromptOptions.fromJson(stored).units, PromptUnits.kg);
    expect(many, contains('Start every workout with a line "Day: <name>"'));
    expect(
      many,
      contains(
        'Day lines are the only thing that starts a new workout, so never write a workout name any other way.',
      ),
    );
    expect(
      one,
      contains('Write "Day: <name>" on the first line'),
    );
  });

  test('workout titles are days, not lifts', () {
    final parsed = parsePastedPlan(
      '''
Day: Heavy Chest and Back
Bench Press 4x6 @ 185
Barbell Row 4x8 @ 135

Day: Leg Day
Squat 5x5 @ 225
''',
      library,
    )!;
    expect(parsed.workouts, hasLength(2));
    expect(parsed.workouts[0].name, 'Heavy Chest and Back');
    expect(parsed.workouts[0].exercises.map((e) => e.name), [
      'Bench Press',
      'Barbell Row',
    ]);
    expect(
      parsed.workouts[0].exercises.any(
        (exercise) => exercise.name.contains('Heavy Chest'),
      ),
      isFalse,
    );
    expect(parsed.workouts[1].name, 'Leg Day');
    expect(parsed.workouts[1].exercises.single.lift?.id, 'squat');
  });

  test('inline Superset: Bench + Row becomes two grouped lifts', () {
    final parsed = parsePastedPlan(
      'Day: Push\nSuperset: Bench + Row\nSquat 5x5 @ 225',
      [
        ...library,
        _lift('bench', 'Bench'),
        _lift('row', 'Row'),
      ],
    )!;
    final lifts = parsed.workouts.single.exercises;
    expect(parsed.workouts.single.name, 'Push');
    expect(lifts.map((e) => e.name), ['Bench', 'Row', 'Squat']);
    expect(lifts[0].supersetGroupId, isNotNull);
    expect(lifts[0].supersetGroupId, lifts[1].supersetGroupId);
    expect(lifts[2].supersetGroupId, isNull);
    expect(lifts[0].supersetOrder, 1);
    expect(lifts[1].supersetOrder, 2);
  });

  test('two lettered pairs in one day stay two supersets', () {
    final parsed = parsePastedPlan(
      '''
Day: Upper
A1. Bench Press 3x8
A2. Barbell Row 3x8
B1. Pull-Up 3x6
B2. Curl 3x12
''',
      library,
    )!;
    final lifts = parsed.workouts.single.exercises;
    expect(lifts, hasLength(4));
    expect(lifts[0].supersetGroupId, lifts[1].supersetGroupId);
    expect(lifts[2].supersetGroupId, lifts[3].supersetGroupId);
    expect(lifts[0].supersetGroupId, isNot(lifts[2].supersetGroupId));
    expect([for (final lift in lifts) lift.supersetOrder], [1, 2, 1, 2]);
    expect(lifts[0].supersetLabel, 'A');
    expect(lifts[1].supersetLabel, 'A');
    expect(lifts[2].supersetLabel, 'B');
    expect(lifts[3].supersetLabel, 'B');
  });

  test('coaching lines under a day stay workout notes', () {
    final parsed = parsePastedPlan(
      '''
Day: Push
Keep rest short and push the last set hard
Focus on a controlled eccentric
Bench Press 3x8 @ 185
Barbell Row 3x8 @ 135
''',
      library,
    )!;
    expect(parsed.workouts, hasLength(1));
    expect(parsed.workouts.single.name, 'Push');
    expect(parsed.workouts.single.exercises.map((e) => e.name), [
      'Bench Press',
      'Barbell Row',
    ]);
    expect(
      parsed.workouts.single.notes,
      contains('Keep rest short and push the last set hard'),
    );
    expect(
      parsed.workouts.single.notes,
      contains('Focus on a controlled eccentric'),
    );
  });
}
