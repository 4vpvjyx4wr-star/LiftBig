import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:liftbig/catalog/liftbig_catalog.dart';
import 'package:liftbig/ui/lift_type_icon.dart';

LibraryLift _lift({
  String name = 'Sample',
  required String equipment,
  bool cardio = false,
  List<String> tags = const [],
  List<String> muscleGroups = const [],
  String? iconKey,
  String id = 'x',
  bool core = false,
}) {
  return LibraryLift(
    id: id,
    name: name,
    muscleGroups: muscleGroups,
    tags: tags,
    equipment: equipment,
    summary: '',
    instructions: const [],
    tips: const [],
    cues: const [],
    tutorialUrl: '',
    isCardio: cardio,
    repBasedCore: core,
    iconKey: iconKey,
  );
}

void main() {
  test('equipment and modality map to gym-related icons', () {
    expect(
      liftTypeIconKey(_lift(equipment: 'Bodyweight')),
      'bodyweight',
    );
    expect(
      liftTypeIcon(_lift(equipment: 'Bodyweight')),
      Icons.accessibility_new,
    );
    expect(
      liftTypeIconKey(_lift(equipment: 'Mat', tags: const ['Yoga'])),
      'yoga',
    );
    expect(
      liftTypeIcon(_lift(equipment: 'Mat', tags: const ['Yoga'])),
      Icons.self_improvement,
    );
    expect(
      liftTypeIconKey(_lift(equipment: 'Treadmill', cardio: true)),
      'cardio',
    );
    expect(
      liftTypeIcon(_lift(equipment: 'Treadmill', cardio: true)),
      Icons.directions_run,
    );
    expect(
      liftTypeIcon(_lift(equipment: 'Dumbbell')),
      Icons.fitness_center,
    );
    expect(
      liftTypeIconKey(_lift(name: 'Barbell Curl', equipment: 'Barbell')),
      'barbell',
    );
    expect(
      usesCustomLiftGlyph('barbell'),
      isTrue,
    );
    expect(
      liftTypeIcon(_lift(equipment: 'Machine')),
      Icons.settings,
    );
    expect(
      liftTypeIconKey(_lift(equipment: 'Cable')),
      'cable',
    );
    expect(usesCustomLiftGlyph('cable'), isTrue);
    expect(
      liftTypeIcon(
        _lift(name: 'Soccer Drill', equipment: 'Ball', tags: const ['Sport']),
      ),
      Icons.emoji_events,
    );

    final bannedCodes = {
      Icons.arrow_forward.codePoint,
      Icons.arrow_back.codePoint,
      Icons.arrow_upward.codePoint,
      Icons.arrow_downward.codePoint,
      Icons.airline_seat_legroom_extra.codePoint,
      Icons.radio_button_checked.codePoint,
      Icons.monitor_weight_outlined.codePoint,
    };
    for (final key in libraryIconKeys) {
      expect(
        bannedCodes.contains(libraryIconData(key).codePoint),
        isFalse,
        reason: key,
      );
    }
  });

  test('equipment beats movement inference for free-weight compounds', () {
    expect(
      liftTypeIconKey(_lift(name: 'Back Squat', equipment: 'Barbell')),
      'barbell',
    );
    expect(
      liftTypeIconKey(_lift(name: 'Romanian Deadlift', equipment: 'Barbell')),
      'barbell',
    );
    expect(
      liftTypeIconKey(_lift(name: 'Bench Press', equipment: 'Barbell')),
      'barbell',
    );
  });

  test('cardio equipment picks a specific modality icon', () {
    expect(
      liftTypeIcon(_lift(name: 'Assault Bike', equipment: 'Bike', cardio: true)),
      Icons.directions_bike,
    );
    expect(
      liftTypeIcon(
        _lift(name: 'Indoor Cycling', equipment: 'Stationary bike', cardio: true),
      ),
      Icons.directions_bike,
    );
    expect(
      liftTypeIcon(_lift(name: 'Row Erg', equipment: 'Rower', cardio: true)),
      Icons.rowing,
    );
    expect(
      liftTypeIcon(_lift(name: 'Swim', equipment: 'Pool', cardio: true)),
      Icons.pool,
    );
  });

  test('bicycle crunch stays bodyweight and ab wheel uses a wheel glyph', () {
    expect(
      liftTypeIconKey(
        _lift(name: 'Bicycle Crunch', equipment: 'Bodyweight'),
      ),
      'bodyweight',
    );
    expect(
      liftTypeIcon(_lift(name: 'Bicycle Crunch', equipment: 'Bodyweight')),
      Icons.accessibility_new,
    );
    expect(
      liftTypeIconKey(
        _lift(name: 'Ab Wheel Rollout', equipment: 'Ab wheel'),
      ),
      'core',
    );
    expect(
      liftTypeIcon(_lift(name: 'Ab Wheel Rollout', equipment: 'Ab wheel')),
      Icons.trip_origin,
    );
  });

  test('movement fallback stays gym-related without arrows', () {
    expect(
      liftTypeIconKey(_lift(name: 'Bodyweight Squat', equipment: '')),
      'squat',
    );
    expect(
      liftTypeIcon(
        _lift(name: 'Plank', equipment: '', muscleGroups: const ['core']),
      ),
      Icons.center_focus_strong,
    );
    expect(
      liftTypeIcon(_lift(name: "Farmer's Carry", equipment: '')),
      Icons.work_outline,
    );
  });

  test('custom lifts use the chosen icon or the custom default', () {
    expect(
      liftTypeIcon(_lift(equipment: '', id: 'custom:1', iconKey: 'custom')),
      Icons.edit_note,
    );
    expect(
      liftTypeIcon(_lift(equipment: '', id: 'custom:2', iconKey: 'dumbbell')),
      Icons.fitness_center,
    );
  });
}
