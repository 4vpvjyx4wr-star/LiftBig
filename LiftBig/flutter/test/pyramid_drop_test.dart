import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:liftbig/catalog/liftbig_catalog.dart';
import 'package:liftbig/data/app_database.dart';
import 'package:liftbig/journal/journal_repository.dart';
import 'package:liftbig/journal/set_prescription.dart';
import 'package:liftbig/model/journal_day.dart';
import 'package:liftbig/ui/pyramid_sheet.dart';

void main() {
  test('repeated rep counts share one rung of weight', () {
    expect(
      pyramidWeights(
        reps: [10, 10, 8, 8, 6],
        baseWeight: '100',
        weightRises: true,
        step: 10,
      ),
      ['100', '100', '110', '110', '120'],
    );
  });

  test('the next pyramid builds from the highest-rep set, not the first row', () {
    final base = pyramidBaseWeight(
      const [
        (reps: '6', weight: '200'),
        (reps: '8', weight: '180'),
        (reps: '10', weight: '160'),
      ],
      fallback: '999',
    );
    expect(base, '160');
    expect(pyramidBaseWeight(null, fallback: '135'), '135');
  });

  test('a plan ladder lands on the goal and leaves the reps boxes empty', () {
    const lift = CatalogLift(
      name: 'Bench Press',
      libraryId: null,
      isCardio: false,
      isCore: false,
      isCircuit: false,
      targetDuration: null,
      sets: [
        CatalogSet(reps: '12', weight: '135'),
        CatalogSet(reps: '10', weight: '155'),
        CatalogSet(reps: '8', weight: '175'),
      ],
    );
    final logged = loggedPlanFromLift(lift);
    expect(logged.targetReps, '12, 10, 8');
    expect(logged.sets.map((set) => set.reps), ['', '', '']);
    expect(logged.sets.map((set) => set.weight), ['135', '155', '175']);
    expect(
      goalRepsForSet(targetReps: logged.targetReps, storedReps: '', workingIndex: 1),
      '10',
    );
  });

  test('a drop set starts about 20% lighter with empty reps', () async {
    expect(lighterDropWeight('135'), '110');
    expect(lighterDropWeight(''), '');
    final journal = JournalRepository(AppDatabase(NativeDatabase.memory()));
    addTearDown(journal.db.close);
    await journal.addExercise(
      dateKey: '2026-12-07',
      name: 'Squat',
      sets: const [JournalSet(id: '', sortOrder: 0, reps: '5', weight: '225')],
    );
    final day = await journal.getDay('2026-12-07');
    final drop = await journal.addSet(day!.exercises.single.id, isDrop: true);
    expect(drop.isDrop, isTrue);
    expect(drop.weight, '180');
    expect(drop.reps, '');
  });
}
