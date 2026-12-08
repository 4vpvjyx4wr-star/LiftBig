import 'dart:convert';

import '../catalog/liftbig_catalog.dart';
import '../date_key.dart';
import '../ids.dart';
import '../journal/journal_repository.dart';
import '../model/journal_day.dart';

/// Calendar date for workout [planIndex] in a folder-style plan schedule.
String scheduledDateForPlanIndex(
  String startDateKey,
  int planIndex,
  int restEveryWorkoutDays,
) {
  if (restEveryWorkoutDays <= 0) {
    return addDaysToDateKey(startDateKey, planIndex);
  }
  return addDaysToDateKey(
    startDateKey,
    planIndex + (planIndex ~/ restEveryWorkoutDays),
  );
}

class PlanScheduleAssignment {
  const PlanScheduleAssignment({
    required this.dateKey,
    required this.workout,
  });

  final String dateKey;
  final CatalogWorkout workout;
}

/// One ordered unit in an editable plan: a training day or a rest day.
class PlanScheduleSlot {
  const PlanScheduleSlot.workout(this.workout) : isRest = false;

  const PlanScheduleSlot.rest() : workout = null, isRest = true;

  final CatalogWorkout? workout;
  final bool isRest;
}

/// Preview row before writing the calendar.
class SchedulePreviewEntry {
  const SchedulePreviewEntry({
    required this.dateKey,
    required this.isRest,
    this.workout,
  });

  final String dateKey;
  final bool isRest;
  final CatalogWorkout? workout;
}

/// Durable Current Plan schedule preferences (synced with settings).
class ActivePlanSchedule {
  const ActivePlanSchedule({
    required this.planName,
    this.planId,
    this.startDateKey,
    this.endDateKey,
    this.preferredLiftWeekdays = const {},
    this.preferredRestWeekdays = const {},
    this.slotMarkers = const [],
  });

  final String planName;
  final String? planId;
  final String? startDateKey;
  final String? endDateKey;

  /// Dart [DateTime.weekday] values: Monday=1 … Sunday=7.
  final Set<int> preferredLiftWeekdays;
  final Set<int> preferredRestWeekdays;

  /// Ordered markers: `"rest"` or `"w0"`, `"w1"`, … indexing [PremadePlan.workouts].
  /// Empty means workouts in order with no plan rest days.
  final List<String> slotMarkers;

  Map<String, Object?> toJson() => {
        'planName': planName,
        if (planId != null && planId!.trim().isNotEmpty) 'planId': planId,
        if (startDateKey != null) 'startDateKey': startDateKey,
        if (endDateKey != null) 'endDateKey': endDateKey,
        'preferredLiftWeekdays': preferredLiftWeekdays.toList()..sort(),
        'preferredRestWeekdays': preferredRestWeekdays.toList()..sort(),
        if (slotMarkers.isNotEmpty) 'slotMarkers': slotMarkers,
      };

  static ActivePlanSchedule? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final name = '${raw['planName'] ?? ''}'.trim();
    if (name.isEmpty) return null;
    final markers = <String>[];
    final rawMarkers = raw['slotMarkers'];
    if (rawMarkers is List) {
      for (final item in rawMarkers) {
        final marker = '$item'.trim();
        if (marker.isNotEmpty) markers.add(marker);
      }
    }
    return ActivePlanSchedule(
      planName: name,
      planId: _optionalString(raw['planId']),
      startDateKey: _optionalString(raw['startDateKey']),
      endDateKey: _optionalString(raw['endDateKey']),
      preferredLiftWeekdays: _weekdaySet(raw['preferredLiftWeekdays']),
      preferredRestWeekdays: _weekdaySet(raw['preferredRestWeekdays']),
      slotMarkers: markers,
    );
  }

  String encode() => jsonEncode(toJson());

  static ActivePlanSchedule? decode(String? raw) {
    if (raw == null || raw.trim().isEmpty) return null;
    try {
      return fromJson(jsonDecode(raw));
    } catch (_) {
      return null;
    }
  }

  ActivePlanSchedule copyWith({
    String? planName,
    String? planId,
    String? startDateKey,
    String? endDateKey,
    Set<int>? preferredLiftWeekdays,
    Set<int>? preferredRestWeekdays,
    List<String>? slotMarkers,
    bool clearEndDate = false,
  }) {
    return ActivePlanSchedule(
      planName: planName ?? this.planName,
      planId: planId ?? this.planId,
      startDateKey: startDateKey ?? this.startDateKey,
      endDateKey: clearEndDate ? null : (endDateKey ?? this.endDateKey),
      preferredLiftWeekdays:
          preferredLiftWeekdays ?? this.preferredLiftWeekdays,
      preferredRestWeekdays:
          preferredRestWeekdays ?? this.preferredRestWeekdays,
      slotMarkers: slotMarkers ?? this.slotMarkers,
    );
  }
}

/// Rebuilds slots from saved markers and the plan's workouts.
List<PlanScheduleSlot> slotsFromMarkers(
  List<CatalogWorkout> workouts,
  List<String> markers,
) {
  if (markers.isEmpty) {
    return [for (final workout in workouts) PlanScheduleSlot.workout(workout)];
  }
  final out = <PlanScheduleSlot>[];
  for (final marker in markers) {
    if (marker == 'rest') {
      out.add(const PlanScheduleSlot.rest());
      continue;
    }
    if (marker.startsWith('w')) {
      final index = int.tryParse(marker.substring(1));
      if (index != null && index >= 0 && index < workouts.length) {
        out.add(PlanScheduleSlot.workout(workouts[index]));
      }
    }
  }
  if (out.isEmpty) {
    return [for (final workout in workouts) PlanScheduleSlot.workout(workout)];
  }
  return out;
}

List<String> markersFromSlots(List<PlanScheduleSlot> slots) {
  final markers = <String>[];
  var workoutIndex = 0;
  for (final slot in slots) {
    if (slot.isRest) {
      markers.add('rest');
    } else {
      markers.add('w$workoutIndex');
      workoutIndex += 1;
    }
  }
  return markers;
}

String? _optionalString(Object? raw) {
  final value = '$raw'.trim();
  return value.isEmpty || value == 'null' ? null : value;
}

Set<int> _weekdaySet(Object? raw) {
  if (raw is! List) return {};
  return {
    for (final item in raw)
      if (item is num && item >= 1 && item <= 7) item.round(),
  };
}

/// Builds workout-day assignments for a multi-day plan (Vue folder mode, restEvery 0).
List<PlanScheduleAssignment> buildPlanScheduleAssignments({
  required String startDateKey,
  required List<CatalogWorkout> workouts,
  int restEveryWorkoutDays = 0,
}) {
  return [
    for (var index = 0; index < workouts.length; index++)
      PlanScheduleAssignment(
        dateKey: scheduledDateForPlanIndex(
          startDateKey,
          index,
          restEveryWorkoutDays,
        ),
        workout: workouts[index],
      ),
  ];
}

/// Rest-day keys inserted after every Nth workout when [restEveryWorkoutDays] > 0.
List<String> restDaysAfterWorkouts(
  List<PlanScheduleAssignment> assignments,
  int restEveryWorkoutDays,
) {
  if (restEveryWorkoutDays <= 0 || assignments.length < 2) return const [];
  final restKeys = <String>[];
  for (var i = 0; i < assignments.length - 1; i++) {
    if ((i + 1) % restEveryWorkoutDays == 0) {
      restKeys.add(addDaysToDateKey(assignments[i].dateKey, 1));
    }
  }
  return restKeys;
}

/// Places workouts and rest slots onto preferred weekdays within an optional end.
///
/// When both weekday sets are empty, days are filled consecutively from
/// [startDateKey] (same as the legacy folder schedule).
List<SchedulePreviewEntry> buildAvailabilitySchedule({
  required String startDateKey,
  String? endDateKey,
  required List<PlanScheduleSlot> slots,
  Set<int> preferredLiftWeekdays = const {},
  Set<int> preferredRestWeekdays = const {},
  int restEveryWorkoutDays = 0,
}) {
  if (!isValidDateKey(startDateKey) || slots.isEmpty) return const [];
  final end = (endDateKey != null && isValidDateKey(endDateKey))
      ? endDateKey
      : null;
  if (end != null && end.compareTo(startDateKey) < 0) return const [];

  final liftDays = {...preferredLiftWeekdays};
  final restDays = {...preferredRestWeekdays};
  final useWeekdays = liftDays.isNotEmpty || restDays.isNotEmpty;

  if (!useWeekdays && restEveryWorkoutDays <= 0) {
    return _consecutiveSlotSchedule(startDateKey, end, slots);
  }
  if (!useWeekdays) {
    final workouts = [
      for (final slot in slots)
        if (!slot.isRest && slot.workout != null) slot.workout!,
    ];
    final assignments = buildPlanScheduleAssignments(
      startDateKey: startDateKey,
      workouts: workouts,
      restEveryWorkoutDays: restEveryWorkoutDays,
    );
    final restKeys = restDaysAfterWorkouts(assignments, restEveryWorkoutDays);
    final byDate = <String, SchedulePreviewEntry>{
      for (final key in restKeys)
        key: SchedulePreviewEntry(dateKey: key, isRest: true),
      for (final slot in assignments)
        slot.dateKey: SchedulePreviewEntry(
          dateKey: slot.dateKey,
          isRest: false,
          workout: slot.workout,
        ),
    };
    final keys = byDate.keys.toList()..sort();
    return [for (final key in keys) byDate[key]!];
  }

  final entries = <SchedulePreviewEntry>[];
  var cursor = startDateKey;
  var slotIndex = 0;
  var guard = 0;
  while (slotIndex < slots.length && guard < 800) {
    guard += 1;
    if (end != null && cursor.compareTo(end) > 0) break;
    final weekday = parseDateKey(cursor).weekday;
    final slot = slots[slotIndex];

    if (slot.isRest) {
      final okRest = restDays.isEmpty
          ? (liftDays.isEmpty || !liftDays.contains(weekday))
          : restDays.contains(weekday) || !liftDays.contains(weekday);
      if (okRest) {
        entries.add(SchedulePreviewEntry(dateKey: cursor, isRest: true));
        slotIndex += 1;
      }
      cursor = addDaysToDateKey(cursor, 1);
      continue;
    }

    if (restDays.contains(weekday)) {
      entries.add(SchedulePreviewEntry(dateKey: cursor, isRest: true));
      cursor = addDaysToDateKey(cursor, 1);
      continue;
    }
    final okLift = liftDays.isEmpty || liftDays.contains(weekday);
    if (!okLift) {
      cursor = addDaysToDateKey(cursor, 1);
      continue;
    }
    entries.add(
      SchedulePreviewEntry(
        dateKey: cursor,
        isRest: false,
        workout: slot.workout,
      ),
    );
    slotIndex += 1;
    cursor = addDaysToDateKey(cursor, 1);
  }

  if (end != null && restDays.isNotEmpty) {
    var fill = startDateKey;
    final claimed = {for (final entry in entries) entry.dateKey};
    while (fill.compareTo(end) <= 0) {
      final weekday = parseDateKey(fill).weekday;
      if (restDays.contains(weekday) && !claimed.contains(fill)) {
        entries.add(SchedulePreviewEntry(dateKey: fill, isRest: true));
        claimed.add(fill);
      }
      fill = addDaysToDateKey(fill, 1);
    }
    entries.sort((a, b) => a.dateKey.compareTo(b.dateKey));
  }

  return entries;
}

List<SchedulePreviewEntry> _consecutiveSlotSchedule(
  String startDateKey,
  String? end,
  List<PlanScheduleSlot> slots,
) {
  final entries = <SchedulePreviewEntry>[];
  var offset = 0;
  for (final slot in slots) {
    final dateKey = addDaysToDateKey(startDateKey, offset);
    if (end != null && dateKey.compareTo(end) > 0) break;
    entries.add(
      SchedulePreviewEntry(
        dateKey: dateKey,
        isRest: slot.isRest,
        workout: slot.workout,
      ),
    );
    offset += 1;
  }
  return entries;
}

/// Plan name already written onto the calendar.
///
/// Today wins. Otherwise the next upcoming scheduled plan, then the most recent one.
String? calendarPlanName(
  Iterable<({String dateKey, String? planName})> days,
  String today,
) {
  final named = <({String dateKey, String name})>[];
  for (final day in days) {
    final name = day.planName?.trim();
    if (name == null || name.isEmpty || !isValidDateKey(day.dateKey)) continue;
    named.add((dateKey: day.dateKey, name: name));
  }
  if (named.isEmpty) return null;
  named.sort((a, b) => a.dateKey.compareTo(b.dateKey));
  for (final day in named) {
    if (day.dateKey == today) return day.name;
  }
  for (final day in named) {
    if (day.dateKey.compareTo(today) > 0) return day.name;
  }
  return named.last.name;
}

List<JournalExercise> journalExercisesFromCatalogWorkout(CatalogWorkout workout) {
  final exercises = <JournalExercise>[];
  for (var exerciseIndex = 0; exerciseIndex < workout.lifts.length; exerciseIndex++) {
    final lift = workout.lifts[exerciseIndex];
    final sets = lift.sets.isEmpty
        ? [const CatalogSet(reps: '', weight: '')]
        : lift.sets;
    exercises.add(
      JournalExercise(
        id: newId(),
        sortOrder: exerciseIndex,
        name: lift.name,
        notes: lift.notes,
        libraryId: lift.libraryId,
        isCardio: lift.isCardio,
        isCore: lift.isCore,
        isCircuit: lift.isCircuit,
        targetDuration: lift.targetDuration,
        targetTimeSeconds: lift.holdSeconds != null && lift.holdSeconds! > 0
            ? '${lift.holdSeconds}'
            : null,
        supersetGroupId: lift.supersetGroupId,
        supersetLabel: lift.supersetLabel,
        supersetOrder: lift.supersetOrder,
        targetRestSeconds: lift.targetRestSeconds,
        preferredSwapLibraryIds: lift.preferredSwapLibraryIds,
        sets: [
          for (var setIndex = 0; setIndex < sets.length; setIndex++)
            JournalSet(
              id: newId(),
              sortOrder: setIndex,
              reps: sets[setIndex].reps,
              weight: sets[setIndex].weight,
              isDrop: sets[setIndex].isDrop,
              durationSeconds: lift.holdSeconds != null && lift.holdSeconds! > 0
                  ? '${lift.holdSeconds}'
                  : null,
            ),
        ],
      ),
    );
  }
  return exercises;
}

JournalDay journalDayFromCatalogWorkout({
  required String dateKey,
  required CatalogWorkout workout,
  required String planName,
  required String updatedAt,
  JournalDay? existing,
  bool appendExercises = false,
}) {
  final added = journalExercisesFromCatalogWorkout(workout);
  final exercises = appendExercises && existing != null && existing.exercises.isNotEmpty
      ? [
          ...existing.exercises,
          for (var i = 0; i < added.length; i++)
            added[i].copyWith(sortOrder: existing.exercises.length + i),
        ]
      : added;
  final workoutNotes = workout.notes.trim().isNotEmpty
      ? workout.notes.trim()
      : existing?.workoutNotes;
  return JournalDay(
    dateKey: dateKey,
    updatedAt: updatedAt,
    notes: existing?.notes,
    workoutName: workout.name,
    planName: planName,
    workoutNotes: workoutNotes,
    exercises: exercises,
  );
}

/// Writes each workout on successive calendar days (Vue folder schedule, restEvery 0).
/// Returns how many workout days were written, or null when the user cancels a conflict prompt.
Future<int?> applyPlanScheduleToJournal({
  required JournalRepository journal,
  required String startDateKey,
  required String planName,
  required List<CatalogWorkout> workouts,
  int restEveryWorkoutDays = 0,
  String? endDateKey,
  Set<int> preferredLiftWeekdays = const {},
  Set<int> preferredRestWeekdays = const {},
  List<PlanScheduleSlot>? slots,
  bool onlyFutureUnlogged = false,
  String? todayDateKey,
  required Future<bool> Function(String message) confirmConflict,
}) async {
  final planSlots = slots ??
      [for (final workout in workouts) PlanScheduleSlot.workout(workout)];
  if (planSlots.isEmpty || !isValidDateKey(startDateKey)) return 0;

  final preview = buildAvailabilitySchedule(
    startDateKey: startDateKey,
    endDateKey: endDateKey,
    slots: planSlots,
    preferredLiftWeekdays: preferredLiftWeekdays,
    preferredRestWeekdays: preferredRestWeekdays,
    restEveryWorkoutDays: restEveryWorkoutDays,
  );
  if (preview.isEmpty) return 0;

  final today = todayDateKey ?? todayKey();
  final entries = [
    for (final entry in preview)
      if (!onlyFutureUnlogged || entry.dateKey.compareTo(today) >= 0) entry,
  ];
  if (entries.isEmpty) return 0;

  var conflict = false;
  for (final entry in entries) {
    if (entry.isRest) continue;
    final day = await journal.getDay(entry.dateKey);
    if (day != null && day.isRestDay) continue;
    if (day != null && day.exercises.isNotEmpty) {
      if (onlyFutureUnlogged && _dayLooksLogged(day)) continue;
      conflict = true;
      break;
    }
  }
  if (conflict) {
    final ok = await confirmConflict(
      'Some of these dates already have workouts. Continue and append these plans?',
    );
    if (!ok) return null;
  }

  final stamp = journal.nowStamp();
  final prescribeWarmup = await journal.prescribeWarmupEnabled();
  var workoutCount = 0;

  for (final entry in entries) {
    if (entry.isRest) {
      final day = await journal.getDay(entry.dateKey);
      if (onlyFutureUnlogged && day != null && _dayLooksLogged(day)) continue;
      if (day == null || (!day.isRestDay && day.exercises.isEmpty)) {
        await journal.setRestDay(entry.dateKey, rest: true);
      }
      continue;
    }
    final workout = entry.workout;
    if (workout == null) continue;
    final existing = await journal.getDay(entry.dateKey);
    if (onlyFutureUnlogged &&
        existing != null &&
        _dayLooksLogged(existing)) {
      continue;
    }
    final append = conflict &&
        existing != null &&
        !existing.isRestDay &&
        existing.exercises.isNotEmpty;
    var built = journalDayFromCatalogWorkout(
      dateKey: entry.dateKey,
      workout: workout,
      planName: planName,
      updatedAt: stamp,
      existing: existing,
      appendExercises: append,
    );
    if (prescribeWarmup) {
      final keptCount = append ? (existing!.exercises.length) : 0;
      final kept = built.exercises.take(keptCount).toList();
      final added = built.exercises.skip(keptCount).toList();
      final warmed = await journal.withPrescribedWarmup(
        dateKey: entry.dateKey,
        exercises: added,
        enabled: true,
      );
      built = built.copyWith(exercises: [...kept, ...warmed]);
    }
    await journal.replaceDay(built);
    workoutCount += 1;
  }

  return workoutCount;
}

bool _dayLooksLogged(JournalDay day) {
  if (day.isRestDay) return false;
  for (final exercise in day.exercises) {
    for (final set in exercise.sets) {
      if (set.checked) return true;
      if (set.reps.trim().isNotEmpty && set.weight.trim().isNotEmpty) {
        return true;
      }
    }
  }
  return false;
}
