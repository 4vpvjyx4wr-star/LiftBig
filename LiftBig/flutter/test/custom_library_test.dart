import 'package:flutter_test/flutter_test.dart';
import 'package:liftbig/catalog/custom_library.dart';
import 'package:liftbig/catalog/liftbig_catalog.dart';

LibraryLift _lift({
  required String id,
  required String name,
  String equipment = 'Barbell',
  List<String> muscles = const ['chest'],
  List<String> tags = const ['Compound'],
  bool cardio = false,
}) {
  return LibraryLift(
    id: id,
    name: name,
    muscleGroups: muscles,
    tags: tags,
    equipment: equipment,
    summary: '',
    instructions: const [],
    tips: const [],
    cues: const [],
    tutorialUrl: '',
    isCardio: cardio,
    repBasedCore: false,
  );
}

void main() {
  test('custom library ids are prefixed', () {
    expect(isCustomLibraryId('custom:abc'), isTrue);
    expect(isCustomLibraryId('bench-press'), isFalse);
    expect(newCustomLiftId(), startsWith(customLiftIdPrefix));
  });

  test('filters by equipment and tags', () {
    final lifts = [
      _lift(id: 'a', name: 'Bench', equipment: 'Barbell', tags: const ['Push']),
      _lift(
        id: 'b',
        name: 'Curl',
        equipment: 'Dumbbell',
        muscles: const ['biceps'],
        tags: const ['Isolation'],
      ),
      _lift(
        id: 'c',
        name: 'Run',
        equipment: 'Treadmill',
        muscles: const [],
        tags: const ['Cardio'],
        cardio: true,
      ),
    ];

    final filtered = applyLibraryFilters(
      lifts: lifts,
      muscle: 'all',
      equipmentFilters: {'Barbell'},
      tagFilters: {'Push'},
    );
    expect(filtered.map((lift) => lift.id), ['a']);

    final cardio = applyLibraryFilters(
      lifts: lifts,
      muscle: 'cardio',
      equipmentFilters: {},
      tagFilters: {},
    );
    expect(cardio.map((lift) => lift.id), ['c']);
  });

  test('sorts alphabetically, by equipment, and by recent use', () {
    final lifts = [
      _lift(id: '2', name: 'Squat', equipment: 'Barbell'),
      _lift(id: '1', name: 'Bench', equipment: 'Dumbbell'),
      _lift(id: '3', name: 'Row', equipment: 'Cable', muscles: const ['back']),
    ];

    expect(
      sortLibraryLifts(
        lifts: lifts,
        sort: LibrarySort.alphabetical,
      ).map((lift) => lift.name),
      ['Bench', 'Row', 'Squat'],
    );

    expect(
      sortLibraryLifts(
        lifts: lifts,
        sort: LibrarySort.equipment,
      ).map((lift) => lift.equipment),
      ['Barbell', 'Cable', 'Dumbbell'],
    );

    expect(
      sortLibraryLifts(
        lifts: lifts,
        sort: LibrarySort.recentlyUsed,
        lastUsedByIdOrName: {
          '1': '2026-01-01',
          '2': '2026-03-01',
          '3': '2026-02-01',
        },
      ).map((lift) => lift.id),
      ['2', '3', '1'],
    );
  });
}
