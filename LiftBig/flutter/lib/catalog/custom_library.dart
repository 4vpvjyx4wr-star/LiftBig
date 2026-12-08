import 'dart:convert';

import '../ids.dart';
import 'liftbig_catalog.dart';

const customLiftIdPrefix = 'custom:';

bool isCustomLibraryId(String? id) =>
    id != null && id.startsWith(customLiftIdPrefix);

String newCustomLiftId() => '$customLiftIdPrefix${newId()}';

List<String> decodeStringListJson(String? raw) {
  if (raw == null || raw.trim().isEmpty) return const [];
  try {
    final decoded = jsonDecode(raw);
    if (decoded is! List) return const [];
    return [
      for (final item in decoded)
        if ('$item'.trim().isNotEmpty) '$item'.trim(),
    ];
  } catch (_) {
    return const [];
  }
}

String encodeStringListJson(List<String> values) => jsonEncode([
      for (final value in values)
        if (value.trim().isNotEmpty) value.trim(),
    ]);

/// Common Library filter tags shown in the filter sheet.
const libraryFilterTags = [
  'Compound',
  'Isolation',
  'Push',
  'Pull',
  'Legs',
  'Cardio',
  'Sport',
  'Conditioning',
  'Mobility',
  'Unilateral',
  'HIIT',
  'Plyometric',
  'Bodyweight',
];

enum LibrarySort { alphabetical, equipment, muscleGroup, recentlyUsed }

LibraryLift libraryLiftFromCustomRow({
  required String id,
  required String name,
  required List<String> muscleGroups,
  required List<String> tags,
  required String equipment,
  required String summary,
  required bool isCardio,
  String iconKey = 'custom',
  List<String> instructions = const [],
  List<String> tips = const [],
  List<String> cues = const [],
  String tutorialUrl = '',
}) {
  return LibraryLift(
    id: id,
    name: name,
    muscleGroups: muscleGroups,
    tags: tags,
    equipment: equipment,
    summary: summary,
    instructions: instructions,
    tips: tips,
    cues: cues,
    tutorialUrl: tutorialUrl,
    isCardio: isCardio,
    repBasedCore: false,
    iconKey: iconKey.trim().isEmpty ? 'custom' : iconKey.trim(),
  );
}

/// Splits coaching copy on blank lines or single newlines into trimmed lines.
List<String> coachingLinesFromText(String raw) {
  final trimmed = raw.trim();
  if (trimmed.isEmpty) return const [];
  return [
    for (final line in trimmed.split(RegExp(r'\r?\n')))
      if (line.trim().isNotEmpty) line.trim(),
  ];
}

String coachingTextFromLines(List<String> lines) => lines
    .map((line) => line.trim())
    .where((line) => line.isNotEmpty)
    .join('\n');

Map<String, Object?> customLiftToExportMap({
  required String id,
  required String name,
  required List<String> muscleGroups,
  required List<String> tags,
  required String equipment,
  required String summary,
  required bool isCardio,
  required String iconKey,
  required List<String> instructions,
  required List<String> tips,
  required List<String> cues,
  required String tutorialUrl,
  required String createdAt,
  required String updatedAt,
}) {
  return {
    'id': id,
    'name': name,
    'muscleGroups': muscleGroups,
    'tags': tags,
    'equipment': equipment,
    'summary': summary,
    'isCardio': isCardio,
    'iconKey': iconKey,
    'instructions': instructions,
    'tips': tips,
    'cues': cues,
    'tutorialUrl': tutorialUrl,
    'createdAt': createdAt,
    'updatedAt': updatedAt,
  };
}

List<LibraryLift> applyLibraryFilters({
  required List<LibraryLift> lifts,
  required String muscle,
  required Set<String> equipmentFilters,
  required Set<String> tagFilters,
}) {
  return [
    for (final lift in lifts)
      if (_passesMuscle(lift, muscle) &&
          _passesEquipment(lift, equipmentFilters) &&
          _passesTags(lift, tagFilters))
        lift,
  ];
}

bool _passesMuscle(LibraryLift lift, String muscle) {
  if (muscle == 'all') return true;
  if (muscle == 'cardio') return lift.isCardio;
  if (muscle == 'custom') return isCustomLibraryId(lift.id);
  return lift.muscleGroups.contains(muscle);
}

bool _passesEquipment(LibraryLift lift, Set<String> selected) {
  if (selected.isEmpty) return true;
  return selected.contains(lift.equipment);
}

bool _passesTags(LibraryLift lift, Set<String> selected) {
  if (selected.isEmpty) return true;
  final lower = {for (final tag in lift.tags) tag.toLowerCase()};
  if (selected.contains('Cardio') && lift.isCardio) return true;
  for (final tag in selected) {
    if (lower.contains(tag.toLowerCase())) return true;
  }
  return false;
}

List<LibraryLift> sortLibraryLifts({
  required List<LibraryLift> lifts,
  required LibrarySort sort,
  Map<String, String>? lastUsedByIdOrName,
}) {
  final sorted = [...lifts];
  int byName(LibraryLift a, LibraryLift b) =>
      a.name.toLowerCase().compareTo(b.name.toLowerCase());

  switch (sort) {
    case LibrarySort.alphabetical:
      sorted.sort(byName);
    case LibrarySort.equipment:
      sorted.sort((a, b) {
        final cmp = a.equipment.toLowerCase().compareTo(
          b.equipment.toLowerCase(),
        );
        return cmp != 0 ? cmp : byName(a, b);
      });
    case LibrarySort.muscleGroup:
      sorted.sort((a, b) {
        final left = a.muscleGroups.isEmpty ? '' : a.muscleGroups.first;
        final right = b.muscleGroups.isEmpty ? '' : b.muscleGroups.first;
        final cmp = left.compareTo(right);
        return cmp != 0 ? cmp : byName(a, b);
      });
    case LibrarySort.recentlyUsed:
      final recent = lastUsedByIdOrName ?? const {};
      sorted.sort((a, b) {
        final left = recent[a.id] ?? recent[a.name.toLowerCase()] ?? '';
        final right = recent[b.id] ?? recent[b.name.toLowerCase()] ?? '';
        final cmp = right.compareTo(left); // newest first
        return cmp != 0 ? cmp : byName(a, b);
      });
  }
  return sorted;
}
