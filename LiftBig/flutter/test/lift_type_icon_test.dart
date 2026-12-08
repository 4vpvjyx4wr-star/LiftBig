import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:liftbig/catalog/liftbig_catalog.dart';
import 'package:liftbig/ui/lift_type_icon.dart';

LibraryLift _lift({
  required String equipment,
  bool cardio = false,
  List<String> tags = const [],
  String? iconKey,
  String id = 'x',
}) {
  return LibraryLift(
    id: id,
    name: 'Sample',
    muscleGroups: const [],
    tags: tags,
    equipment: equipment,
    summary: '',
    instructions: const [],
    tips: const [],
    cues: const [],
    tutorialUrl: '',
    isCardio: cardio,
    repBasedCore: false,
    iconKey: iconKey,
  );
}

void main() {
  test('equipment and modality map to the expected icons', () {
    expect(liftTypeIcon(_lift(equipment: 'Bodyweight')), Icons.accessibility_new);
    expect(
      liftTypeIcon(_lift(equipment: 'Mat', tags: const ['Yoga'])),
      Icons.self_improvement,
    );
    expect(liftTypeIcon(_lift(equipment: 'Treadmill', cardio: true)), Icons.favorite);
    expect(liftTypeIcon(_lift(equipment: 'Dumbbell')), Icons.fitness_center);
    expect(liftTypeIcon(_lift(equipment: 'Barbell')), Icons.sports_gymnastics);
    expect(
      liftTypeIcon(_lift(equipment: 'Machine')),
      Icons.precision_manufacturing,
    );
    expect(
      liftTypeIcon(_lift(equipment: 'Pool', tags: const ['Sport'], cardio: true)),
      Icons.emoji_events,
    );
  });

  test('custom lifts use the chosen icon or the custom default', () {
    expect(
      liftTypeIcon(_lift(equipment: '', id: 'custom:1', iconKey: 'custom')),
      Icons.auto_awesome,
    );
    expect(
      liftTypeIcon(_lift(equipment: '', id: 'custom:2', iconKey: 'dumbbell')),
      Icons.fitness_center,
    );
  });
}
