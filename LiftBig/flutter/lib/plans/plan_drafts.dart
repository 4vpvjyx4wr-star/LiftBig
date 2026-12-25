import 'dart:convert';

import '../catalog/liftbig_catalog.dart';
import 'custom_plans.dart';
import 'pasted_plan.dart';

/// Unsaved paste text for one paste sheet.
class PasteDraft {
  const PasteDraft({required this.text, required this.mode});

  final String text;
  final PasteMode mode;

  bool get isEmpty => text.trim().isEmpty;

  String encode() => jsonEncode({'text': text, 'mode': mode.name});

  static PasteDraft? decode(String? raw) {
    if (raw == null || raw.trim().isEmpty) return null;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return null;
      final map = Map<String, Object?>.from(decoded);
      final text = map['text'] as String? ?? '';
      if (text.trim().isEmpty) return null;
      return PasteDraft(
        text: text,
        mode: pasteModeFromName(map['mode'] as String?),
      );
    } catch (_) {
      return null;
    }
  }
}

PasteMode pasteModeFromName(String? name) {
  for (final mode in PasteMode.values) {
    if (mode.name == name) return mode;
  }
  return PasteMode.auto;
}

/// Unsaved plan-builder contents.
class PlanBuilderDraft {
  const PlanBuilderDraft({
    this.replacePlanId,
    required this.name,
    required this.workouts,
  });

  final String? replacePlanId;
  final String name;
  final List<PlanBuilderDraftWorkout> workouts;

  bool matches(String? planId) => (replacePlanId ?? '') == (planId ?? '');

  bool get isEmpty {
    if (name.trim().isNotEmpty) return false;
    if (workouts.length > 1) return false;
    if (workouts.isEmpty) return true;
    final workout = workouts.single;
    final workoutName = workout.name.trim();
    if (workoutName.isNotEmpty && workoutName != 'Workout') return false;
    if (workout.notes.trim().isNotEmpty) return false;
    return workout.exercises.isEmpty;
  }

  String encode() => jsonEncode({
    'replacePlanId': replacePlanId,
    'name': name,
    'workouts': [for (final workout in workouts) workout.toJson()],
  });

  static PlanBuilderDraft? decode(String? raw) {
    if (raw == null || raw.trim().isEmpty) return null;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return null;
      final map = Map<String, Object?>.from(decoded);
      final workouts = <PlanBuilderDraftWorkout>[];
      for (final item in map['workouts'] as List? ?? const []) {
        if (item is Map) {
          workouts.add(
            PlanBuilderDraftWorkout.fromJson(Map<String, Object?>.from(item)),
          );
        }
      }
      final draft = PlanBuilderDraft(
        replacePlanId: _blankToNull(map['replacePlanId'] as String?),
        name: map['name'] as String? ?? '',
        workouts: workouts,
      );
      return draft.isEmpty ? null : draft;
    } catch (_) {
      return null;
    }
  }
}

class PlanBuilderDraftWorkout {
  const PlanBuilderDraftWorkout({
    required this.name,
    required this.notes,
    required this.collapsed,
    required this.showNotes,
    required this.exercises,
  });

  final String name;
  final String notes;
  final bool collapsed;
  final bool showNotes;
  final List<PlanBuilderDraftExercise> exercises;

  Map<String, Object?> toJson() => {
    'name': name,
    'notes': notes,
    'collapsed': collapsed,
    'showNotes': showNotes,
    'exercises': [for (final exercise in exercises) exercise.toJson()],
  };

  factory PlanBuilderDraftWorkout.fromJson(Map<String, Object?> json) {
    final exercises = <PlanBuilderDraftExercise>[];
    for (final item in json['exercises'] as List? ?? const []) {
      if (item is Map) {
        exercises.add(
          PlanBuilderDraftExercise.fromJson(Map<String, Object?>.from(item)),
        );
      }
    }
    return PlanBuilderDraftWorkout(
      name: json['name'] as String? ?? 'Workout',
      notes: json['notes'] as String? ?? '',
      collapsed: json['collapsed'] == true,
      showNotes: json['showNotes'] == true,
      exercises: exercises,
    );
  }
}

class PlanBuilderDraftExercise {
  const PlanBuilderDraftExercise({
    this.libraryId,
    this.customName = '',
    required this.sets,
    required this.reps,
    required this.weight,
    this.supersetGroupId,
    this.supersetLabel,
    this.supersetOrder,
    this.targetRestSeconds,
    this.holdSeconds,
    this.isCircuit = false,
    this.notes = '',
    this.prescribedSets,
  });

  final String? libraryId;
  final String customName;
  final String sets;
  final String reps;
  final String weight;
  final String? supersetGroupId;
  final String? supersetLabel;
  final int? supersetOrder;
  final int? targetRestSeconds;
  final int? holdSeconds;
  final bool isCircuit;
  final String notes;
  final List<BuiltPlanSet>? prescribedSets;

  Map<String, Object?> toJson() => {
    'libraryId': libraryId,
    'customName': customName,
    'sets': sets,
    'reps': reps,
    'weight': weight,
    'supersetGroupId': supersetGroupId,
    'supersetLabel': supersetLabel,
    'supersetOrder': supersetOrder,
    'targetRestSeconds': targetRestSeconds,
    'holdSeconds': holdSeconds,
    'isCircuit': isCircuit,
    'notes': notes,
    if (prescribedSets != null)
      'prescribedSets': [
        for (final set in prescribedSets!)
          {
            'reps': set.reps,
            'weight': set.weight,
            'isDrop': set.isDrop,
            'holdSeconds': set.holdSeconds,
          },
      ],
  };

  factory PlanBuilderDraftExercise.fromJson(Map<String, Object?> json) {
    List<BuiltPlanSet>? prescribed;
    final rawSets = json['prescribedSets'];
    if (rawSets is List) {
      prescribed = [
        for (final item in rawSets)
          if (item is Map)
            BuiltPlanSet(
              reps: '${item['reps'] ?? ''}',
              weight: '${item['weight'] ?? ''}',
              isDrop: item['isDrop'] == true,
              holdSeconds: _asInt(item['holdSeconds']),
            ),
      ];
    }
    return PlanBuilderDraftExercise(
      libraryId: _blankToNull(json['libraryId'] as String?),
      customName: json['customName'] as String? ?? '',
      sets: '${json['sets'] ?? defaultBuiltSetCount}',
      reps: '${json['reps'] ?? defaultBuiltReps}',
      weight: '${json['weight'] ?? ''}',
      supersetGroupId: _blankToNull(json['supersetGroupId'] as String?),
      supersetLabel: _blankToNull(json['supersetLabel'] as String?),
      supersetOrder: _asInt(json['supersetOrder']),
      targetRestSeconds: _asInt(json['targetRestSeconds']),
      holdSeconds: _asInt(json['holdSeconds']),
      isCircuit: json['isCircuit'] == true,
      notes: json['notes'] as String? ?? '',
      prescribedSets: prescribed,
    );
  }

  LibraryLift? liftIn(List<LibraryLift> lifts) {
    final id = libraryId;
    if (id == null) return null;
    for (final lift in lifts) {
      if (lift.id == id) return lift;
    }
    return null;
  }
}

String? _blankToNull(String? value) {
  final trimmed = value?.trim() ?? '';
  return trimmed.isEmpty ? null : trimmed;
}

int? _asInt(Object? value) {
  if (value is int) return value;
  if (value is num) return value.toInt();
  if (value is String) return int.tryParse(value);
  return null;
}
