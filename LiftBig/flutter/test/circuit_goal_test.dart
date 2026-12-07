import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:liftbig/data/app_database.dart';
import 'package:liftbig/journal/journal_repository.dart';
import 'package:liftbig/model/journal_day.dart';

void main() {
  test('a circuit goal overwrites every round and a new round copies it', () async {
    final journal = JournalRepository(AppDatabase(NativeDatabase.memory()));
    addTearDown(journal.db.close);
    await journal.addExercise(
      dateKey: '2026-12-07',
      name: 'Dragon Flags',
      isCircuit: true,
      targetReps: '5-8',
      sets: [
        for (var index = 0; index < 3; index++)
          JournalSet(id: '', sortOrder: index, reps: '5-8', weight: '0'),
      ],
    );
    await journal.addExercise(
      dateKey: '2026-12-07',
      name: 'RKC Plank',
      isCircuit: true,
      targetReps: '30-45 sec',
      sets: [
        for (var index = 0; index < 3; index++)
          JournalSet(id: '', sortOrder: index, reps: '30-45 sec', weight: ''),
      ],
    );

    final before = await journal.getDay('2026-12-07');
    final flags = before!.exercises.first;
    await journal.updateExerciseGoal(
      exerciseId: flags.id,
      targetReps: '8-10',
      targetWeight: '25',
      setCount: 3,
      overwriteSets: true,
      writeTargetTime: true,
      targetTimeSeconds: '45',
    );
    await journal.addSet(flags.id);

    final day = await journal.getDay('2026-12-07');
    final updated = day!.exercises.first;
    expect(updated.targetReps, '8-10');
    expect(updated.targetWeight, '25');
    expect(updated.targetTimeSeconds, '45');
    expect(updated.sets, hasLength(4));
    expect(updated.sets.every((set) => set.reps == '8-10'), isTrue);
    expect(updated.sets.every((set) => set.weight == '25'), isTrue);
    expect(updated.sets.every((set) => set.durationSeconds == '45'), isTrue);
    expect(day.exercises.last.sets, hasLength(3));
  });

  test('a drop stays marked and a pyramid replaces the working sets', () async {
    final journal = JournalRepository(AppDatabase(NativeDatabase.memory()));
    addTearDown(journal.db.close);
    await journal.addExercise(
      dateKey: '2026-12-07',
      name: 'Squat',
      targetReps: '5',
      targetWeight: '225',
      sets: [
        for (var index = 0; index < 3; index++)
          const JournalSet(id: '', sortOrder: 0, reps: '', weight: '225'),
      ],
    );
    final created = await journal.getDay('2026-12-07');
    final id = created!.exercises.single.id;
    await journal.addSet(id, isDrop: true);
    await journal.replaceWorkingSets(
      exerciseId: id,
      targetReps: '12, 10, 8, 6',
      targetWeight: '135',
      sets: const [
        (reps: '12', weight: '135', isDrop: false),
        (reps: '10', weight: '155', isDrop: false),
        (reps: '8', weight: '175', isDrop: false),
        (reps: '6', weight: '195', isDrop: true),
      ],
    );

    final day = await journal.getDay('2026-12-07');
    final squat = day!.exercises.single;
    expect(squat.targetReps, '12, 10, 8, 6');
    expect(squat.sets.map((set) => set.reps).toList(), ['12', '10', '8', '6']);
    expect(squat.sets.last.isDrop, isTrue);
    expect(squat.sets.last.weight, '195');
  });
}
