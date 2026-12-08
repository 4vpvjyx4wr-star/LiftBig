import 'dart:convert';

import '../catalog/liftbig_catalog.dart';
import '../journal/journal_repository.dart';
import '../model/journal_day.dart';

/// User-owned plans from local `templates_json` settings and journal plan names.
Future<List<PremadePlan>> loadCustomPlans({
  required JournalRepository journal,
  required LiftBigCatalog catalog,
}) async {
  final settings = await journal.localCloudSettings();
  final fromTemplates = parseCustomPlansFromTemplatesJson(
    settings?.templatesJson,
    catalog,
  );
  final catalogPlanNames = {
    for (final plan in catalog.plans) plan.name.toLowerCase(),
  };
  final seen = {for (final plan in fromTemplates) plan.name.toLowerCase()};

  final journalNames = await journal.distinctLoggedPlanNames();
  final merged = [...fromTemplates];
  for (final name in journalNames) {
    final key = name.toLowerCase();
    if (catalogPlanNames.contains(key) || seen.contains(key)) continue;
    seen.add(key);
    merged.add(
      PremadePlan(
        id: 'journal:$key',
        name: name,
        purpose: 'Seen on your calendar',
        workouts: const [],
      ),
    );
  }
  merged.sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
  return merged;
}

/// Favorites keep their relative order and sit above every other plan.
List<PremadePlan> plansWithFavoritesFirst(
  List<PremadePlan> plans,
  Set<String> favoriteIds,
) {
  if (favoriteIds.isEmpty || plans.length < 2) return plans;
  final favorites = <PremadePlan>[];
  final others = <PremadePlan>[];
  for (final plan in plans) {
    if (favoriteIds.contains(plan.id)) {
      favorites.add(plan);
    } else {
      others.add(plan);
    }
  }
  if (favorites.isEmpty) return plans;
  return [...favorites, ...others];
}

List<PremadePlan> parseCustomPlansFromTemplatesJson(
  String? raw,
  LiftBigCatalog catalog,
) {
  if (raw == null || raw.trim().isEmpty) return const [];

  final catalogFolderIds = catalog.plans.map((plan) => plan.id).toSet();
  final catalogWorkoutIds = {
    for (final workout in catalog.starterWorkouts) workout.id,
    for (final plan in catalog.plans)
      for (final workout in plan.workouts) workout.id,
  };

  try {
    final decoded = jsonDecode(raw);
    final templates = <Map<String, Object?>>[];
    final folders = <Map<String, Object?>>[];

    if (decoded is List) {
      for (final item in decoded) {
        if (item is Map) {
          templates.add(Map<String, Object?>.from(item));
        }
      }
    } else if (decoded is Map) {
      final map = Map<String, Object?>.from(decoded);
      for (final item in (map['templates'] as List? ?? const [])) {
        if (item is Map) templates.add(Map<String, Object?>.from(item));
      }
      for (final item in (map['folders'] as List? ?? const [])) {
        if (item is Map) folders.add(Map<String, Object?>.from(item));
      }
    } else {
      return const [];
    }

    final workoutsByFolder = <String, List<CatalogWorkout>>{};
    final standalone = <CatalogWorkout>[];

    for (final map in templates) {
      final id = map['id'] as String? ?? '';
      if (id.isEmpty || catalogWorkoutIds.contains(id)) continue;
      final workout = _templateWorkout(map);
      final folderId = workout.folderId;
      if (folderId != null && folderId.isNotEmpty) {
        workoutsByFolder.putIfAbsent(folderId, () => []).add(workout);
      } else {
        standalone.add(workout);
      }
    }

    final plans = <PremadePlan>[];
    for (final map in folders) {
      final id = map['id'] as String? ?? '';
      if (id.isEmpty || catalogFolderIds.contains(id)) continue;
      final sessions = workoutsByFolder.remove(id);
      if (sessions == null || sessions.isEmpty) continue;
      plans.add(
        PremadePlan(
          id: id,
          name: map['name'] as String? ?? id,
          purpose: map['purpose'] as String? ?? '',
          workouts: sessions,
        ),
      );
    }

    for (final entry in workoutsByFolder.entries) {
      if (catalogFolderIds.contains(entry.key)) continue;
      plans.add(
        PremadePlan(
          id: entry.key,
          name: entry.key,
          purpose: '',
          workouts: entry.value,
        ),
      );
    }

    for (final workout in standalone) {
      plans.add(
        PremadePlan(
          id: workout.id,
          name: workout.name,
          purpose: workout.notes,
          workouts: [workout],
        ),
      );
    }

    plans.sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
    return plans;
  } catch (_) {
    return const [];
  }
}

CatalogWorkout _templateWorkout(Map<String, Object?> json) {
  final folder = json['folderId'];
  return CatalogWorkout(
    id: json['id'] as String? ?? '',
    name: json['name'] as String? ?? 'Workout',
    folderId: folder is String && folder.isNotEmpty ? folder : null,
    notes: json['notes'] as String? ?? '',
    lifts: [
      for (final item in (json['exercises'] as List? ?? const []))
        _templateLift(Map<String, Object?>.from(item as Map)),
    ],
  );
}

CatalogLift _templateLift(Map<String, Object?> json) {
  final libraryId = json['libraryId'];
  final setsRaw = json['sets'] as List? ?? const [];
  return CatalogLift(
    name: json['name'] as String? ?? 'Lift',
    libraryId: libraryId is String && libraryId.isNotEmpty ? libraryId : null,
    isCardio: json['isCardio'] == true,
    isCore: json['isCore'] == true,
    isCircuit: json['isCircuit'] == true,
    targetDuration: json['targetDuration'] as String?,
    supersetGroupId: _optionalPlanText(json['supersetGroupId']),
    supersetLabel: _optionalPlanText(json['supersetLabel']),
    supersetOrder: _optionalPlanInt(json['supersetOrder']),
    targetRestSeconds: _optionalPlanInt(json['targetRestSeconds']),
    holdSeconds: _optionalPlanInt(json['holdSeconds']),
    notes: _optionalPlanText(json['notes']),
    preferredSwapLibraryIds: _stringList(json['preferredSwapLibraryIds']),
    sets: [
      for (final item in setsRaw)
        _templateSet(Map<String, Object?>.from(item as Map)),
    ],
  );
}

String? _optionalPlanText(Object? raw) {
  if (raw is! String) return null;
  final trimmed = raw.trim();
  return trimmed.isEmpty ? null : trimmed;
}

List<String> _stringList(Object? raw) {
  if (raw is! List) return const [];
  return [
    for (final item in raw)
      if (item is String && item.trim().isNotEmpty) item,
  ];
}

int? _optionalPlanInt(Object? raw) {
  if (raw is int) return raw;
  if (raw is num) return raw.round();
  if (raw is String) return int.tryParse(raw.trim());
  return null;
}

CatalogSet _templateSet(Map<String, Object?> json) {
  final reps = json['targetReps'] ?? json['reps'];
  final weight = json['targetWeight'] ?? json['weight'];
  return CatalogSet(
    reps: reps is String ? reps : '${reps ?? ''}',
    weight: weight is String ? weight : '${weight ?? ''}',
    isDrop: json['isDrop'] == true,
  );
}

/// One programmed set. A pyramid or drop set needs its own reps and weight.
class BuiltPlanSet {
  const BuiltPlanSet({
    this.reps = '',
    this.weight = '',
    this.isDrop = false,
    this.holdSeconds,
  });

  final String reps;
  final String weight;
  final bool isDrop;
  final int? holdSeconds;
}

const defaultBuiltSetCount = 3;
const defaultBuiltReps = '8-12';

/// One exercise in a user-built plan, with the sets and target reps to write.
class BuiltPlanExercise {
  const BuiltPlanExercise({
    this.lift,
    this.customName,
    this.setCount = defaultBuiltSetCount,
    this.targetReps = defaultBuiltReps,
    this.targetWeight = '',
    this.supersetGroupId,
    this.supersetLabel,
    this.supersetOrder,
    this.targetRestSeconds,
    this.holdSeconds,
    this.isCircuit = false,
    this.prescribedSets,
    this.notes,
  });

  final LibraryLift? lift;
  final String? customName;
  final int setCount;
  final String targetReps;
  final String targetWeight;
  final String? supersetGroupId;
  final String? supersetLabel;
  final int? supersetOrder;
  final int? targetRestSeconds;
  final int? holdSeconds;
  final bool isCircuit;
  final List<BuiltPlanSet>? prescribedSets;

  /// Coaching notes for this lift, such as RPE or tempo.
  final String? notes;

  String get name {
    final written = customName?.trim() ?? '';
    if (lift == null) return written.isEmpty ? 'Lift' : written;
    return lift!.name;
  }

  BuiltPlanExercise copyWith({int? supersetOrder, bool clearSuperset = false}) {
    return BuiltPlanExercise(
      lift: lift,
      customName: customName,
      setCount: setCount,
      targetReps: targetReps,
      targetWeight: targetWeight,
      supersetGroupId: clearSuperset ? null : supersetGroupId,
      supersetLabel: clearSuperset ? null : supersetLabel,
      supersetOrder: clearSuperset ? null : (supersetOrder ?? this.supersetOrder),
      targetRestSeconds: targetRestSeconds,
      holdSeconds: holdSeconds,
      isCircuit: isCircuit,
      prescribedSets: prescribedSets,
      notes: notes,
    );
  }
}

class BuiltPlanWorkout {
  const BuiltPlanWorkout({
    required this.name,
    this.lifts = const [],
    this.exercises = const [],
    this.notes = '',
  });

  final String name;

  /// Coaching notes for the whole workout.
  final String notes;

  /// Lifts that use the default set count and target reps.
  /// Ignored when [exercises] is not empty.
  final List<LibraryLift> lifts;

  /// Exercises with their own set count and target reps.
  final List<BuiltPlanExercise> exercises;
}

List<BuiltPlanExercise> _prescribedExercises(BuiltPlanWorkout workout) {
  if (workout.exercises.isNotEmpty) return workout.exercises;
  return [
    for (final lift in workout.lifts) BuiltPlanExercise(lift: lift),
  ];
}

/// Turns a user-built / pasted workout into a catalog workout for day logging.
CatalogWorkout catalogWorkoutFromBuilt(
  BuiltPlanWorkout workout, {
  String id = 'built',
  String? planFolderId,
}) {
  return CatalogWorkout(
    id: id,
    name: workout.name.trim().isEmpty ? 'Workout' : workout.name.trim(),
    folderId: planFolderId,
    notes: workout.notes,
    lifts: [
      for (final exercise in _prescribedExercises(workout))
        CatalogLift(
          name: exercise.name,
          libraryId: exercise.lift?.id,
          isCardio: exercise.lift?.isCardio ?? false,
          isCore: exercise.lift?.isCore ?? false,
          isCircuit: exercise.isCircuit,
          targetDuration: exercise.holdSeconds != null && exercise.holdSeconds! > 0
              ? '${exercise.holdSeconds}'
              : null,
          holdSeconds: exercise.holdSeconds,
          targetRestSeconds: exercise.targetRestSeconds,
          supersetGroupId: exercise.supersetGroupId,
          supersetLabel: exercise.supersetLabel,
          supersetOrder: exercise.supersetOrder,
          notes: exercise.notes,
          sets: [
            if (exercise.prescribedSets != null)
              for (final set in exercise.prescribedSets!)
                CatalogSet(
                  reps: set.holdSeconds != null && set.holdSeconds! > 0
                      ? ''
                      : set.reps,
                  weight: set.weight,
                  isDrop: set.isDrop,
                )
            else
              for (var i = 0; i < _builtSetCount(exercise.setCount); i++)
                CatalogSet(
                  reps: exercise.holdSeconds != null && exercise.holdSeconds! > 0
                      ? ''
                      : _builtTargetReps(exercise.targetReps),
                  weight: exercise.targetWeight,
                ),
          ],
        ),
    ],
  );
}

int _builtSetCount(int count) {
  if (count < 1) return defaultBuiltSetCount;
  if (count > 30) return 30;
  return count;
}

String _builtTargetReps(String reps) {
  final trimmed = reps.trim();
  return trimmed.isEmpty ? defaultBuiltReps : trimmed;
}

BuiltPlanWorkout builtWorkoutFromCatalog(CatalogWorkout workout) {
  return BuiltPlanWorkout(
    name: workout.name,
    notes: workout.notes,
    exercises: [
      for (final lift in workout.lifts)
        BuiltPlanExercise(
          customName: lift.name,
          lift: lift.libraryId == null || lift.libraryId!.trim().isEmpty
              ? null
              : LibraryLift(
                  id: lift.libraryId!,
                  name: lift.name,
                  muscleGroups: const [],
                  tags: const [],
                  equipment: '',
                  summary: '',
                  instructions: const [],
                  tips: const [],
                  cues: const [],
                  tutorialUrl: '',
                  isCardio: lift.isCardio,
                  repBasedCore: lift.isCore,
                ),
          setCount: lift.sets.isEmpty ? defaultBuiltSetCount : lift.sets.length,
          targetReps: lift.sets.isEmpty
              ? defaultBuiltReps
              : lift.sets.first.reps,
          targetWeight: lift.sets.isEmpty ? '' : lift.sets.first.weight,
          notes: lift.notes,
          isCircuit: lift.isCircuit,
          holdSeconds: lift.holdSeconds,
          targetRestSeconds: lift.targetRestSeconds,
          supersetGroupId: lift.supersetGroupId,
          supersetLabel: lift.supersetLabel,
          supersetOrder: lift.supersetOrder,
          prescribedSets: [
            for (final set in lift.sets)
              BuiltPlanSet(
                reps: set.reps,
                weight: set.weight,
                isDrop: set.isDrop,
              ),
          ],
        ),
    ],
  );
}

/// Rebuilds a plan from journal days that share [planName].
PremadePlan? premadePlanFromJournalDays({
  required String planName,
  required List<JournalDay> days,
  String? planId,
}) {
  final name = planName.trim();
  if (name.isEmpty) return null;
  final matching = [
    for (final day in days)
      if (day.planName?.trim() == name &&
          !day.isRestDay &&
          day.exercises.isNotEmpty)
        day,
  ]..sort((a, b) => a.dateKey.compareTo(b.dateKey));
  if (matching.isEmpty) return null;

  final workouts = <CatalogWorkout>[];
  final seen = <String>{};
  for (final day in matching) {
    final workoutName = (day.workoutName?.trim().isNotEmpty == true)
        ? day.workoutName!.trim()
        : name;
    final key = '$workoutName|${day.exercises.map((e) => e.name).join(',')}';
    if (!seen.add(key)) continue;
    workouts.add(
      CatalogWorkout(
        id: 'journal-${day.dateKey}',
        name: workoutName,
        folderId: planId ?? 'journal:$name',
        notes: day.workoutNotes ?? '',
        lifts: [
          for (final exercise in [...day.exercises]
            ..sort((a, b) => a.sortOrder.compareTo(b.sortOrder)))
            CatalogLift(
              name: exercise.name,
              libraryId: exercise.libraryId,
              isCardio: exercise.isCardio,
              isCore: exercise.isCore,
              isCircuit: exercise.isCircuit,
              targetDuration: exercise.targetDuration,
              notes: exercise.notes,
              holdSeconds: int.tryParse(exercise.targetTimeSeconds ?? ''),
              targetRestSeconds: exercise.targetRestSeconds,
              preferredSwapLibraryIds: exercise.preferredSwapLibraryIds,
              supersetGroupId: exercise.supersetGroupId,
              supersetLabel: exercise.supersetLabel,
              supersetOrder: exercise.supersetOrder,
              sets: [
                for (final set in [...exercise.sets]
                  ..sort((a, b) => a.sortOrder.compareTo(b.sortOrder)))
                  CatalogSet(
                    reps: set.reps,
                    weight: set.weight,
                    isDrop: set.isDrop,
                  ),
              ],
            ),
        ],
      ),
    );
  }
  if (workouts.isEmpty) return null;
  return PremadePlan(
    id: planId ?? 'journal:${name.toLowerCase()}',
    name: name,
    purpose: 'Rebuilt from your calendar',
    workouts: workouts,
  );
}

/// Appends a user-built plan to the `templates_json` payload Custom Plans reads.
/// When [replacePlanId] is set, that saved plan is rewritten in place.
/// Returns null when [existing] is not empty and is not a JSON list or object.
String? appendBuiltPlanToTemplatesJson({
  required String? existing,
  required String planName,
  required List<BuiltPlanWorkout> workouts,
  required String Function() createId,
  String? replacePlanId,
}) {
  final name = planName.trim();
  if (name.isEmpty) return null;
  final sessions = <({String name, String notes, List<BuiltPlanExercise> exercises})>[];
  for (final workout in workouts) {
    final exercises = _prescribedExercises(workout);
    if (exercises.isEmpty) continue;
    final workoutName = workout.name.trim();
    sessions.add((
      name: workoutName.isEmpty ? 'Workout' : workoutName,
      notes: workout.notes.trim(),
      exercises: exercises,
    ));
  }
  if (sessions.isEmpty) return null;

  final decoded = _decodeTemplatesPayload(existing);
  if (decoded == null) return null;
  final templates = decoded.templates;
  final folders = decoded.folders;
  final replacing = replacePlanId?.trim();
  if (replacing != null && replacing.isNotEmpty) {
    templates.removeWhere((item) => _templateBelongsToPlan(item, replacing));
    folders.removeWhere((item) => _folderIsPlan(item, replacing));
  }
  final planId = (replacing == null || replacing.isEmpty) ? createId() : replacing;
  folders.add({
    'id': planId,
    'name': name,
    'purpose': 'Built by you',
  });
  for (var i = 0; i < sessions.length; i++) {
    final session = sessions[i];
    templates.add({
      'id': createId(),
      'name': session.name,
      'folderId': planId,
      'notes': session.notes,
      'exercises': [
        for (final exercise in session.exercises) _builtExerciseJson(exercise),
      ],
    });
  }
  return jsonEncode({'templates': templates, 'folders': folders});
}

Map<String, Object?> _builtExerciseJson(BuiltPlanExercise exercise) {
  final group = exercise.supersetGroupId?.trim();
  return {
    'name': exercise.name,
    'libraryId': exercise.lift?.id,
    'isCardio': exercise.lift?.isCardio ?? false,
    'isCore': exercise.lift?.isCore ?? false,
    'isCircuit': exercise.isCircuit,
    if (exercise.notes?.trim().isNotEmpty == true) 'notes': exercise.notes!.trim(),
    if (group != null && group.isNotEmpty) 'supersetGroupId': group,
    if (exercise.supersetLabel?.trim().isNotEmpty == true)
      'supersetLabel': exercise.supersetLabel!.trim(),
    if (exercise.supersetOrder != null) 'supersetOrder': exercise.supersetOrder,
    if (exercise.targetRestSeconds != null && exercise.targetRestSeconds! > 0)
      'targetRestSeconds': exercise.targetRestSeconds,
    if (exercise.holdSeconds != null && exercise.holdSeconds! > 0)
      'holdSeconds': exercise.holdSeconds,
    'sets': [
      if (exercise.prescribedSets != null)
        for (final set in exercise.prescribedSets!)
          {
            'targetReps': set.holdSeconds != null && set.holdSeconds! > 0
                ? ''
                : set.reps.trim(),
            'targetWeight': set.weight.trim(),
            if (set.isDrop) 'isDrop': true,
            if (set.holdSeconds != null && set.holdSeconds! > 0)
              'durationSeconds': '${set.holdSeconds}',
          }
      else
        for (var set = 0; set < _builtSetCount(exercise.setCount); set++)
          {
            'targetReps': exercise.holdSeconds != null && exercise.holdSeconds! > 0
                ? ''
                : _builtTargetReps(exercise.targetReps),
            'targetWeight': exercise.targetWeight.trim(),
            if (exercise.holdSeconds != null && exercise.holdSeconds! > 0)
              'durationSeconds': '${exercise.holdSeconds}',
          },
    ],
  };
}

bool _templateBelongsToPlan(Object? item, String planId) {
  if (item is! Map) return false;
  final map = Map<String, Object?>.from(item);
  return map['id'] == planId || map['folderId'] == planId;
}

bool _folderIsPlan(Object? item, String planId) {
  if (item is! Map) return false;
  return Map<String, Object?>.from(item)['id'] == planId;
}

({List<Object?> templates, List<Object?> folders})? _decodeTemplatesPayload(String? existing) {
  if (existing == null || existing.trim().isEmpty) {
    return (templates: <Object?>[], folders: <Object?>[]);
  }
  try {
    final decoded = jsonDecode(existing);
    if (decoded is List) {
      return (templates: List<Object?>.from(decoded), folders: <Object?>[]);
    }
    if (decoded is Map) {
      final map = Map<String, Object?>.from(decoded);
      final templates = map['templates'];
      final folders = map['folders'];
      return (
        templates: templates is List ? List<Object?>.from(templates) : <Object?>[],
        folders: folders is List ? List<Object?>.from(folders) : <Object?>[],
      );
    }
  } catch (_) {
    return null;
  }
  return null;
}

bool planMatchesSearch(PremadePlan plan, LiftBigCatalog catalog, String query) {
  final q = query.trim().toLowerCase();
  if (q.isEmpty) return true;
  if (plan.name.toLowerCase().contains(q)) return true;
  if (plan.purpose.toLowerCase().contains(q)) return true;
  for (final workout in plan.workouts) {
    if (workout.name.toLowerCase().contains(q)) return true;
    if (workout.notes.toLowerCase().contains(q)) return true;
    for (final lift in workout.lifts) {
      if (lift.name.toLowerCase().contains(q)) return true;
      final libraryId = lift.libraryId;
      if (libraryId == null) continue;
      final library = catalog.liftById(libraryId);
      if (library == null) continue;
      for (final group in library.muscleGroups) {
        if (group.toLowerCase().contains(q)) return true;
        final label = muscleGroupLabels[group];
        if (label != null && label.toLowerCase().contains(q)) return true;
      }
      for (final tag in library.tags) {
        if (tag.toLowerCase().contains(q)) return true;
      }
    }
  }
  return false;
}
