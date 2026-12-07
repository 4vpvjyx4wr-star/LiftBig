import 'package:flutter_test/flutter_test.dart';
import 'package:liftbig/catalog/lift_search.dart';
import 'package:liftbig/catalog/liftbig_catalog.dart';

LibraryLift _lift(
  String id,
  String name,
  List<String> groups,
  List<String> tags,
) {
  return LibraryLift(
    id: id,
    name: name,
    muscleGroups: groups,
    tags: tags,
    equipment: 'barbell',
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
  final catalog = [
    _lift('bench-press', 'Bench Press', ['chest', 'triceps'], ['push']),
    _lift('squat', 'Squat', ['quads'], ['legs']),
    _lift('deadlift', 'Deadlift', ['hamstrings', 'back'], ['pull']),
    _lift('overhead-press', 'Overhead Press', ['shoulders'], ['push']),
    _lift('barbell-row', 'Barbell Row', ['back'], ['pull']),
    _lift('incline-press', 'Incline Press', ['chest', 'triceps'], ['push']),
    _lift('fly', 'Dumbbell Fly', ['chest'], ['push']),
    _lift('extension', 'Triceps Extension', ['triceps'], ['push']),
    _lift('curl', 'Barbell Curl', ['biceps'], ['pull']),
    _lift('dip', 'Dip', ['chest', 'triceps'], ['push']),
    _lift('push-up', 'Push-Up', ['chest'], ['push']),
    _lift('close-grip', 'Close-Grip Bench Press', ['triceps', 'chest'], ['push']),
  ];

  test('an empty day offers the five common lifts', () {
    final names = relatedLiftsForDay(
      catalog: catalog,
      dayLifts: const [],
    ).map((lift) => lift.name);
    expect(names, [
      'Bench Press',
      'Squat',
      'Deadlift',
      'Overhead Press',
      'Barbell Row',
    ]);
  });

  test('a chest day offers other chest and triceps work', () {
    final names = relatedLiftsForDay(
      catalog: catalog,
      dayLifts: const [
        DayLiftHint(name: 'Bench Press', libraryId: 'bench-press'),
        DayLiftHint(name: 'Dumbbell Fly', libraryId: 'fly'),
      ],
      limit: 5,
    ).map((lift) => lift.name);
    expect(names, containsAll(['Incline Press', 'Triceps Extension']));
    expect(names, isNot(contains('Bench Press')));
    expect(names, isNot(contains('Dumbbell Fly')));
    expect(names, isNot(contains('Squat')));
  });

  test('a focused empty name lists the five and more related lifts', () {
    final names = relatedLiftsForDay(
      catalog: catalog,
      dayLifts: const [
        DayLiftHint(name: 'Bench Press', libraryId: 'bench-press'),
      ],
      limit: 25,
    ).map((lift) => lift.name).toList();
    expect(names.length, greaterThan(5));
    expect(names.take(5), isNot(contains('Bench Press')));
    expect(names, contains('Incline Press'));
  });
}
