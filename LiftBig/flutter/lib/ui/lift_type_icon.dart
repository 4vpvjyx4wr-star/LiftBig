import 'package:flutter/material.dart';

import '../catalog/custom_library.dart';
import '../catalog/liftbig_catalog.dart';
import '../plans/workout_shuffle.dart';

/// Stable keys users can pick for custom lifts.
const libraryIconKeys = <String>[
  'bodyweight',
  'yoga',
  'cardio',
  'dumbbell',
  'barbell',
  'machine',
  'sport',
  'custom',
];

String libraryIconLabel(String key) {
  return switch (key) {
    'bodyweight' => 'Bodyweight',
    'yoga' => 'Yoga / stretch',
    'cardio' => 'Cardio',
    'dumbbell' => 'Dumbbell',
    'barbell' => 'Barbell',
    'machine' => 'Machine',
    'sport' => 'Sport',
    'custom' => 'Custom',
    _ => 'Custom',
  };
}

IconData libraryIconData(String? key) {
  return switch (key) {
    'bodyweight' => Icons.accessibility_new,
    'yoga' => Icons.self_improvement,
    'cardio' => Icons.favorite,
    'dumbbell' => Icons.fitness_center,
    'barbell' => Icons.sports_gymnastics,
    'machine' => Icons.precision_manufacturing,
    'sport' => Icons.emoji_events,
    'custom' => Icons.auto_awesome,
    _ => Icons.auto_awesome,
  };
}

/// Glyph from equipment / modality, or a custom lift's chosen icon.
IconData liftTypeIcon(LibraryLift lift) {
  final chosen = lift.iconKey?.trim();
  if (chosen != null && chosen.isNotEmpty) {
    return libraryIconData(chosen);
  }

  final tags = {for (final tag in lift.tags) tag.toLowerCase()};
  if (liftLooksLikeSport(lift) || tags.contains('sport')) {
    return libraryIconData('sport');
  }
  if (tags.contains('yoga') ||
      tags.contains('mobility') ||
      tags.contains('stretch') ||
      tags.contains('flexibility')) {
    return libraryIconData('yoga');
  }
  if (lift.isCardio || tags.contains('cardio') || tags.contains('conditioning')) {
    return libraryIconData('cardio');
  }

  switch (lift.equipment.toLowerCase()) {
    case 'bodyweight':
      return libraryIconData('bodyweight');
    case 'dumbbell':
    case 'dumbbells':
    case 'kettlebell':
      return libraryIconData('dumbbell');
    case 'barbell':
    case 'ez bar':
    case 'trap bar':
      return libraryIconData('barbell');
    case 'machine':
    case 'smith machine':
    case 'cable':
    case 'cables':
      return libraryIconData('machine');
    case 'mat':
    case 'foam roller':
      return libraryIconData('yoga');
    case 'treadmill':
    case 'bike':
    case 'rower':
    case 'elliptical':
    case 'stair climber':
    case 'stationary bike':
    case 'jump rope':
      return libraryIconData('cardio');
    default:
      if (isCustomLibraryId(lift.id)) return libraryIconData('custom');
      if (lift.equipment.toLowerCase().contains('dumbbell')) {
        return libraryIconData('dumbbell');
      }
      if (lift.equipment.toLowerCase().contains('barbell')) {
        return libraryIconData('barbell');
      }
      if (lift.equipment.toLowerCase().contains('machine') ||
          lift.equipment.toLowerCase().contains('cable')) {
        return libraryIconData('machine');
      }
      return Icons.fitness_center;
  }
}
