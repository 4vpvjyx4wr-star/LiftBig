import 'dart:async';
import 'dart:convert';

import 'package:drift/drift.dart';

import '../backup/backup_parser.dart';
import '../health/health_workout.dart';
import '../theme.dart';
import '../catalog/custom_library.dart';
import '../catalog/custom_lift_sync.dart';
import '../catalog/liftbig_catalog.dart';
import '../companion/watch_session.dart';
import '../data/app_database.dart';
import '../date_key.dart';
import '../ids.dart';
import '../model/journal_day.dart';
import '../plans/plan_schedule.dart';
import '../progress/custom_goals.dart';
import '../reminder/daily_lift_reminder.dart';
import '../rest/rest_timer_state.dart';
import '../utils/barbell_compound.dart';
import '../utils/distance_units.dart';
import '../utils/variable_machine.dart';
import '../utils/weight_units.dart';
import 'app_settings.dart';
import 'lift_name_convergence.dart';
import 'logged_day.dart';
import 'progressive_overload.dart';
import 'set_prescription.dart';
import 'warmup_prescription.dart';
/// A note saved on an earlier day for the same lift.
class PriorExerciseNote {
  const PriorExerciseNote({required this.dateKey, required this.text});

  final String dateKey;
  final String text;
}

/// Local keys. The sync switch is never uploaded.
abstract final class SettingKeys {
  static const syncEnabled = 'sync_enabled';
  static const settingsUpdatedAt = 'settings_updated_at';
  static const weightUnit = 'weight_unit';
  static const distanceUnit = 'distance_unit';
  static const bodyWeightLbs = 'body_weight_lbs';
  static const heightInches = 'height_inches';
  static const prescribeWarmup = 'prescribe_warmup_sets';
  static const averageRestSeconds = 'average_rest_seconds';
  static const averageLiftSeconds = 'average_lift_seconds';
  static const restTimerSound = 'rest_timer_sound';
  static const restTimerVibration = 'rest_timer_vibration';
  static const restTimerNotification = 'rest_timer_notification';
  static const restTimerRingUntilStopped = 'rest_timer_ring_until_stopped';
  static const restTimerSoundId = 'rest_timer_sound_id';
  static const appleHealthEnabled = 'apple_health_enabled';
  static const healthWorkoutWrites = 'health_workout_writes';
  static const templatesJson = 'templates_json';
  static const settingsJson = 'settings_json';
  static const autoFillSets = 'auto_fill_sets';
  static const autoAdvanceWeightToReps = 'auto_advance_weight_to_reps';
  static const startTimerOnDone = 'start_timer_on_done';
  static const saveRepsMarksDone = 'save_reps_marks_done';
  static const logSetDifficulty = 'log_set_difficulty';
  static const showPlateGraphic = 'show_plate_graphic';
  static const plateBarLb = 'plate_bar_lb';
  static const proTesterUnlock = 'pro_tester_unlock';
  static const restTimerState = 'rest_timer_state';
  static const restTimerChrome = 'rest_timer_chrome';
  static const watchApple = 'watch_apple_enabled';
  static const watchGarmin = 'watch_garmin_enabled';
  static const watchSamsung = 'watch_samsung_enabled';
  static const dailyLiftReminderEnabled = 'daily_lift_reminder_enabled';
  static const dailyLiftReminderTime = 'daily_lift_reminder_time';
  static const dailyLiftReminderDays = 'daily_lift_reminder_days';
  static const dailyLiftReminderMessage = 'daily_lift_reminder_message';
  static const machineStartSmithLb = 'machine_start_lb_smith';
  static const machineStartLegPressLb = 'machine_start_lb_leg_press';
  static const machineStartHackSquatLb = 'machine_start_lb_hack_squat';
  static const favoritePlanIds = 'favorite_plan_ids';
  static const colorThemeId = 'color_theme_id';
  static const pastePromptOptions = 'paste_prompt_options';
  static const welcomeDismissed = 'welcome_dismissed';
  static const activePlanSchedule = 'active_plan_schedule';
  static const customGoalsJson = 'custom_goals_json';
}

/// Preferences copied to `users/{uid}/settings/app`.
///
/// Left on the phone: the sync switch, the in-progress rest countdown, the
/// floating-card position, and Health write ids. StoreKit still decides a
/// paid Pro subscription on each device. [SettingKeys.proTesterUnlock] is
/// the stored tester flag and rides along so a reinstall can restore it.
const Set<String> cloudSyncedPreferenceKeys = {
  SettingKeys.weightUnit,
  SettingKeys.distanceUnit,
  SettingKeys.bodyWeightLbs,
  SettingKeys.heightInches,
  SettingKeys.colorThemeId,
  SettingKeys.templatesJson,
  SettingKeys.favoritePlanIds,
  SettingKeys.autoFillSets,
  SettingKeys.autoAdvanceWeightToReps,
  SettingKeys.startTimerOnDone,
  SettingKeys.saveRepsMarksDone,
  SettingKeys.prescribeWarmup,
  SettingKeys.logSetDifficulty,
  SettingKeys.showPlateGraphic,
  SettingKeys.plateBarLb,
  SettingKeys.machineStartSmithLb,
  SettingKeys.machineStartLegPressLb,
  SettingKeys.machineStartHackSquatLb,
  SettingKeys.restTimerSound,
  SettingKeys.restTimerVibration,
  SettingKeys.restTimerNotification,
  SettingKeys.restTimerRingUntilStopped,
  SettingKeys.restTimerSoundId,
  SettingKeys.averageRestSeconds,
  SettingKeys.averageLiftSeconds,
  SettingKeys.watchApple,
  SettingKeys.watchGarmin,
  SettingKeys.watchSamsung,
  SettingKeys.dailyLiftReminderEnabled,
  SettingKeys.dailyLiftReminderTime,
  SettingKeys.dailyLiftReminderDays,
  SettingKeys.dailyLiftReminderMessage,
  SettingKeys.appleHealthEnabled,
  SettingKeys.proTesterUnlock,
  SettingKeys.restTimerChrome,
  SettingKeys.activePlanSchedule,
  SettingKeys.customGoalsJson,
};

/// Backup string for one settings key. Null means leave the key out.
///
/// Switches, units, theme, rest alerts, and the other values the app fills in
/// when a row is missing are written as that effective value. Saved plans,
/// health-write ids, and machine starting weights have no stand-in, so a
/// missing row stays out of the file. Height and body weight are included
/// either way: an empty string is "not set" (the 180 lb suggestion is not
/// stored). The live rest countdown is not a key here.
String? _effectivePreferenceBackupValue(
  String key,
  String? raw, {
  String? settingsJson,
}) {
  switch (key) {
    case SettingKeys.templatesJson:
    case SettingKeys.healthWorkoutWrites:
    case SettingKeys.machineStartSmithLb:
    case SettingKeys.machineStartLegPressLb:
    case SettingKeys.machineStartHackSquatLb:
      return raw;
    case SettingKeys.favoritePlanIds:
      final ids = favoritePlanIdsFromStored(raw).toList()..sort();
      return jsonEncode(ids);
    case SettingKeys.colorThemeId:
      final id = raw?.trim() ?? '';
      return id.isEmpty ? defaultLiftBigThemeId : id;
    case SettingKeys.weightUnit:
      return weightUnitFromStored(raw) == WeightUnit.kg ? 'kg' : 'lb';
    case SettingKeys.distanceUnit:
      return distanceUnitFromStored(raw) == DistanceUnit.km ? 'km' : 'mi';
    case SettingKeys.heightInches:
      final height = sanitizeHeightInches(double.tryParse(raw?.trim() ?? ''));
      return height == null ? '' : _backupNumber(height);
    case SettingKeys.bodyWeightLbs:
      final body = sanitizeBodyWeightLbs(double.tryParse(raw?.trim() ?? ''));
      return body == null ? '' : _backupNumber(body);
    case SettingKeys.autoFillSets:
      return autoFillSetsFromStored(raw) ? 'true' : 'false';
    case SettingKeys.autoAdvanceWeightToReps:
      return autoAdvanceWeightToRepsFromStored(raw) ? 'true' : 'false';
    case SettingKeys.startTimerOnDone:
      return startTimerOnDoneFromStored(raw) ? 'true' : 'false';
    case SettingKeys.saveRepsMarksDone:
      return raw == 'true' ? 'true' : 'false';
    case SettingKeys.prescribeWarmup:
      return prescribeWarmupFromStored(raw) ? 'true' : 'false';
    case SettingKeys.logSetDifficulty:
      return logSetDifficultyFromStored(raw) ? 'true' : 'false';
    case SettingKeys.showPlateGraphic:
      return showPlateGraphicFromStored(raw) ? 'true' : 'false';
    case SettingKeys.plateBarLb:
      return _backupNumber(standardBarLbFromStored(raw));
    case SettingKeys.restTimerSound:
    case SettingKeys.restTimerVibration:
    case SettingKeys.restTimerNotification:
      return boolSettingFromStored(raw, defaultValue: true) ? 'true' : 'false';
    case SettingKeys.restTimerRingUntilStopped:
      return boolSettingFromStored(raw, defaultValue: false) ? 'true' : 'false';
    case SettingKeys.restTimerSoundId:
      return RestTimerAlertSettings.canonicalSoundId(raw);
    case SettingKeys.averageRestSeconds:
      return '${resolveAverageRestSeconds(storedKeyValue: raw, settingsJson: settingsJson)}';
    case SettingKeys.averageLiftSeconds:
      return '${resolveAverageLiftSeconds(storedKeyValue: raw, settingsJson: settingsJson)}';
    case SettingKeys.watchApple:
    case SettingKeys.watchGarmin:
      return boolSettingFromStored(raw, defaultValue: true) ? 'true' : 'false';
    case SettingKeys.watchSamsung:
      return boolSettingFromStored(raw, defaultValue: false) ? 'true' : 'false';
    case SettingKeys.dailyLiftReminderEnabled:
    case SettingKeys.appleHealthEnabled:
    case SettingKeys.proTesterUnlock:
      return raw == 'true' ? 'true' : 'false';
    case SettingKeys.restTimerChrome:
      return raw == 'anchored' ? 'anchored' : 'floating';
    case SettingKeys.dailyLiftReminderTime:
      return sanitizeReminderTimeHHmm(raw ?? dailyLiftReminderDefaultTime);
    case SettingKeys.dailyLiftReminderDays:
      return encodeReminderWeekdays(decodeReminderWeekdays(raw));
    case SettingKeys.dailyLiftReminderMessage:
      return raw?.trim() ?? '';
    default:
      return raw;
  }
}

String _backupNumber(double value) {
  if (value == value.roundToDouble()) return value.round().toString();
  return value.toString();
}

/// Plan ids stored as a JSON string array. Blank or unreadable values are none.
Set<String> favoritePlanIdsFromStored(String? raw) {
  if (raw == null || raw.trim().isEmpty) return <String>{};
  try {
    final decoded = jsonDecode(raw);
    if (decoded is! List) return <String>{};
    return {
      for (final item in decoded)
        if (item is String && item.trim().isNotEmpty) item.trim(),
    };
  } catch (_) {
    return <String>{};
  }
}

String _machineStartingWeightKey(VariableMachineKind kind) {
  switch (kind) {
    case VariableMachineKind.smith:
      return SettingKeys.machineStartSmithLb;
    case VariableMachineKind.legPress:
      return SettingKeys.machineStartLegPressLb;
    case VariableMachineKind.hackSquat:
      return SettingKeys.machineStartHackSquatLb;
  }
}

/// Reads and writes the journal in SQLite. Callers do not touch Firestore.
class JournalRepository {
  JournalRepository(this.db);

  final AppDatabase db;
  final List<void Function()> _localWriteListeners = [];
  int _suppressLocalWrites = 0;

  String nowStamp([DateTime? now]) =>
      (now ?? DateTime.now()).toUtc().toIso8601String();

  void addLocalWriteListener(void Function() listener) {
    _localWriteListeners.add(listener);
  }

  void removeLocalWriteListener(void Function() listener) {
    _localWriteListeners.remove(listener);
  }

  /// Remote applies use this so a download does not schedule another upload.
  Future<T> runWithoutLocalWriteNotice<T>(Future<T> Function() action) async {
    _suppressLocalWrites++;
    try {
      return await action();
    } finally {
      _suppressLocalWrites--;
    }
  }

  void _noteLocalWrite() {
    if (_suppressLocalWrites > 0) return;
    final listeners = List<void Function()>.of(_localWriteListeners);
    // Listeners start the sync timer. Notify outside Drift's transaction zone
    // so that timer does not query a transaction that has already closed.
    Zone.root.scheduleMicrotask(() {
      for (final listener in listeners) {
        listener();
      }
    });
  }

  Future<List<DaySummary>> summariesForMonth(DateTime month) async {
    final start = toDateKey(DateTime(month.year, month.month, 1));
    final end = toDateKey(DateTime(month.year, month.month + 1, 0));
    final rows =
        await (db.select(db.days)
              ..where((day) => day.dateKey.isBetweenValues(start, end))
              ..orderBy([(day) => OrderingTerm.asc(day.dateKey)]))
            .get();
    if (rows.isEmpty) return const [];
    final keys = rows.map((row) => row.dateKey).toList();
    final exercises = await (db.select(
      db.exercises,
    )..where((exercise) => exercise.dateKey.isIn(keys))).get();
    final counts = <String, int>{};
    for (final exercise in exercises) {
      counts[exercise.dateKey] = (counts[exercise.dateKey] ?? 0) + 1;
    }
    return [
      for (final row in rows)
        DaySummary(
          dateKey: row.dateKey,
          isRestDay: row.isRestDay,
          workoutName: row.workoutName,
          exerciseCount: counts[row.dateKey] ?? 0,
        ),
    ];
  }

  Future<JournalDay?> getDay(String dateKey) async {
    final row = await (db.select(
      db.days,
    )..where((day) => day.dateKey.equals(dateKey))).getSingleOrNull();
    if (row == null) return null;
    return _hydrate(row);
  }

  Future<List<JournalDay>> allDays() async {
    final rows = await (db.select(
      db.days,
    )..orderBy([(day) => OrderingTerm.asc(day.dateKey)])).get();
    final days = <JournalDay>[];
    for (final row in rows) {
      days.add(await _hydrate(row));
    }
    return days;
  }

  Future<Map<String, DayTombstone>> allTombstones() async {
    final rows = await db.select(db.deletedDays).get();
    return {
      for (final row in rows)
        row.dateKey: DayTombstone(
          dateKey: row.dateKey,
          deletedAt: row.deletedAt,
        ),
    };
  }

  /// Distinct plan (folder) names stored on logged days.
  Future<List<String>> distinctLoggedPlanNames() async {
    final rows = await db.select(db.days).get();
    final names = <String>{};
    for (final row in rows) {
      final trimmed = row.planName?.trim();
      if (trimmed != null && trimmed.isNotEmpty) names.add(trimmed);
    }
    final list = names.toList()
      ..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
    return list;
  }

  /// Plan folder name stored on each calendar day, including days with no name.
  Future<List<({String dateKey, String? planName})>> calendarPlanSlots() async {
    final rows = await db.select(db.days).get();
    return [
      for (final row in rows) (dateKey: row.dateKey, planName: row.planName),
    ];
  }

  /// Distinct exercise names as stored in the journal (any day, including without libraryId).
  Future<List<String>> distinctLoggedExerciseNames() async {
    final rows = await db.select(db.exercises).get();
    final names = <String>{};
    for (final row in rows) {
      final trimmed = row.name.trim();
      if (trimmed.isNotEmpty) names.add(trimmed);
    }
    final list = names.toList()
      ..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
    return list;
  }

  Future<void> replaceDay(JournalDay day) {
    return db.transaction(() async {
      await _deleteDayRows(day.dateKey);
      await _insertDay(day);
    });
  }

  /// Append one exercise and its sets. Clears a rest-day flag on that date.
  /// A warmup set is inserted only when [prescribeWarmup] is true, the lift is
  /// a heavy compound, and the sets do not already include one. Warmups that
  /// arrived with the plan stay put when the setting is off. Existing days
  /// are never rewritten by this path.
  Future<void> addExercise({
    required String dateKey,
    required String name,
    required List<JournalSet> sets,
    String? notes,
    String? libraryId,
    bool isCardio = false,
    bool isCore = false,
    bool isCircuit = false,
    bool prescribeWarmup = false,
    String? targetReps,
    String? targetWeight,
    String? supersetGroupId,
    String? supersetLabel,
    int? supersetOrder,
    int? targetRestSeconds,
    String? targetTimeSeconds,
    List<String> preferredSwapLibraryIds = const [],
  }) async {
    final trimmed = name.trim();
    if (!isValidDateKey(dateKey)) {
      throw ArgumentError('Date must look like YYYY-MM-DD.');
    }
    if (trimmed.isEmpty) {
      throw ArgumentError('Exercise name is required.');
    }
    final stamp = nowStamp();
    await db.transaction(() async {
      final existing = await (db.select(
        db.days,
      )..where((day) => day.dateKey.equals(dateKey))).getSingleOrNull();
      if (existing == null) {
        await db
            .into(db.days)
            .insert(
              DaysCompanion.insert(
                dateKey: dateKey,
                isRestDay: const Value(false),
                updatedAt: stamp,
              ),
            );
      } else {
        await (db.update(
          db.days,
        )..where((day) => day.dateKey.equals(dateKey))).write(
          DaysCompanion(isRestDay: const Value(false), updatedAt: Value(stamp)),
        );
      }
      final current = await (db.select(
        db.exercises,
      )..where((exercise) => exercise.dateKey.equals(dateKey))).get();
      final sortOrder = current.isEmpty
          ? 0
          : current
                    .map((exercise) => exercise.sortOrder)
                    .reduce((a, b) => a > b ? a : b) +
                1;
      final exerciseId = newId();
      await db
          .into(db.exercises)
          .insert(
            ExercisesCompanion.insert(
              id: exerciseId,
              dateKey: dateKey,
              sortOrder: sortOrder,
              name: trimmed,
              notes: Value(_blankToNull(notes)),
              libraryId: Value(_blankToNull(libraryId)),
              isCardio: Value(isCardio),
              isCore: Value(isCore),
              isCircuit: Value(isCircuit),
              targetReps: Value(_blankToNull(targetReps)),
              targetWeight: Value(_blankToNull(targetWeight)),
              supersetGroupId: Value(_blankToNull(supersetGroupId)),
              supersetLabel: Value(_blankToNull(supersetLabel)),
              supersetOrder: Value(supersetOrder),
              preferredSwapLibraryIds: Value(
                preferredSwapLibraryIds.isEmpty
                    ? null
                    : encodeStringList(preferredSwapLibraryIds),
              ),
              targetRestSeconds: Value(
                targetRestSeconds != null && targetRestSeconds > 0 ? targetRestSeconds : null,
              ),
              targetTimeSeconds: Value(_blankToNull(targetTimeSeconds)),
            ),
          );
      final usedSetIds = <String>{};
      final logged = await _setsForNewExercise(
        name: trimmed,
        libraryId: libraryId,
        dateKey: dateKey,
        sets: sets,
        isCircuit: isCircuit,
        isCardio: isCardio,
        prescribeWarmup: prescribeWarmup,
      );
      for (var index = 0; index < logged.length; index++) {
        final set = logged[index];
        final setId = await _freshSetId(
          set.id.isEmpty ? newId() : set.id,
          usedSetIds,
        );
        await db
            .into(db.workoutSets)
            .insert(
              WorkoutSetsCompanion.insert(
                id: setId,
                exerciseId: exerciseId,
                sortOrder: index,
                reps: Value(set.reps),
                weight: Value(set.weight),
                durationSeconds: Value(set.durationSeconds),
                checked: Value(set.checked),
                isWarmup: Value(set.isWarmup),
                isDrop: Value(set.isDrop),
                difficulty: Value(canonicalSetDifficulty(set.difficulty)),
              ),
            );
      }
    });
    await _clearTombstoneRow(dateKey);
    if (libraryId == null || libraryId.trim().isEmpty) {
      await upsertCustomLiftByName(name: trimmed, isCardio: isCardio);
    }
    _noteLocalWrite();
    await mergeExactLibraryMatchesFromCatalog();
  }

  LibraryLift _libraryLiftFromCustomRow(CustomLift row) {
    return libraryLiftFromCustomRow(
      id: row.id,
      name: row.name,
      muscleGroups: decodeStringListJson(row.muscleGroupsJson),
      tags: decodeStringListJson(row.tagsJson),
      equipment: row.equipment,
      summary: row.summary,
      isCardio: row.isCardio,
      iconKey: row.iconKey,
      instructions: decodeStringListJson(row.instructionsJson),
      tips: decodeStringListJson(row.tipsJson),
      cues: decodeStringListJson(row.cuesJson),
      tutorialUrl: row.tutorialUrl,
    );
  }

  Future<List<LibraryLift>> listCustomLifts() async {
    final rows = await (db.select(
      db.customLifts,
    )..orderBy([(row) => OrderingTerm.asc(row.name)])).get();
    return [for (final row in rows) _libraryLiftFromCustomRow(row)];
  }

  Future<LibraryLift?> customLiftById(String id) async {
    final row = await (db.select(
      db.customLifts,
    )..where((lift) => lift.id.equals(id))).getSingleOrNull();
    if (row == null) return null;
    return _libraryLiftFromCustomRow(row);
  }

  /// Creates or refreshes a custom library entry when a free-typed name is logged.
  Future<LibraryLift> upsertCustomLiftByName({
    required String name,
    List<String> muscleGroups = const [],
    List<String> tags = const [],
    String equipment = '',
    String summary = '',
    bool isCardio = false,
    String iconKey = 'custom',
    List<String> instructions = const [],
    List<String> tips = const [],
    List<String> cues = const [],
    String tutorialUrl = '',
  }) async {
    final trimmed = name.trim();
    if (trimmed.isEmpty) {
      throw ArgumentError('Exercise name is required.');
    }
    final existing = await (db.select(
      db.customLifts,
    )..where((lift) => lift.name.lower().equals(trimmed.toLowerCase())))
        .getSingleOrNull();
    final stamp = nowStamp();
    if (existing != null) {
      return _libraryLiftFromCustomRow(existing);
    }
    final id = newCustomLiftId();
    final icon = iconKey.trim().isEmpty ? 'custom' : iconKey.trim();
    await db.into(db.customLifts).insert(
          CustomLiftsCompanion.insert(
            id: id,
            name: trimmed,
            muscleGroupsJson: Value(encodeStringListJson(muscleGroups)),
            tagsJson: Value(encodeStringListJson(tags)),
            equipment: Value(equipment),
            summary: Value(summary),
            isCardio: Value(isCardio),
            iconKey: Value(icon),
            instructionsJson: Value(encodeStringListJson(instructions)),
            tipsJson: Value(encodeStringListJson(tips)),
            cuesJson: Value(encodeStringListJson(cues)),
            tutorialUrl: Value(tutorialUrl.trim()),
            createdAt: stamp,
            updatedAt: stamp,
          ),
        );
    await _clearCustomLiftTombstone(id);
    _noteLocalWrite();
    return libraryLiftFromCustomRow(
      id: id,
      name: trimmed,
      muscleGroups: muscleGroups,
      tags: tags,
      equipment: equipment,
      summary: summary,
      isCardio: isCardio,
      iconKey: icon,
      instructions: instructions,
      tips: tips,
      cues: cues,
      tutorialUrl: tutorialUrl.trim(),
    );
  }

  Future<LibraryLift> saveCustomLift({
    String? id,
    required String name,
    required List<String> muscleGroups,
    required List<String> tags,
    required String equipment,
    String summary = '',
    required bool isCardio,
    String iconKey = 'custom',
    List<String> instructions = const [],
    List<String> tips = const [],
    List<String> cues = const [],
    String tutorialUrl = '',
  }) async {
    final trimmed = name.trim();
    if (trimmed.isEmpty) {
      throw ArgumentError('Exercise name is required.');
    }
    final stamp = nowStamp();
    final liftId = (id == null || id.trim().isEmpty)
        ? newCustomLiftId()
        : id.trim();
    final icon = iconKey.trim().isEmpty ? 'custom' : iconKey.trim();
    final url = tutorialUrl.trim();
    final existing = await (db.select(
      db.customLifts,
    )..where((lift) => lift.id.equals(liftId))).getSingleOrNull();
    if (existing == null) {
      await db.into(db.customLifts).insert(
            CustomLiftsCompanion.insert(
              id: liftId,
              name: trimmed,
              muscleGroupsJson: Value(encodeStringListJson(muscleGroups)),
              tagsJson: Value(encodeStringListJson(tags)),
              equipment: Value(equipment),
              summary: Value(summary),
              isCardio: Value(isCardio),
              iconKey: Value(icon),
              instructionsJson: Value(encodeStringListJson(instructions)),
              tipsJson: Value(encodeStringListJson(tips)),
              cuesJson: Value(encodeStringListJson(cues)),
              tutorialUrl: Value(url),
              createdAt: stamp,
              updatedAt: stamp,
            ),
          );
    } else {
      await (db.update(
        db.customLifts,
      )..where((lift) => lift.id.equals(liftId))).write(
        CustomLiftsCompanion(
          name: Value(trimmed),
          muscleGroupsJson: Value(encodeStringListJson(muscleGroups)),
          tagsJson: Value(encodeStringListJson(tags)),
          equipment: Value(equipment),
          summary: Value(summary),
          isCardio: Value(isCardio),
          iconKey: Value(icon),
          instructionsJson: Value(encodeStringListJson(instructions)),
          tipsJson: Value(encodeStringListJson(tips)),
          cuesJson: Value(encodeStringListJson(cues)),
          tutorialUrl: Value(url),
          updatedAt: Value(stamp),
        ),
      );
    }
    await _clearCustomLiftTombstone(liftId);
    _noteLocalWrite();
    return libraryLiftFromCustomRow(
      id: liftId,
      name: trimmed,
      muscleGroups: muscleGroups,
      tags: tags,
      equipment: equipment,
      summary: summary,
      isCardio: isCardio,
      iconKey: icon,
      instructions: instructions,
      tips: tips,
      cues: cues,
      tutorialUrl: url,
    );
  }

  Future<void> deleteCustomLift(String id) async {
    final trimmed = id.trim();
    if (trimmed.isEmpty) return;
    await (db.delete(
      db.customLifts,
    )..where((lift) => lift.id.equals(trimmed))).go();
    await db.into(db.deletedCustomLifts).insertOnConflictUpdate(
          DeletedCustomLiftsCompanion.insert(
            id: trimmed,
            deletedAt: nowStamp(),
          ),
        );
    _noteLocalWrite();
  }

  Future<void> _clearCustomLiftTombstone(String id) async {
    await (db.delete(
      db.deletedCustomLifts,
    )..where((row) => row.id.equals(id))).go();
  }

  Future<Map<String, String>> listCustomLiftTombstones() async {
    final rows = await db.select(db.deletedCustomLifts).get();
    return {for (final row in rows) row.id: row.deletedAt};
  }

  Future<List<Map<String, Object?>>> exportCustomLiftsMaps() async {
    final rows = await db.select(db.customLifts).get();
    return [for (final row in rows) customLiftToSyncMap(row)];
  }

  Future<Map<String, Map<String, Object?>>> allCustomLiftSyncMaps() async {
    final rows = await db.select(db.customLifts).get();
    return {for (final row in rows) row.id: customLiftToSyncMap(row)};
  }

  Future<void> upsertCustomLiftFromSyncMap(Map<String, Object?> raw) async {
    final companion = customLiftFromSyncMap(raw);
    if (companion == null) return;
    final id = companion.id.value;
    final existing = await (db.select(
      db.customLifts,
    )..where((lift) => lift.id.equals(id))).getSingleOrNull();
    if (existing == null) {
      await db.into(db.customLifts).insert(companion);
    } else {
      await (db.update(
        db.customLifts,
      )..where((lift) => lift.id.equals(id))).write(
        CustomLiftsCompanion(
          name: companion.name,
          muscleGroupsJson: companion.muscleGroupsJson,
          tagsJson: companion.tagsJson,
          equipment: companion.equipment,
          summary: companion.summary,
          isCardio: companion.isCardio,
          iconKey: companion.iconKey,
          instructionsJson: companion.instructionsJson,
          tipsJson: companion.tipsJson,
          cuesJson: companion.cuesJson,
          tutorialUrl: companion.tutorialUrl,
          updatedAt: companion.updatedAt,
        ),
      );
    }
    await _clearCustomLiftTombstone(id);
  }

  Future<void> applyRemoteCustomLiftDeletion(
    String id,
    String deletedAt,
  ) async {
    final trimmed = id.trim();
    if (trimmed.isEmpty) return;
    await (db.delete(
      db.customLifts,
    )..where((lift) => lift.id.equals(trimmed))).go();
    await db.into(db.deletedCustomLifts).insertOnConflictUpdate(
          DeletedCustomLiftsCompanion.insert(
            id: trimmed,
            deletedAt: deletedAt,
          ),
        );
  }

  /// Latest journal date per library id and lowercase name for "Recently used".
  Future<Map<String, String>> recentLiftUsage() async {
    final rows = await (db.select(db.exercises)
          ..orderBy([(row) => OrderingTerm.desc(row.dateKey)]))
        .get();
    final out = <String, String>{};
    for (final row in rows) {
      final date = row.dateKey;
      final libraryId = row.libraryId?.trim();
      if (libraryId != null &&
          libraryId.isNotEmpty &&
          !out.containsKey(libraryId)) {
        out[libraryId] = date;
      }
      final key = row.name.trim().toLowerCase();
      if (key.isNotEmpty && !out.containsKey(key)) {
        out[key] = date;
      }
    }
    return out;
  }

  /// Prepends one warmup set on a heavy compound that does not already have one.
  /// Existing warmups stay put, including plan warmups. [enabled] false returns
  /// [exercises] unchanged, so the setting never strips a warmup.
  Future<List<JournalExercise>> withPrescribedWarmup({
    required String dateKey,
    required List<JournalExercise> exercises,
    required bool enabled,
  }) async {
    if (!enabled) return exercises;
    final next = <JournalExercise>[];
    for (final exercise in exercises) {
      final sets = await _setsForNewExercise(
        name: exercise.name,
        libraryId: exercise.libraryId,
        dateKey: dateKey,
        sets: exercise.sets,
        isCircuit: exercise.isCircuit,
        isCardio: exercise.isCardio,
        prescribeWarmup: true,
      );
      next.add(
        exercise.copyWith(
          sets: [
            for (var index = 0; index < sets.length; index++)
              JournalSet(
                id: sets[index].id,
                sortOrder: index,
                reps: sets[index].reps,
                weight: sets[index].weight,
                durationSeconds: sets[index].durationSeconds,
                checked: sets[index].checked,
                isWarmup: sets[index].isWarmup,
                isDrop: sets[index].isDrop,
                difficulty: sets[index].difficulty,
              ),
          ],
        ),
      );
    }
    return next;
  }

  /// Links logged exercises to the library when names match exactly after normalization.
  Future<int> mergeExactLibraryMatches(Iterable<LibraryLift> catalogLifts) async {
    final index = LibraryNameIndex(catalogLifts);
    if (index.byId.isEmpty) return 0;

    var updated = 0;
    await db.transaction(() async {
      final exercises = await db.select(db.exercises).get();
      for (final row in exercises) {
        final match = index.matchName(row.name);
        if (match == null) continue;
        if (row.name == match.name && row.libraryId == match.id) continue;
        await (db.update(db.exercises)..where((e) => e.id.equals(row.id))).write(
          ExercisesCompanion(
            name: Value(match.name),
            libraryId: Value(match.id),
          ),
        );
        updated += 1;
        await _touchDay(row.dateKey);
      }
    });
    return updated;
  }

  Future<void> mergeExactLibraryMatchesFromCatalog() async {
    try {
      final catalog = await LiftBigCatalog.load();
      await mergeExactLibraryMatches(catalog.lifts);
    } catch (_) {
      // Catalog unavailable — skip silent merge.
    }
  }

  /// Append a set. When auto-fill is on, weight and reps come from prior
  /// working sets for that lift. Warmups are not part of that prediction.
  Future<JournalSet> addSet(String exerciseId, {bool isDrop = false}) async {
    if (exerciseId.isEmpty) {
      throw ArgumentError('Exercise is required.');
    }
    final exercise = await (db.select(
      db.exercises,
    )..where((row) => row.id.equals(exerciseId))).getSingleOrNull();
    if (exercise == null) {
      throw ArgumentError('Exercise not found.');
    }
    final fill = await _fillForNewSet(
      name: exercise.name,
      libraryId: exercise.libraryId,
      targetReps: exercise.targetReps,
      dateKey: exercise.dateKey,
      isCircuit: exercise.isCircuit,
      isCardio: exercise.isCardio,
    );
    return db.transaction(() async {
      final stillThere = await (db.select(
        db.exercises,
      )..where((row) => row.id.equals(exerciseId))).getSingleOrNull();
      if (stillThere == null) {
        throw ArgumentError('Exercise not found.');
      }
      final existing = await (db.select(
        db.workoutSets,
      )..where((row) => row.exerciseId.equals(exerciseId))).get();
      final sortOrder = existing.isEmpty
          ? 0
          : existing
                    .map((set) => set.sortOrder)
                    .reduce((a, b) => a > b ? a : b) +
                1;
      final id = newId();
      final ordered = [...existing]..sort((a, b) => a.sortOrder.compareTo(b.sortOrder));
      final previous = ordered.isEmpty ? null : ordered.last;
      var reps = previous != null ? previous.reps : '';
      var weight = previous != null ? previous.weight : (fill?.weight ?? '');
      if (isDrop && !stillThere.isCircuit) {
        // A drop is lighter than the set before it, and its reps are logged fresh.
        final lighter = lighterDropWeight(weight);
        if (lighter.isNotEmpty) weight = lighter;
        reps = '';
      }
      var duration = previous?.durationSeconds;
      if (stillThere.isCircuit) {
        if (reps.trim().isEmpty) reps = stillThere.targetReps ?? '';
        if (weight.trim().isEmpty) weight = stillThere.targetWeight ?? '';
        duration ??= stillThere.targetTimeSeconds;
      }
      await db.into(db.workoutSets).insert(
        WorkoutSetsCompanion.insert(
          id: id,
          exerciseId: exerciseId,
          sortOrder: sortOrder,
          reps: Value(reps),
          weight: Value(weight),
          durationSeconds: Value(duration),
          isDrop: Value(isDrop),
        ),
      );
      await _touchDay(stillThere.dateKey);
      return JournalSet(
        id: id,
        sortOrder: sortOrder,
        reps: reps,
        weight: weight,
        durationSeconds: duration,
        isDrop: isDrop,
      );
    });
  }

  /// Writes the predicted weight onto empty unchecked sets for [dateKey].
  ///
  /// Rep counts are left blank so the log can show the goal as a hint. When
  /// the lift has no checked sets and its working sets are still empty or
  /// still the programmed prescription, the same weight prediction is written
  /// onto the goal and those sets. A hand-edited goal and any set the lifter
  /// already changed are left alone. Returns how many sets changed, or 1 when
  /// only the goal changed. Does nothing when auto-fill is off.
  Future<int> prefillEmptySets(String dateKey) async {
    if (!await autoFillSetsEnabled()) return 0;
    final day = await getDay(dateKey);
    if (day == null) return 0;
    final history = historySetsFromDays(await allDays());
    final bodyWeightLbs = await storedBodyWeightLbs();
    final displayUnit = (await storedWeightUnit()) == WeightUnit.kg ? 'kg' : 'lb';
    var wrote = 0;
    for (final exercise in day.exercises) {
      if (exercise.isCircuit || exercise.isCardio) continue;
      final progression = progressionForUnloggedExercise(
        exerciseName: exercise.name,
        libraryId: exercise.libraryId,
        bodyWeightLbs: bodyWeightLbs,
        history: history,
        sets: [
          for (final set in exercise.sets)
            UnloggedSetSnapshot(
              reps: set.reps,
              weight: set.weight,
              checked: set.checked,
              isWarmup: set.isWarmup,
            ),
        ],
        targetReps: exercise.targetReps,
        targetWeight: exercise.targetWeight,
        prescribedReps: exercise.prescribedReps,
        prescribedWeight: exercise.prescribedWeight,
        prescribedSetCount: exercise.prescribedSetCount,
        excludeDateKey: dateKey,
        displayUnit: displayUnit,
      );
      if (progression != null) {
        wrote += await _writeUnloggedProgression(
          dateKey: dateKey,
          exercise: exercise,
          progression: progression,
        );
        continue;
      }
      final fill = loggedSetFill(
        exerciseName: exercise.name,
        libraryId: exercise.libraryId,
        bodyWeightLbs: bodyWeightLbs,
        history: history,
        currentTargetReps: exercise.targetReps,
        excludeDateKey: dateKey,
        displayUnit: displayUnit,
      );
      if (fill == null) continue;
      for (final set in exercise.sets) {
        if (set.isWarmup || set.checked) continue;
        if (set.reps.trim().isNotEmpty || set.weight.trim().isNotEmpty) {
          continue;
        }
        await updateSet(set.id, weight: fill.weight);
        wrote += 1;
      }
    }
    return wrote;
  }

  Future<int> _writeUnloggedProgression({
    required String dateKey,
    required JournalExercise exercise,
    required UnloggedProgression progression,
  }) async {
    final repsChanged =
        (exercise.targetReps ?? '').trim() != progression.targetReps.trim();
    final weightChanged = !storedWeightsMatch(
      exercise.targetWeight ?? '',
      progression.targetWeight,
    );
    if (repsChanged || weightChanged) {
      await (db.update(
        db.exercises,
      )..where((row) => row.id.equals(exercise.id))).write(
        ExercisesCompanion(
          targetReps: Value(_blankToNull(progression.targetReps)),
          targetWeight: Value(_blankToNull(progression.targetWeight)),
        ),
      );
      await _touchDay(dateKey);
    }
    var setsWrote = 0;
    for (final set in exercise.sets) {
      if (set.isWarmup || set.checked) continue;
      if (storedWeightsMatch(set.weight, progression.setWeight)) continue;
      await updateSet(set.id, weight: progression.setWeight);
      setsWrote += 1;
    }
    if (setsWrote > 0) return setsWrote;
    return (repsChanged || weightChanged) ? 1 : 0;
  }

  Future<void> updateTargetRestSeconds(String exerciseId, int seconds) async {
    if (exerciseId.isEmpty) {
      throw ArgumentError('Exercise is required.');
    }
    final clamped = clampAverageRestSeconds(seconds);
    await db.transaction(() async {
      final exercise = await (db.select(
        db.exercises,
      )..where((row) => row.id.equals(exerciseId))).getSingleOrNull();
      if (exercise == null) {
        throw ArgumentError('Exercise not found.');
      }
      await (db.update(
        db.exercises,
      )..where((row) => row.id.equals(exerciseId))).write(
        ExercisesCompanion(targetRestSeconds: Value(clamped)),
      );
      await _touchDay(exercise.dateKey);
    });
  }

  /// Updates only the fields that are passed. Other columns stay as stored.
  /// An empty [durationSeconds] clears the stored time.
  Future<void> updateSet(
    String setId, {
    String? reps,
    String? weight,
    String? durationSeconds,
    bool? checked,
    bool? isWarmup,
    String? difficulty,
    bool setDifficulty = false,
  }) async {
    if (setId.isEmpty) {
      throw ArgumentError('Set is required.');
    }
    await db.transaction(() async {
      final set = await (db.select(
        db.workoutSets,
      )..where((row) => row.id.equals(setId))).getSingleOrNull();
      if (set == null) {
        throw ArgumentError('Set not found.');
      }
      final exercise = await (db.select(
        db.exercises,
      )..where((row) => row.id.equals(set.exerciseId))).getSingleOrNull();
      await (db.update(
        db.workoutSets,
      )..where((row) => row.id.equals(setId))).write(
        WorkoutSetsCompanion(
          reps: reps == null ? const Value.absent() : Value(reps),
          weight: weight == null ? const Value.absent() : Value(weight),
          durationSeconds: durationSeconds == null
              ? const Value.absent()
              : Value(_blankToNull(durationSeconds)),
          checked: checked == null ? const Value.absent() : Value(checked),
          isWarmup: isWarmup == null ? const Value.absent() : Value(isWarmup),
          difficulty: setDifficulty
              ? Value(canonicalSetDifficulty(difficulty))
              : const Value.absent(),
        ),
      );
      if (exercise != null) await _touchDay(exercise.dateKey);
    });
  }

  /// Copies [weight] onto every later set of [exerciseId] that is not checked.
  ///
  /// Sets before [fromSetId] stay as they are. A set already marked done stays,
  /// including when it already has a number. [fromSetId] itself is not written.
  Future<void> propagateWeightToLaterSets({
    required String exerciseId,
    required String fromSetId,
    required String weight,
  }) async {
    if (exerciseId.isEmpty || fromSetId.isEmpty) {
      throw ArgumentError('Exercise and set are required.');
    }
    final stored = weight.trim();
    await db.transaction(() async {
      final exercise = await (db.select(
        db.exercises,
      )..where((row) => row.id.equals(exerciseId))).getSingleOrNull();
      final sets = await (db.select(
        db.workoutSets,
      )..where((row) => row.exerciseId.equals(exerciseId))).get();
      final ordered = [...sets]
        ..sort((a, b) => a.sortOrder.compareTo(b.sortOrder));
      final fromIndex = ordered.indexWhere((set) => set.id == fromSetId);
      if (fromIndex < 0) {
        throw ArgumentError('Set not found.');
      }
      var changed = false;
      for (var index = fromIndex + 1; index < ordered.length; index++) {
        final set = ordered[index];
        if (set.checked) continue;
        if (set.weight.trim() == stored) continue;
        await (db.update(
          db.workoutSets,
        )..where((row) => row.id.equals(set.id))).write(
          WorkoutSetsCompanion(weight: Value(stored)),
        );
        changed = true;
      }
      if (changed && exercise != null) await _touchDay(exercise.dateKey);
    });
  }

  /// Removes one set. The exercise stays, even if it has no sets left.
  Future<void> deleteSet(String setId) async {
    if (setId.isEmpty) return;
    await db.transaction(() async {
      final set = await (db.select(
        db.workoutSets,
      )..where((row) => row.id.equals(setId))).getSingleOrNull();
      if (set == null) return;
      final exercise = await (db.select(
        db.exercises,
      )..where((row) => row.id.equals(set.exerciseId))).getSingleOrNull();
      await (db.delete(
        db.workoutSets,
      )..where((row) => row.id.equals(setId))).go();
      if (exercise != null) await _touchDay(exercise.dateKey);
    });
  }

  /// Removes an exercise and its sets. The day row stays.
  Future<void> deleteExercise(String exerciseId) async {
    if (exerciseId.isEmpty) return;
    await db.transaction(() async {
      final exercise = await (db.select(
        db.exercises,
      )..where((row) => row.id.equals(exerciseId))).getSingleOrNull();
      if (exercise == null) return;
      await (db.delete(
        db.workoutSets,
      )..where((row) => row.exerciseId.equals(exerciseId))).go();
      await (db.delete(
        db.exercises,
      )..where((row) => row.id.equals(exerciseId))).go();
      await _touchDay(exercise.dateKey);
    });
  }

  /// Removes the day row, its exercises, and their sets, and records a tombstone.
  Future<void> deleteDay(String dateKey) async {
    if (!isValidDateKey(dateKey)) {
      throw ArgumentError('Date must look like YYYY-MM-DD.');
    }
    final stamp = nowStamp();
    await db.transaction(() async {
      await _deleteDayRows(dateKey);
      await _writeTombstone(dateKey, stamp);
    });
    _noteLocalWrite();
  }

  /// Swaps this exercise for another library lift.
  ///
  /// Checked sets stay logged. Unchecked sets drop the previous lift's reps
  /// and weight, a warmup is removed when the new lift does not qualify, and
  /// the rest are filled from the new name's history with today excluded.
  Future<void> replaceExercise({
    required String exerciseId,
    required String name,
    String? libraryId,
    required bool isCardio,
    required bool isCore,
  }) async {
    final trimmed = name.trim();
    if (exerciseId.isEmpty || trimmed.isEmpty) {
      throw ArgumentError('Exercise is required.');
    }
    final existing = await (db.select(
      db.exercises,
    )..where((row) => row.id.equals(exerciseId))).getSingleOrNull();
    if (existing == null) throw ArgumentError('Exercise not found.');
    final history = historySetsFromDays(await allDays());
    final bodyWeightLbs = await storedBodyWeightLbs();
    final displayUnit = (await storedWeightUnit()) == WeightUnit.kg ? 'kg' : 'lb';
    final nextLibraryId = _blankToNull(libraryId);
    final fill = isCardio
        ? null
        : loggedSetFill(
            exerciseName: trimmed,
            libraryId: nextLibraryId,
            bodyWeightLbs: bodyWeightLbs,
            history: history,
            currentTargetReps: existing.targetReps,
            excludeDateKey: existing.dateKey,
            displayUnit: displayUnit,
          );
    final qualifyingWarmup =
        !isCardio &&
        qualifiesForWarmupPrescription(trimmed, libraryId: nextLibraryId);
    await db.transaction(() async {
      final exercise = await (db.select(
        db.exercises,
      )..where((row) => row.id.equals(exerciseId))).getSingleOrNull();
      if (exercise == null) throw ArgumentError('Exercise not found.');
      final priorLibraryId = exercise.libraryId?.trim();
      final priorPreferred = decodeStringList(exercise.preferredSwapLibraryIds);
      final nextPreferred = <String>[
        if (priorLibraryId != null &&
            priorLibraryId.isNotEmpty &&
            priorLibraryId != nextLibraryId)
          priorLibraryId,
        for (final id in priorPreferred)
          if (id != nextLibraryId && id != priorLibraryId) id,
      ];
      await (db.update(db.exercises)..where((row) => row.id.equals(exerciseId)))
          .write(
        ExercisesCompanion(
          name: Value(trimmed),
          libraryId: Value(nextLibraryId),
          isCardio: Value(isCardio),
          isCore: Value(isCore && !isCardio),
          isCircuit: const Value(false),
          preferredSwapLibraryIds: Value(encodeStringList(nextPreferred)),
          targetWeight: Value(_blankToNull(isCardio ? null : fill?.weight)),
        ),
      );
      final sets = await (db.select(
        db.workoutSets,
      )..where((row) => row.exerciseId.equals(exerciseId))).get();
      final warmWeight = warmupWeightLbsFromWorking(fill?.weight ?? '') ?? '';
      for (final set in sets) {
        if (set.checked) continue;
        if (set.isWarmup && !qualifyingWarmup) {
          await (db.delete(
            db.workoutSets,
          )..where((row) => row.id.equals(set.id))).go();
          continue;
        }
        final reps = set.isWarmup ? (fill == null ? '' : '5') : '';
        final weight = set.isWarmup ? warmWeight : (fill?.weight ?? '');
        await (db.update(
          db.workoutSets,
        )..where((row) => row.id.equals(set.id))).write(
          WorkoutSetsCompanion(reps: Value(reps), weight: Value(weight)),
        );
      }
      await _touchDay(exercise.dateKey);
    });
  }

  /// Writes the workout name and the day's own notes. Blank text clears them.
  Future<void> updateDayHeader(
    String dateKey, {
    String? notes,
    String? workoutName,
    String? planName,
    String? workoutNotes,
    bool setNotes = false,
    bool setWorkoutName = false,
    bool setPlanName = false,
    bool setWorkoutNotes = false,
  }) async {
    if (!isValidDateKey(dateKey)) {
      throw ArgumentError('Date must look like YYYY-MM-DD.');
    }
    final stamp = nowStamp();
    await db.transaction(() async {
      final existing = await (db.select(
        db.days,
      )..where((day) => day.dateKey.equals(dateKey))).getSingleOrNull();
      if (existing == null) {
        await db.into(db.days).insert(
          DaysCompanion.insert(
            dateKey: dateKey,
            notes: Value(setNotes ? _blankToNull(notes) : null),
            workoutName: Value(setWorkoutName ? _blankToNull(workoutName) : null),
            planName: Value(setPlanName ? _blankToNull(planName) : null),
            workoutNotes: Value(
              setWorkoutNotes ? _blankToNull(workoutNotes) : null,
            ),
            updatedAt: stamp,
          ),
        );
        return;
      }
      await (db.update(db.days)..where((day) => day.dateKey.equals(dateKey)))
          .write(
        DaysCompanion(
          notes: setNotes ? Value(_blankToNull(notes)) : const Value.absent(),
          workoutName: setWorkoutName
              ? Value(_blankToNull(workoutName))
              : const Value.absent(),
          planName: setPlanName
              ? Value(_blankToNull(planName))
              : const Value.absent(),
          workoutNotes: setWorkoutNotes
              ? Value(_blankToNull(workoutNotes))
              : const Value.absent(),
          updatedAt: Value(stamp),
        ),
      );
    });
    await _clearTombstoneRow(dateKey);
    _noteLocalWrite();
  }

  Future<void> updateLoggedCalories(String exerciseId, String calories) async {
    if (exerciseId.isEmpty) return;
    await db.transaction(() async {
      final exercise = await (db.select(
        db.exercises,
      )..where((row) => row.id.equals(exerciseId))).getSingleOrNull();
      if (exercise == null) return;
      await (db.update(
        db.exercises,
      )..where((row) => row.id.equals(exerciseId))).write(
        ExercisesCompanion(loggedCalories: Value(_blankToNull(calories))),
      );
      await _touchDay(exercise.dateKey);
    });
  }

  /// Writes superset id, label, and order, and places the two lifts together.
  Future<void> linkSupersetPair({
    required String dateKey,
    required String firstExerciseId,
    required String secondExerciseId,
  }) async {
    final day = await getDay(dateKey);
    if (day == null) return;
    final next = linkExercisesAsSuperset(
      day.exercises,
      firstExerciseId,
      secondExerciseId,
    );
    if (identical(next, day.exercises)) return;
    await _writeSupersetLayout(dateKey, next);
  }

  Future<void> unlinkSuperset({
    required String dateKey,
    required String groupId,
  }) async {
    final day = await getDay(dateKey);
    if (day == null) return;
    final next = unlinkSupersetGroup(day.exercises, groupId);
    if (identical(next, day.exercises)) return;
    await _writeSupersetLayout(dateKey, next);
  }

  Future<void> swapSupersetOrder({
    required String dateKey,
    required String groupId,
  }) async {
    final day = await getDay(dateKey);
    if (day == null) return;
    final next = swapSupersetPairOrder(day.exercises, groupId);
    if (identical(next, day.exercises)) return;
    await _writeSupersetLayout(dateKey, next);
  }

  /// Goal text only. Set rows stay as they are.
  Future<void> updateExerciseTargets(
    String exerciseId, {
    String? targetReps,
    bool setTargetReps = false,
    String? targetWeight,
    bool setTargetWeight = false,
  }) async {
    if (exerciseId.isEmpty) return;
    await db.transaction(() async {
      final exercise = await (db.select(
        db.exercises,
      )..where((row) => row.id.equals(exerciseId))).getSingleOrNull();
      if (exercise == null) return;
      await (db.update(db.exercises)..where((row) => row.id.equals(exerciseId)))
          .write(
        ExercisesCompanion(
          targetReps: setTargetReps
              ? Value(_blankToNull(targetReps))
              : const Value.absent(),
          targetWeight: setTargetWeight
              ? Value(_blankToNull(targetWeight))
              : const Value.absent(),
        ),
      );
      await _touchDay(exercise.dateKey);
    });
  }

  Future<void> reorderExercises(String dateKey, List<String> idsInOrder) async {
    if (!isValidDateKey(dateKey) || idsInOrder.isEmpty) return;
    await db.transaction(() async {
      for (var index = 0; index < idsInOrder.length; index++) {
        await (db.update(db.exercises)..where(
              (exercise) =>
                  exercise.id.equals(idsInOrder[index]) &
                  exercise.dateKey.equals(dateKey),
            ))
            .write(ExercisesCompanion(sortOrder: Value(index)));
      }
      await _touchDay(dateKey);
    });
  }

  Future<void> _writeSupersetLayout(
    String dateKey,
    List<JournalExercise> exercises,
  ) async {
    await db.transaction(() async {
      for (var index = 0; index < exercises.length; index++) {
        final exercise = exercises[index];
        await (db.update(db.exercises)..where(
              (row) =>
                  row.id.equals(exercise.id) & row.dateKey.equals(dateKey),
            ))
            .write(
          ExercisesCompanion(
            sortOrder: Value(index),
            supersetGroupId: Value(_blankToNull(exercise.supersetGroupId)),
            supersetLabel: Value(_blankToNull(exercise.supersetLabel)),
            supersetOrder: Value(exercise.supersetOrder),
          ),
        );
      }
      await _touchDay(dateKey);
    });
  }

  Future<void> reorderSets(String exerciseId, List<String> idsInOrder) async {
    if (exerciseId.isEmpty || idsInOrder.isEmpty) return;
    await db.transaction(() async {
      final exercise = await (db.select(
        db.exercises,
      )..where((row) => row.id.equals(exerciseId))).getSingleOrNull();
      if (exercise == null) return;
      for (var index = 0; index < idsInOrder.length; index++) {
        await (db.update(db.workoutSets)..where(
              (set) =>
                  set.id.equals(idsInOrder[index]) &
                  set.exerciseId.equals(exerciseId),
            ))
            .write(WorkoutSetsCompanion(sortOrder: Value(index)));
      }
      await _touchDay(exercise.dateKey);
    });
  }

  /// Appends a structural copy onto [toKey]. The source day stays as it is.
  /// Returns false when there is nothing to copy.
  Future<bool> copyDay(String fromKey, String toKey) async {
    if (!isValidDateKey(fromKey) ||
        !isValidDateKey(toKey) ||
        fromKey == toKey) {
      return false;
    }
    final source = await getDay(fromKey);
    if (source == null || source.exercises.isEmpty) return false;
    final target = await getDay(toKey);
    final existing = target?.exercises ?? const <JournalExercise>[];
    final cloned = cloneExercisesForCopy(source.exercises);
    var order = 0;
    final merged = <JournalExercise>[
      for (final exercise in existing)
        exercise.copyWith(sortOrder: order++),
      for (final exercise in cloned) exercise.copyWith(sortOrder: order++),
    ];
    await replaceDay(
      JournalDay(
        dateKey: toKey,
        updatedAt: nowStamp(),
        notes: target?.notes,
        workoutName: target?.workoutName,
        planName: target?.planName,
        workoutNotes: target?.workoutNotes,
        exercises: merged,
      ),
    );
    return true;
  }

  /// Moves [fromKey] onto [toKey]. Swaps the two days when the target already
  /// has exercises. Returns `moved`, `swapped`, or null when there is nothing
  /// to move.
  Future<String?> moveDay(String fromKey, String toKey) async {
    if (!isValidDateKey(fromKey) ||
        !isValidDateKey(toKey) ||
        fromKey == toKey) {
      return null;
    }
    return db.transaction(() async {
      final source = await getDay(fromKey);
      if (source == null || source.exercises.isEmpty) return null;
      final target = await getDay(toKey);
      final swap = target != null && target.exercises.isNotEmpty;
      await _deleteDayRows(fromKey);
      await _deleteDayRows(toKey);
      final stamp = nowStamp();
      await _insertDay(
        JournalDay(
          dateKey: toKey,
          updatedAt: stamp,
          notes: source.notes,
          workoutName: source.workoutName,
          planName: source.planName,
          workoutNotes: source.workoutNotes,
          exercises: source.exercises,
        ),
      );
      if (!swap) {
        await _writeTombstone(fromKey, stamp);
        return 'moved';
      }
      await _insertDay(
        JournalDay(
          dateKey: fromKey,
          updatedAt: stamp,
          notes: target.notes,
          workoutName: target.workoutName,
          planName: target.planName,
          workoutNotes: target.workoutNotes,
          exercises: target.exercises,
        ),
      );
      return 'swapped';
    });
  }

  Future<void> _deleteDayRows(String dateKey) async {
    final existingExercises = await (db.select(
      db.exercises,
    )..where((exercise) => exercise.dateKey.equals(dateKey))).get();
    for (final exercise in existingExercises) {
      await (db.delete(
        db.workoutSets,
      )..where((set) => set.exerciseId.equals(exercise.id))).go();
    }
    await (db.delete(
      db.exercises,
    )..where((exercise) => exercise.dateKey.equals(dateKey))).go();
    await (db.delete(
      db.days,
    )..where((row) => row.dateKey.equals(dateKey))).go();
  }

  Future<void> _insertDay(JournalDay day) async {
    await _clearTombstoneRow(day.dateKey);
    await db.into(db.days).insert(
      DaysCompanion.insert(
        dateKey: day.dateKey,
        notes: Value(day.notes),
        isRestDay: Value(day.isRestDay),
        workoutName: Value(day.workoutName),
        planName: Value(day.planName),
        workoutNotes: Value(day.workoutNotes),
        chosenRestSeconds: Value(day.chosenRestSeconds),
        healthEnergyKcal: Value(day.healthEnergyKcal),
        updatedAt: day.updatedAt,
      ),
    );
    final usedExerciseIds = <String>{};
    for (final exercise in day.exercises) {
      final exerciseId = await _freshExerciseId(exercise.id, usedExerciseIds);
      await db.into(db.exercises).insert(
        ExercisesCompanion.insert(
          id: exerciseId,
          dateKey: day.dateKey,
          sortOrder: exercise.sortOrder,
          name: exercise.name,
          libraryId: Value(exercise.libraryId),
          notes: Value(exercise.notes),
          isCircuit: Value(exercise.isCircuit),
          isCardio: Value(exercise.isCardio),
          isCore: Value(exercise.isCore),
          targetDuration: Value(exercise.targetDuration),
          targetTimeSeconds: Value(exercise.targetTimeSeconds),
          targetDistance: Value(exercise.targetDistance),
          loggedCalories: Value(exercise.loggedCalories),
          targetReps: Value(exercise.targetReps),
          targetWeight: Value(exercise.targetWeight),
          supersetGroupId: Value(exercise.supersetGroupId),
          supersetLabel: Value(exercise.supersetLabel),
          supersetOrder: Value(exercise.supersetOrder),
          preferredSwapLibraryIds: Value(
            encodeStringList(exercise.preferredSwapLibraryIds),
          ),
          targetRestSeconds: Value(exercise.targetRestSeconds),
          prescribedReps: Value(exercise.prescribedReps),
          prescribedWeight: Value(exercise.prescribedWeight),
          prescribedSetCount: Value(exercise.prescribedSetCount),
        ),
      );
      final usedSetIds = <String>{};
      for (final set in exercise.sets) {
        final setId = await _freshSetId(set.id, usedSetIds);
        await db.into(db.workoutSets).insert(
          WorkoutSetsCompanion.insert(
            id: setId,
            exerciseId: exerciseId,
            sortOrder: set.sortOrder,
            reps: Value(set.reps),
            weight: Value(set.weight),
            durationSeconds: Value(set.durationSeconds),
            checked: Value(set.checked),
            isWarmup: Value(set.isWarmup),
            isDrop: Value(set.isDrop),
            difficulty: Value(canonicalSetDifficulty(set.difficulty)),
          ),
        );
      }
    }
    _noteLocalWrite();
  }

  Future<void> _touchDay(String dateKey) async {
    await (db.update(db.days)..where((day) => day.dateKey.equals(dateKey)))
        .write(DaysCompanion(updatedAt: Value(nowStamp())));
    _noteLocalWrite();
  }

  Future<void> _writeTombstone(String dateKey, String deletedAt) {
    return db.into(db.deletedDays).insertOnConflictUpdate(
      DeletedDaysCompanion.insert(dateKey: dateKey, deletedAt: deletedAt),
    );
  }

  Future<void> _clearTombstoneRow(String dateKey) {
    return (db.delete(db.deletedDays)
          ..where((row) => row.dateKey.equals(dateKey)))
        .go();
  }

  /// Drops a tombstone after a newer edit wins. Does not schedule a sync.
  Future<void> clearTombstone(String dateKey) => _clearTombstoneRow(dateKey);

  /// Stores a remote delete without scheduling another upload.
  Future<void> applyRemoteDeletion(String dateKey, String deletedAt) {
    return db.transaction(() async {
      await _deleteDayRows(dateKey);
      await _writeTombstone(dateKey, deletedAt);
    });
  }

  /// Returns false when the day already has exercises, so they are not wiped.
  Future<bool> setRestDay(String dateKey, {required bool rest}) async {
    if (!isValidDateKey(dateKey)) return false;
    final existingExercises = await (db.select(
      db.exercises,
    )..where((exercise) => exercise.dateKey.equals(dateKey))).get();
    if (rest && existingExercises.isNotEmpty) return false;
    final stamp = nowStamp();
    final existing = await (db.select(
      db.days,
    )..where((day) => day.dateKey.equals(dateKey))).getSingleOrNull();
    if (existing == null) {
      if (!rest) return true;
      await db
          .into(db.days)
          .insert(
            DaysCompanion.insert(
              dateKey: dateKey,
              isRestDay: const Value(true),
              updatedAt: stamp,
            ),
          );
      await _clearTombstoneRow(dateKey);
      _noteLocalWrite();
      return true;
    }
    await (db.update(db.days)..where((day) => day.dateKey.equals(dateKey)))
        .write(DaysCompanion(isRestDay: Value(rest), updatedAt: Value(stamp)));
    await _clearTombstoneRow(dateKey);
    _noteLocalWrite();
    return true;
  }

  /// Replaces each date present in the backup. Other local days stay put.
  ///
  /// One transaction so a multi-year journal commits together instead of
  /// once per day.
  Future<int> importBackup(ParsedBackup backup) async {
    final count = await db.transaction(() async {
      for (final day in backup.days) {
        await replaceDay(day);
      }
      if (backup.templatesJson != null) {
        await _put(SettingKeys.templatesJson, backup.templatesJson!);
      }
      if (backup.settingsJson != null) {
        await _put(SettingKeys.settingsJson, backup.settingsJson!);
      }
      if (backup.weightUnit != null) {
        await _put(SettingKeys.weightUnit, backup.weightUnit!);
      }
      if (backup.bodyWeightLbs != null) {
        await _put(SettingKeys.bodyWeightLbs, backup.bodyWeightLbs.toString());
      }
      if (backup.settingsUpdatedAt != null) {
        await _put(SettingKeys.settingsUpdatedAt, backup.settingsUpdatedAt!);
      }
      final preferences = backup.preferences;
      if (preferences != null) {
        for (final entry in preferences.entries) {
          if (!liftBigPreferenceBackupKeys.contains(entry.key)) continue;
          await _put(entry.key, entry.value);
        }
      }
      final customLifts = backup.customLifts;
      if (customLifts != null) {
        for (final raw in customLifts) {
          await upsertCustomLiftFromSyncMap(raw);
        }
      }
      return backup.days.length;
    });
    _noteLocalWrite();
    return count;
  }

  Future<bool> isSyncEnabled() async {
    return (await _get(SettingKeys.syncEnabled)) == 'true';
  }

  Future<void> setSyncEnabled(bool enabled) {
    return _put(SettingKeys.syncEnabled, enabled ? 'true' : 'false');
  }

  /// On unless the stored value is the word `false`.
  Future<bool> autoFillSetsEnabled() async {
    return autoFillSetsFromStored(await _get(SettingKeys.autoFillSets));
  }

  Future<void> setAutoFillSetsEnabled(bool enabled) {
    return _putSynced(SettingKeys.autoFillSets, enabled ? 'true' : 'false');
  }

  /// On unless the stored value is the word `false`.
  Future<bool> autoAdvanceWeightToRepsEnabled() async {
    return autoAdvanceWeightToRepsFromStored(
      await _get(SettingKeys.autoAdvanceWeightToReps),
    );
  }

  Future<void> setAutoAdvanceWeightToRepsEnabled(bool enabled) {
    return _putSynced(
      SettingKeys.autoAdvanceWeightToReps,
      enabled ? 'true' : 'false',
    );
  }

  /// Off unless the stored value is the word `true`.
  Future<bool> startTimerOnDone() async {
    return startTimerOnDoneFromStored(await _get(SettingKeys.startTimerOnDone));
  }

  Future<void> setStartTimerOnDone(bool enabled) {
    return _putSynced(SettingKeys.startTimerOnDone, enabled ? 'true' : 'false');
  }

  /// Off unless the stored value is the word `true`.
  Future<bool> saveRepsMarksSetDoneEnabled() async {
    return (await _get(SettingKeys.saveRepsMarksDone)) == 'true';
  }

  Future<void> setSaveRepsMarksSetDone(bool enabled) {
    return _putSynced(SettingKeys.saveRepsMarksDone, enabled ? 'true' : 'false');
  }

  /// Off until the lifter turns on per-set difficulty in Settings.
  Future<bool> logSetDifficultyEnabled() async {
    return logSetDifficultyFromStored(await _get(SettingKeys.logSetDifficulty));
  }

  Future<void> setLogSetDifficultyEnabled(bool enabled) {
    return _putSynced(SettingKeys.logSetDifficulty, enabled ? 'true' : 'false');
  }

  /// Off until the lifter turns on warmup sets for new barbell compounds.
  Future<bool> prescribeWarmupEnabled() async {
    return prescribeWarmupFromStored(await _get(SettingKeys.prescribeWarmup));
  }

  Future<void> setPrescribeWarmupEnabled(bool enabled) {
    return _putSynced(SettingKeys.prescribeWarmup, enabled ? 'true' : 'false');
  }

  /// JSON for the paste prompt builder choices. Null until the lifter picks one.
  Future<String?> pastePromptOptionsJson() => _get(SettingKeys.pastePromptOptions);

  Future<void> setPastePromptOptionsJson(String json) {
    return _put(SettingKeys.pastePromptOptions, json);
  }

  /// On unless the stored value is the word `false`.
  Future<bool> isWelcomeDismissed() async {
    return (await _get(SettingKeys.welcomeDismissed)) == 'true';
  }

  Future<void> setWelcomeDismissed() {
    return _put(SettingKeys.welcomeDismissed, 'true');
  }

  Future<bool> showPlateGraphicEnabled() async {
    return showPlateGraphicFromStored(await _get(SettingKeys.showPlateGraphic));
  }

  Future<void> setShowPlateGraphicEnabled(bool enabled) {
    return _putSynced(SettingKeys.showPlateGraphic, enabled ? 'true' : 'false');
  }

  /// 45 lb bar, or 35 when that plate-calculator preset is stored.
  Future<double> storedPlateBarLb() async {
    return standardBarLbFromStored(await _get(SettingKeys.plateBarLb));
  }

  Future<void> setPlateBarLb(double lbs) {
    final stored = standardBarLbFromStored(lbs.toString());
    return _putSynced(SettingKeys.plateBarLb, stored.toString());
  }

  /// Plans starred from the Plans tab. Local only, so they survive a restart.
  Future<Set<String>> favoritePlanIds() async {
    return favoritePlanIdsFromStored(await _get(SettingKeys.favoritePlanIds));
  }

  Future<void> saveFavoritePlanIds(Iterable<String> ids) {
    final unique = <String>{
      for (final id in ids)
        if (id.trim().isNotEmpty) id.trim(),
    };
    final sorted = unique.toList()..sort();
    return _putSynced(SettingKeys.favoritePlanIds, jsonEncode(sorted));
  }

  /// Lift-and-weight goals shown first on Progress Up Next.
  Future<List<CustomGoal>> customGoals() async {
    return customGoalsFromStored(await _get(SettingKeys.customGoalsJson));
  }

  Future<void> saveCustomGoals(List<CustomGoal> goals) {
    return _putSynced(
      SettingKeys.customGoalsJson,
      encodeCustomGoals(goals),
    );
  }

  Future<CustomGoal> addCustomGoal({
    required String lift,
    required double targetWeightLbs,
    String? libraryId,
    String? note,
  }) async {
    final name = lift.trim();
    if (name.isEmpty || targetWeightLbs <= 0) {
      throw ArgumentError('A custom goal needs a lift and a target weight.');
    }
    final trimmedNote = note?.trim() ?? '';
    final trimmedId = libraryId?.trim() ?? '';
    final goal = CustomGoal(
      id: newId(),
      lift: name,
      libraryId: trimmedId.isEmpty ? null : trimmedId,
      targetWeightLbs: targetWeightLbs,
      note: trimmedNote.isEmpty ? null : trimmedNote,
    );
    final goals = [...await customGoals(), goal];
    await saveCustomGoals(goals);
    return goal;
  }

  Future<CustomGoal?> updateCustomGoal({
    required String id,
    required String lift,
    required double targetWeightLbs,
    String? libraryId,
    String? note,
  }) async {
    final name = lift.trim();
    if (name.isEmpty || targetWeightLbs <= 0) {
      throw ArgumentError('A custom goal needs a lift and a target weight.');
    }
    final goals = await customGoals();
    final index = goals.indexWhere((goal) => goal.id == id);
    if (index < 0) return null;
    final trimmedNote = note?.trim() ?? '';
    final trimmedId = libraryId?.trim() ?? '';
    final updated = CustomGoal(
      id: id,
      lift: name,
      libraryId: trimmedId.isEmpty ? null : trimmedId,
      targetWeightLbs: targetWeightLbs,
      note: trimmedNote.isEmpty ? null : trimmedNote,
    );
    final next = [...goals]..[index] = updated;
    await saveCustomGoals(next);
    return updated;
  }

  Future<void> deleteCustomGoal(String id) async {
    final goals = await customGoals();
    await saveCustomGoals([
      for (final goal in goals)
        if (goal.id != id) goal,
    ]);
  }

  /// Temporary tester unlock. Only the exact stored word `true` counts.
  Future<bool> proTesterUnlockEnabled() async {
    return (await _get(SettingKeys.proTesterUnlock)) == 'true';
  }

  Future<void> setProTesterUnlock() {
    return _putSynced(SettingKeys.proTesterUnlock, 'true');
  }

  Future<double?> storedHeightInches() async {
    final raw = await _get(SettingKeys.heightInches);
    return sanitizeHeightInches(double.tryParse(raw?.trim() ?? ''));
  }

  Future<void> setHeightInches(double inches) {
    final sanitized = sanitizeHeightInches(inches);
    if (sanitized == null) return clearHeightInches();
    return _putSynced(SettingKeys.heightInches, sanitized.toString());
  }

  Future<void> clearHeightInches() {
    return _putSynced(SettingKeys.heightInches, '');
  }

  Future<void> setChosenRestSeconds(String dateKey, int seconds) async {
    if (!isValidDateKey(dateKey)) {
      throw ArgumentError('Date must look like YYYY-MM-DD.');
    }
    final clamped = seconds.clamp(5, 600);
    final stamp = nowStamp();
    await db.transaction(() async {
      final existing = await (db.select(
        db.days,
      )..where((day) => day.dateKey.equals(dateKey))).getSingleOrNull();
      if (existing == null) {
        await db.into(db.days).insert(
          DaysCompanion.insert(
            dateKey: dateKey,
            chosenRestSeconds: Value(clamped),
            updatedAt: stamp,
          ),
        );
        return;
      }
      await (db.update(db.days)..where((day) => day.dateKey.equals(dateKey)))
          .write(
        DaysCompanion(
          chosenRestSeconds: Value(clamped),
          updatedAt: Value(stamp),
        ),
      );
    });
    await _clearTombstoneRow(dateKey);
    _noteLocalWrite();
  }

  Future<Map<String, StoredHealthWrite>> loadHealthWorkoutWrites() async {
    final raw = await _get(SettingKeys.healthWorkoutWrites);
    if (raw == null || raw.trim().isEmpty) return {};
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return {};
      final writes = <String, StoredHealthWrite>{};
      for (final entry in decoded.entries) {
        final value = entry.value;
        if (value is! Map) continue;
        final uuid = '${value['uuid'] ?? ''}'.trim();
        if (uuid.isEmpty) continue;
        writes['${entry.key}'] = StoredHealthWrite(
          uuid: uuid,
          minutes: (value['minutes'] as num?)?.round() ?? 0,
          meters: (value['meters'] as num?)?.round() ?? 0,
          kcal: (value['kcal'] as num?)?.round() ?? -1,
        );
      }
      return writes;
    } catch (_) {
      return {};
    }
  }

  Future<void> saveHealthWorkoutWrites(Map<String, StoredHealthWrite> writes) {
    return _put(
      SettingKeys.healthWorkoutWrites,
      jsonEncode({
        for (final entry in writes.entries)
          entry.key: {
            'uuid': entry.value.uuid,
            'minutes': entry.value.minutes,
            'meters': entry.value.meters,
            'kcal': entry.value.kcal,
          },
      }),
    );
  }

  /// Anticipated working-set reps when Strength Prediction is on.
  /// Empty when the toggle is off or this lift has no history.
  Future<Map<String, String>> predictedRepsByExercise(String dateKey) async {
    if (!await autoFillSetsEnabled()) return {};
    final day = await getDay(dateKey);
    if (day == null) return {};
    final history = historySetsFromDays(await allDays());
    final displayUnit = (await storedWeightUnit()) == WeightUnit.kg ? 'kg' : 'lb';
    final reps = <String, String>{};
    for (final exercise in day.exercises) {
      if (exercise.isCardio || exercise.isCircuit) continue;
      final count = predictedRepCount(
        exerciseName: exercise.name,
        history: history,
        currentTargetReps: exercise.targetReps,
        excludeDateKey: dateKey,
        displayUnit: displayUnit,
      );
      if (count.isNotEmpty) reps[exercise.id] = count;
    }
    return reps;
  }

  Future<void> setHealthEnergyKcal(String dateKey, double? kcal) async {
    if (!isValidDateKey(dateKey)) return;
    final existing = await (db.select(
      db.days,
    )..where((day) => day.dateKey.equals(dateKey))).getSingleOrNull();
    if (existing == null) return;
    await (db.update(db.days)..where((day) => day.dateKey.equals(dateKey)))
        .write(DaysCompanion(healthEnergyKcal: Value(kcal)));
    await _clearTombstoneRow(dateKey);
    _noteLocalWrite();
  }

  /// Renames every logged spelling in [key] to [canonicalName].
  Future<int> mergeExerciseNameVariants({
    required String key,
    required String canonicalName,
    String? libraryId,
  }) async {
    final target = canonicalName.trim();
    if (target.isEmpty || key.isEmpty) return 0;
    var updated = 0;
    await db.transaction(() async {
      final rows = await db.select(db.exercises).get();
      for (final row in rows) {
        if (duplicateExerciseKey(row.name) != key) continue;
        final sameName = row.name == target;
        final sameLibrary = libraryId == null || row.libraryId == libraryId;
        if (sameName && sameLibrary) continue;
        await (db.update(db.exercises)..where((e) => e.id.equals(row.id))).write(
          ExercisesCompanion(
            name: Value(target),
            libraryId: libraryId == null
                ? const Value.absent()
                : Value(libraryId),
          ),
        );
        updated += 1;
        await _touchDay(row.dateKey);
      }
    });
    return updated;
  }

  /// Edits this day's set count, reps, and weight. The first edit stores the
  /// plan snapshot used by [revertExerciseGoal].
  ///
  /// When [writeTargetWeight] is true, that weight is written onto every
  /// unchecked set. A rep goal fills empty rep fields and leaves a count that
  /// is already entered. Pass [writeTargetWeight] false after a swap so the
  /// previous lift's weight is not put back.
  Future<void> updateExerciseGoal({
    required String exerciseId,
    required String? targetReps,
    required String? targetWeight,
    required int setCount,
    bool writeTargetWeight = true,
    bool overwriteSets = false,
    bool writeTargetTime = false,
    String? targetTimeSeconds,
  }) async {
    if (exerciseId.isEmpty) throw ArgumentError('Exercise is required.');
    final count = setCount.clamp(0, 30);
    final goalReps = (targetReps ?? '').trim();
    final goalWeight = (targetWeight ?? '').trim();
    await db.transaction(() async {
      final exercise = await (db.select(
        db.exercises,
      )..where((row) => row.id.equals(exerciseId))).getSingleOrNull();
      if (exercise == null) throw ArgumentError('Exercise not found.');
      final sets = await (db.select(
        db.workoutSets,
      )..where((row) => row.exerciseId.equals(exerciseId))).get();
      final snapshotMissing =
          exercise.prescribedReps == null &&
          exercise.prescribedWeight == null &&
          exercise.prescribedSetCount == null;
      final weightForNew = writeTargetWeight
          ? goalWeight
          : (exercise.targetWeight ?? '');
      await (db.update(db.exercises)..where((row) => row.id.equals(exerciseId)))
          .write(
        ExercisesCompanion(
          targetReps: Value(_blankToNull(targetReps)),
          targetWeight: writeTargetWeight
              ? Value(_blankToNull(targetWeight))
              : const Value.absent(),
          prescribedReps: snapshotMissing
              ? Value(exercise.targetReps)
              : const Value.absent(),
          prescribedWeight: snapshotMissing
              ? Value(exercise.targetWeight)
              : const Value.absent(),
          prescribedSetCount: snapshotMissing
              ? Value(sets.length)
              : const Value.absent(),
          targetTimeSeconds: writeTargetTime
              ? Value(_blankToNull(targetTimeSeconds))
              : const Value.absent(),
        ),
      );
      await _matchSetCount(
        exerciseId: exerciseId,
        sets: sets,
        count: count,
        repsForNew: goalReps,
        weightForNew: weightForNew,
      );
      final refreshed = await (db.select(
        db.workoutSets,
      )..where((row) => row.exerciseId.equals(exerciseId))).get();
      for (final set in refreshed) {
        if (overwriteSets) {
          await (db.update(
            db.workoutSets,
          )..where((row) => row.id.equals(set.id))).write(
            WorkoutSetsCompanion(
              reps: Value(goalReps),
              weight: writeTargetWeight ? Value(goalWeight) : const Value.absent(),
              durationSeconds: writeTargetTime
                  ? Value(_blankToNull(targetTimeSeconds))
                  : const Value.absent(),
            ),
          );
          continue;
        }
        if (set.checked) continue;
        final replaceReps = _replaceEmptyRepField(set.reps, goalReps);
        if (!replaceReps && !writeTargetWeight) continue;
        await (db.update(
          db.workoutSets,
        )..where((row) => row.id.equals(set.id))).write(
          WorkoutSetsCompanion(
            reps: replaceReps ? Value(goalReps) : const Value.absent(),
            weight: writeTargetWeight
                ? Value(goalWeight)
                : const Value.absent(),
          ),
        );
      }
      await _touchDay(exercise.dateKey);
    });
  }

  /// Marks or clears the circuit flag. Consecutive circuit lifts are one block.
  Future<void> setExerciseCircuit(String exerciseId, bool isCircuit) async {
    if (exerciseId.isEmpty) return;
    final exercise = await (db.select(
      db.exercises,
    )..where((row) => row.id.equals(exerciseId))).getSingleOrNull();
    if (exercise == null) return;
    await (db.update(db.exercises)..where((row) => row.id.equals(exerciseId)))
        .write(ExercisesCompanion(isCircuit: Value(isCircuit)));
    await _touchDay(exercise.dateKey);
  }

  /// Replaces unchecked working sets with [sets]. Warmups and checked sets stay.
  Future<void> replaceWorkingSets({
    required String exerciseId,
    required List<({String reps, String weight, bool isDrop})> sets,
    String? targetReps,
    String? targetWeight,
  }) async {
    if (exerciseId.isEmpty) throw ArgumentError('Exercise is required.');
    await db.transaction(() async {
      final exercise = await (db.select(
        db.exercises,
      )..where((row) => row.id.equals(exerciseId))).getSingleOrNull();
      if (exercise == null) throw ArgumentError('Exercise not found.');
      final existing = await (db.select(
        db.workoutSets,
      )..where((row) => row.exerciseId.equals(exerciseId))).get();
      final open = [
        for (final set in existing)
          if (!set.isWarmup && !set.checked) set,
      ];
      for (final set in open) {
        await (db.delete(db.workoutSets)..where((row) => row.id.equals(set.id))).go();
      }
      final kept = [
        for (final set in existing)
          if (set.isWarmup || set.checked) set,
      ]..sort((a, b) => a.sortOrder.compareTo(b.sortOrder));
      var order = kept.isEmpty ? 0 : kept.last.sortOrder + 1;
      for (final set in sets) {
        await db.into(db.workoutSets).insert(
          WorkoutSetsCompanion.insert(
            id: newId(),
            exerciseId: exerciseId,
            sortOrder: order,
            reps: Value(set.reps),
            weight: Value(set.weight),
            isDrop: Value(set.isDrop),
          ),
        );
        order += 1;
      }
      await (db.update(db.exercises)..where((row) => row.id.equals(exerciseId)))
          .write(
        ExercisesCompanion(
          targetReps: Value(_blankToNull(targetReps)),
          targetWeight: Value(_blankToNull(targetWeight)),
        ),
      );
      await _touchDay(exercise.dateKey);
    });
  }

  /// Restores the snapshot from the first goal edit. Logged sets stay.
  Future<void> revertExerciseGoal(String exerciseId) async {
    if (exerciseId.isEmpty) return;
    await db.transaction(() async {
      final exercise = await (db.select(
        db.exercises,
      )..where((row) => row.id.equals(exerciseId))).getSingleOrNull();
      if (exercise == null || exercise.prescribedSetCount == null) return;
      final sets = await (db.select(
        db.workoutSets,
      )..where((row) => row.exerciseId.equals(exerciseId))).get();
      await (db.update(db.exercises)..where((row) => row.id.equals(exerciseId)))
          .write(
        ExercisesCompanion(
          targetReps: Value(exercise.prescribedReps),
          targetWeight: Value(exercise.prescribedWeight),
        ),
      );
      await _matchSetCount(
        exerciseId: exerciseId,
        sets: sets,
        count: exercise.prescribedSetCount!,
        repsForNew: exercise.prescribedReps ?? '',
        weightForNew: exercise.prescribedWeight ?? '',
      );
      await _touchDay(exercise.dateKey);
    });
  }

  /// Writes a watch message onto the stored day. True when a set was completed.
  Future<bool> persistCompanionMessage(CompanionMessage message) async {
    final day = await getDay(message.dateKey);
    if (day == null) return false;
    final next = applyCompanionMessage(day, message);
    if (identical(next, day)) return false;
    final exercise = next.exercises
        .where((item) => item.id == message.exerciseId)
        .firstOrNull;
    if (exercise == null) return false;
    await db.transaction(() async {
      final existing = await (db.select(
        db.workoutSets,
      )..where((row) => row.exerciseId.equals(exercise.id))).get();
      final existingIds = existing.map((set) => set.id).toSet();
      for (final set in exercise.sets) {
        if (existingIds.contains(set.id)) {
          await (db.update(db.workoutSets)..where((row) => row.id.equals(set.id)))
              .write(
            WorkoutSetsCompanion(
              reps: Value(set.reps),
              weight: Value(set.weight),
              checked: Value(set.checked),
            ),
          );
        } else {
          await db.into(db.workoutSets).insert(
            WorkoutSetsCompanion.insert(
              id: set.id,
              exerciseId: exercise.id,
              sortOrder: set.sortOrder,
              reps: Value(set.reps),
              weight: Value(set.weight),
              checked: Value(set.checked),
              isWarmup: Value(set.isWarmup),
              isDrop: Value(set.isDrop),
              durationSeconds: Value(set.durationSeconds),
            ),
          );
        }
      }
      await _touchDay(day.dateKey);
    });
    return message.isCompleteSet;
  }

  Future<RestTimerSnapshot?> loadRestTimerState() async {
    return RestTimerSnapshot.fromJsonString(
      await _get(SettingKeys.restTimerState),
    );
  }

  Future<void> saveRestTimerState(RestTimerSnapshot snapshot) {
    return _put(SettingKeys.restTimerState, snapshot.encode());
  }

  Future<void> clearRestTimerState() {
    return _put(SettingKeys.restTimerState, '');
  }

  /// True when the user last parked the rest timer on the Lift tab.
  Future<bool> loadRestTimerAnchored() async {
    return (await _get(SettingKeys.restTimerChrome)) == 'anchored';
  }

  Future<void> saveRestTimerAnchored(bool anchored) {
    return _putSynced(
      SettingKeys.restTimerChrome,
      anchored ? 'anchored' : 'floating',
    );
  }

  Future<WatchCompanionSettings> loadWatchCompanionSettings() async {
    return WatchCompanionSettings(
      apple: boolSettingFromStored(
        await _get(SettingKeys.watchApple),
        defaultValue: true,
      ),
      garmin: boolSettingFromStored(
        await _get(SettingKeys.watchGarmin),
        defaultValue: true,
      ),
      samsung: boolSettingFromStored(
        await _get(SettingKeys.watchSamsung),
        defaultValue: false,
      ),
    );
  }

  Future<void> saveWatchCompanionSettings(WatchCompanionSettings settings) {
    return _putManySynced({
      SettingKeys.watchApple: settings.apple ? 'true' : 'false',
      SettingKeys.watchGarmin: settings.garmin ? 'true' : 'false',
      SettingKeys.watchSamsung: settings.samsung ? 'true' : 'false',
    });
  }

  Future<WeightUnit> storedWeightUnit() async {
    return weightUnitFromStored(await _get(SettingKeys.weightUnit));
  }

  Future<void> setWeightUnit(WeightUnit unit) {
    return _putSynced(SettingKeys.weightUnit, unit == WeightUnit.kg ? 'kg' : 'lb');
  }

  Future<String?> loadColorThemeId() {
    return _get(SettingKeys.colorThemeId);
  }

  Future<void> setColorThemeId(String id) {
    return _putSynced(SettingKeys.colorThemeId, id.trim());
  }

  Future<ActivePlanSchedule?> loadActivePlanSchedule() async {
    return ActivePlanSchedule.decode(await _get(SettingKeys.activePlanSchedule));
  }

  Future<void> saveActivePlanSchedule(ActivePlanSchedule? schedule) {
    if (schedule == null) {
      return _putSynced(SettingKeys.activePlanSchedule, '');
    }
    return _putSynced(SettingKeys.activePlanSchedule, schedule.encode());
  }

  Future<DistanceUnit> storedDistanceUnit() async {
    return distanceUnitFromStored(await _get(SettingKeys.distanceUnit));
  }

  Future<void> setDistanceUnit(DistanceUnit unit) {
    return _putSynced(SettingKeys.distanceUnit, unit == DistanceUnit.km ? 'km' : 'mi');
  }

  Future<int> storedAverageRestSeconds() async {
    final settings = await localCloudSettings();
    return resolveAverageRestSeconds(
      storedKeyValue: await _get(SettingKeys.averageRestSeconds),
      settingsJson: settings?.settingsJson,
    );
  }

  Future<void> setAverageRestSeconds(int seconds) {
    return _putSynced(
      SettingKeys.averageRestSeconds,
      '${clampAverageRestSeconds(seconds)}',
    );
  }

  Future<int> storedAverageLiftSeconds() async {
    final settings = await localCloudSettings();
    return resolveAverageLiftSeconds(
      storedKeyValue: await _get(SettingKeys.averageLiftSeconds),
      settingsJson: settings?.settingsJson,
    );
  }

  Future<void> setAverageLiftSeconds(int seconds) {
    return _putSynced(
      SettingKeys.averageLiftSeconds,
      '${clampAverageRestSeconds(seconds)}',
    );
  }

  Future<RestTimerAlertSettings> loadRestTimerAlertSettings() async {
    final sound = await _get(SettingKeys.restTimerSound);
    final vibration = await _get(SettingKeys.restTimerVibration);
    final notification = await _get(SettingKeys.restTimerNotification);
    final ring = await _get(SettingKeys.restTimerRingUntilStopped);
    final soundId = await _get(SettingKeys.restTimerSoundId);
    return RestTimerAlertSettings(
      soundEnabled: boolSettingFromStored(sound, defaultValue: true),
      vibrationEnabled: boolSettingFromStored(vibration, defaultValue: true),
      notificationEnabled: boolSettingFromStored(notification, defaultValue: true),
      ringUntilStopped: boolSettingFromStored(ring, defaultValue: false),
      soundId: RestTimerAlertSettings.canonicalSoundId(soundId),
    );
  }

  Future<void> saveRestTimerAlertSettings(RestTimerAlertSettings settings) {
    return _putManySynced({
      SettingKeys.restTimerSound: settings.soundEnabled ? 'true' : 'false',
      SettingKeys.restTimerVibration: settings.vibrationEnabled ? 'true' : 'false',
      SettingKeys.restTimerNotification: settings.notificationEnabled
          ? 'true'
          : 'false',
      SettingKeys.restTimerRingUntilStopped: settings.ringUntilStopped
          ? 'true'
          : 'false',
      SettingKeys.restTimerSoundId: RestTimerAlertSettings.canonicalSoundId(
        settings.soundId,
      ),
    });
  }

  Future<bool> appleHealthSyncEnabled() async {
    return (await _get(SettingKeys.appleHealthEnabled)) == 'true';
  }

  Future<void> setAppleHealthSyncEnabled(bool enabled) {
    return _putSynced(SettingKeys.appleHealthEnabled, enabled ? 'true' : 'false');
  }

  Future<void> setBodyWeightLbs(double lbs) {
    final sanitized = sanitizeBodyWeightLbs(lbs);
    if (sanitized == null) return clearBodyWeightLbs();
    return _putSynced(SettingKeys.bodyWeightLbs, sanitized.toString());
  }

  Future<void> clearBodyWeightLbs() {
    return _putSynced(SettingKeys.bodyWeightLbs, '');
  }

  Future<double?> storedMachineStartingWeightLbs(VariableMachineKind kind) async {
    final raw = await _get(_machineStartingWeightKey(kind));
    if (raw == null || raw.trim().isEmpty) return null;
    final parsed = double.tryParse(raw.trim());
    if (parsed == null || parsed <= 0) return null;
    return parsed;
  }

  Future<void> setMachineStartingWeightLbs(
    VariableMachineKind kind,
    double lbs,
  ) {
    return _putSynced(_machineStartingWeightKey(kind), lbs.toString());
  }

  Future<void> clearMachineStartingWeightLbs(VariableMachineKind kind) {
    return _putSynced(_machineStartingWeightKey(kind), '');
  }

  Future<DailyLiftReminderSettings> loadDailyLiftReminderSettings() async {
    final enabled =
        (await _get(SettingKeys.dailyLiftReminderEnabled)) == 'true';
    final storedTime = await _get(SettingKeys.dailyLiftReminderTime);
    final time = sanitizeReminderTimeHHmm(
      storedTime ?? dailyLiftReminderDefaultTime,
    );
    final days = decodeReminderWeekdays(
      await _get(SettingKeys.dailyLiftReminderDays),
    );
    final message = await _get(SettingKeys.dailyLiftReminderMessage);
    return DailyLiftReminderSettings(
      enabled: enabled,
      timeHHmm: time,
      weekdays: days,
      customMessage: message,
    );
  }

  Future<void> saveDailyLiftReminderSettings(
    DailyLiftReminderSettings settings,
  ) {
    return _putManySynced({
      SettingKeys.dailyLiftReminderEnabled: settings.enabled ? 'true' : 'false',
      SettingKeys.dailyLiftReminderTime: sanitizeReminderTimeHHmm(
        settings.timeHHmm,
      ),
      SettingKeys.dailyLiftReminderDays: encodeReminderWeekdays(
        settings.weekdays,
      ),
      SettingKeys.dailyLiftReminderMessage: settings.customMessage?.trim() ?? '',
    });
  }

  Future<LoggedSetFill?> _fillForNewSet({
    required String name,
    String? libraryId,
    required String? targetReps,
    required String dateKey,
    required bool isCircuit,
    required bool isCardio,
  }) async {
    if (isCircuit || isCardio) return null;
    if (!await autoFillSetsEnabled()) return null;
    return loggedSetFill(
      exerciseName: name,
      libraryId: libraryId,
      bodyWeightLbs: await storedBodyWeightLbs(),
      history: historySetsFromDays(await allDays()),
      currentTargetReps: targetReps,
      excludeDateKey: dateKey,
      displayUnit: (await storedWeightUnit()) == WeightUnit.kg ? 'kg' : 'lb',
    );
  }

  /// Body weight from Settings. Null when unset.
  Future<double?> storedBodyWeightLbs() async {
    final body = await _get(SettingKeys.bodyWeightLbs);
    if (body == null || body.trim().isEmpty) return null;
    final parsed = double.tryParse(body);
    if (parsed == null || parsed <= 0) return null;
    return parsed;
  }

  /// Notes for lifts on [day], keyed by exercise id on that day.
  Future<Map<String, List<PriorExerciseNote>>> priorNotesForDay(
    String excludeDateKey,
    List<JournalExercise> onDay,
  ) async {
    final byLibraryId = <String, List<PriorExerciseNote>>{};
    final byName = <String, List<PriorExerciseNote>>{};
    for (final day in await allDays()) {
      if (day.dateKey == excludeDateKey) continue;
      for (final exercise in day.exercises) {
        final note = exercise.notes?.trim();
        if (note == null || note.isEmpty) continue;
        final entry = PriorExerciseNote(dateKey: day.dateKey, text: note);
        final libraryId = exercise.libraryId?.trim();
        if (libraryId != null && libraryId.isNotEmpty) {
          byLibraryId.putIfAbsent(libraryId, () => []).add(entry);
        } else {
          byName
              .putIfAbsent(exercise.name.trim().toLowerCase(), () => [])
              .add(entry);
        }
      }
    }
    for (final list in [...byLibraryId.values, ...byName.values]) {
      list.sort((a, b) => b.dateKey.compareTo(a.dateKey));
    }
    final out = <String, List<PriorExerciseNote>>{};
    for (final exercise in onDay) {
      final libraryId = exercise.libraryId?.trim();
      final notes = libraryId != null && libraryId.isNotEmpty
          ? byLibraryId[libraryId]
          : byName[exercise.name.trim().toLowerCase()];
      if (notes != null && notes.isNotEmpty) {
        out[exercise.id] = notes;
      }
    }
    return out;
  }

  Future<void> updateExerciseNotes(String exerciseId, String notes) async {
    if (exerciseId.isEmpty) return;
    await db.transaction(() async {
      final exercise = await (db.select(
        db.exercises,
      )..where((row) => row.id.equals(exerciseId))).getSingleOrNull();
      if (exercise == null) return;
      await (db.update(db.exercises)..where((row) => row.id.equals(exerciseId)))
          .write(
        ExercisesCompanion(
          notes: Value(_blankToNull(notes)),
        ),
      );
      await _touchDay(exercise.dateKey);
    });
  }

  Future<String> exportBackupJson() async {
    final days = await allDays();
    final body = await storedBodyWeightLbs();
    final unit = await storedWeightUnit();
    return encodeLiftBigBackup(
      days: days,
      templatesJson: await _get(SettingKeys.templatesJson),
      settingsJson: await _get(SettingKeys.settingsJson),
      weightUnit: unit == WeightUnit.kg ? 'kg' : 'lb',
      bodyWeightLbs: body,
      preferences: await _preferenceBackup(),
      customLifts: await exportCustomLiftsMaps(),
    );
  }

  /// Saved plans, Pro unlock, and settings. The live rest countdown and
  /// sign-in secrets are left out. Theme, height, body weight, both units,
  /// and the other settings switches are the values the app is already using,
  /// including defaults when that row was never written.
  Future<Map<String, String>> _preferenceBackup() async {
    final settingsJson = await _get(SettingKeys.settingsJson);
    final out = <String, String>{};
    for (final key in liftBigPreferenceBackupKeys) {
      final value = _effectivePreferenceBackupValue(
        key,
        await _get(key),
        settingsJson: settingsJson,
      );
      if (value == null) continue;
      out[key] = value;
    }
    return out;
  }

  /// Reads the saved-plan payload even when cloud settings were never stamped.
  Future<String?> templatesJson() => _get(SettingKeys.templatesJson);

  /// Writes `templates_json` and stamps settings so Custom Plans can read it.
  Future<void> saveTemplatesJson(String raw) {
    return _putSynced(SettingKeys.templatesJson, raw);
  }

  Future<CloudSettings?> localCloudSettings() async {
    final updatedAt = await _get(SettingKeys.settingsUpdatedAt);
    if (updatedAt == null || updatedAt.isEmpty) return null;
    final settingsJson = await _get(SettingKeys.settingsJson);
    final preferences = <String, String>{};
    for (final key in cloudSyncedPreferenceKeys) {
      final value = _effectivePreferenceBackupValue(
        key,
        await _get(key),
        settingsJson: settingsJson,
      );
      if (value == null) continue;
      preferences[key] = value;
    }
    final bodyRaw = preferences[SettingKeys.bodyWeightLbs];
    return CloudSettings(
      updatedAt: updatedAt,
      weightUnit: preferences[SettingKeys.weightUnit],
      bodyWeightLbs: bodyRaw == null || bodyRaw.isEmpty
          ? null
          : double.tryParse(bodyRaw),
      templatesJson: await _get(SettingKeys.templatesJson),
      settingsJson: settingsJson,
      preferences: preferences,
    );
  }

  /// Copies account preferences that this phone has never stored.
  /// A newer local stamp, such as the rest-timer position, must not wipe
  /// height, body weight, or the theme that already live on the account.
  /// Returns true when at least one key was written. Does not move the stamp.
  Future<bool> fillUnsetCloudPreferences(CloudSettings remote) async {
    final incoming = Map<String, String>.from(remote.preferences);
    if (remote.weightUnit != null &&
        !incoming.containsKey(SettingKeys.weightUnit)) {
      incoming[SettingKeys.weightUnit] = remote.weightUnit!;
    }
    if (remote.bodyWeightLbs != null &&
        !incoming.containsKey(SettingKeys.bodyWeightLbs)) {
      incoming[SettingKeys.bodyWeightLbs] = remote.bodyWeightLbs.toString();
    }
    if (remote.templatesJson != null &&
        remote.templatesJson!.isNotEmpty &&
        !incoming.containsKey(SettingKeys.templatesJson)) {
      incoming[SettingKeys.templatesJson] = remote.templatesJson!;
    }
    var wrote = false;
    for (final entry in incoming.entries) {
      if (!cloudSyncedPreferenceKeys.contains(entry.key)) continue;
      if (entry.value.isEmpty) continue;
      if (await _get(entry.key) != null) continue;
      await _put(entry.key, entry.value);
      wrote = true;
    }
    final settingsJson = remote.settingsJson;
    if (settingsJson != null &&
        settingsJson.isNotEmpty &&
        await _get(SettingKeys.settingsJson) == null) {
      await _put(SettingKeys.settingsJson, settingsJson);
      wrote = true;
    }
    return wrote;
  }

  Future<void> applyCloudSettings(CloudSettings settings) async {
    await _put(SettingKeys.settingsUpdatedAt, settings.updatedAt);
    final keys = settings.preferences.keys.toList()..sort();
    for (final key in keys) {
      if (!cloudSyncedPreferenceKeys.contains(key)) continue;
      final incoming = settings.preferences[key]!;
      if (_isBodyMeasurement(key) && incoming.trim().isEmpty) {
        final existing = await _get(key);
        if (existing != null && existing.trim().isNotEmpty) continue;
      }
      await _put(key, incoming);
    }
    if (settings.weightUnit != null &&
        !settings.preferences.containsKey(SettingKeys.weightUnit)) {
      await _put(SettingKeys.weightUnit, settings.weightUnit!);
    }
    if (settings.bodyWeightLbs != null &&
        !settings.preferences.containsKey(SettingKeys.bodyWeightLbs)) {
      await _put(
        SettingKeys.bodyWeightLbs,
        settings.bodyWeightLbs.toString(),
      );
    }
    if (settings.templatesJson != null &&
        !settings.preferences.containsKey(SettingKeys.templatesJson)) {
      await _put(SettingKeys.templatesJson, settings.templatesJson!);
    }
    if (settings.settingsJson != null) {
      await _put(SettingKeys.settingsJson, settings.settingsJson!);
    }
  }

  /// Writes height or body weight from [settings] when this phone's copy is blank.
  Future<bool> keepStoredBodyMeasurements(CloudSettings settings) async {
    var wrote = false;
    for (final key in [SettingKeys.heightInches, SettingKeys.bodyWeightLbs]) {
      final incoming = settings.preferences[key];
      if (incoming == null || incoming.trim().isEmpty) continue;
      final existing = await _get(key);
      if (existing != null && existing.trim().isNotEmpty) continue;
      await _put(key, incoming);
      wrote = true;
    }
    return wrote;
  }

  bool _isBodyMeasurement(String key) {
    return key == SettingKeys.heightInches || key == SettingKeys.bodyWeightLbs;
  }

  Future<JournalDay> _hydrate(Day row) async {
    final exercises =
        await (db.select(db.exercises)
              ..where((exercise) => exercise.dateKey.equals(row.dateKey))
              ..orderBy([(exercise) => OrderingTerm.asc(exercise.sortOrder)]))
            .get();
    final ids = exercises.map((exercise) => exercise.id).toList();
    final sets = ids.isEmpty
        ? <WorkoutSet>[]
        : await (db.select(db.workoutSets)
                ..where((set) => set.exerciseId.isIn(ids))
                ..orderBy([(set) => OrderingTerm.asc(set.sortOrder)]))
              .get();
    final setsByExercise = <String, List<WorkoutSet>>{};
    for (final set in sets) {
      setsByExercise.putIfAbsent(set.exerciseId, () => []).add(set);
    }
    return JournalDay(
      dateKey: row.dateKey,
      notes: row.notes,
      isRestDay: row.isRestDay,
      workoutName: row.workoutName,
      planName: row.planName,
      workoutNotes: row.workoutNotes,
      chosenRestSeconds: row.chosenRestSeconds,
      healthEnergyKcal: row.healthEnergyKcal,
      updatedAt: row.updatedAt,
      exercises: [
        for (final exercise in exercises)
          JournalExercise(
            id: exercise.id,
            sortOrder: exercise.sortOrder,
            name: exercise.name,
            libraryId: exercise.libraryId,
            notes: exercise.notes,
            isCircuit: exercise.isCircuit,
            isCardio: exercise.isCardio,
            isCore: exercise.isCore,
            targetDuration: exercise.targetDuration,
            targetTimeSeconds: exercise.targetTimeSeconds,
            targetDistance: exercise.targetDistance,
            loggedCalories: exercise.loggedCalories,
            targetReps: exercise.targetReps,
            targetWeight: exercise.targetWeight,
            supersetGroupId: exercise.supersetGroupId,
            supersetLabel: exercise.supersetLabel,
            supersetOrder: exercise.supersetOrder,
            preferredSwapLibraryIds: decodeStringList(
              exercise.preferredSwapLibraryIds,
            ),
            targetRestSeconds: exercise.targetRestSeconds,
            prescribedReps: exercise.prescribedReps,
            prescribedWeight: exercise.prescribedWeight,
            prescribedSetCount: exercise.prescribedSetCount,
            sets: [
              for (final set in setsByExercise[exercise.id] ?? const [])
                JournalSet(
                  id: set.id,
                  sortOrder: set.sortOrder,
                  reps: set.reps,
                  weight: set.weight,
                  durationSeconds: set.durationSeconds,
                  checked: set.checked,
                  isWarmup: set.isWarmup,
                  isDrop: set.isDrop,
                  difficulty: canonicalSetDifficulty(set.difficulty),
                ),
            ],
          ),
      ],
    );
  }

  Future<String> _freshExerciseId(String preferred, Set<String> used) async {
    var id = preferred.isEmpty ? newId() : preferred;
    while (used.contains(id) || await _exerciseExists(id)) {
      id = newId();
    }
    used.add(id);
    return id;
  }

  Future<String> _freshSetId(String preferred, Set<String> used) async {
    var id = preferred.isEmpty ? newId() : preferred;
    while (used.contains(id) || await _setExists(id)) {
      id = newId();
    }
    used.add(id);
    return id;
  }

  Future<bool> _exerciseExists(String id) async {
    final row = await (db.select(
      db.exercises,
    )..where((e) => e.id.equals(id))).getSingleOrNull();
    return row != null;
  }

  Future<bool> _setExists(String id) async {
    final row = await (db.select(
      db.workoutSets,
    )..where((s) => s.id.equals(id))).getSingleOrNull();
    return row != null;
  }

  Future<String?> _get(String key) async {
    final row = await (db.select(
      db.localSettings,
    )..where((setting) => setting.key.equals(key))).getSingleOrNull();
    return row?.value;
  }

  Future<void> _put(String key, String value) {
    return db
        .into(db.localSettings)
        .insertOnConflictUpdate(
          LocalSettingsCompanion.insert(key: key, value: value),
        );
  }

  Future<void> _putSynced(String key, String value) async {
    await _put(key, value);
    await _stampSyncedSettings();
  }

  Future<void> _putManySynced(Map<String, String> values) async {
    for (final entry in values.entries) {
      await _put(entry.key, entry.value);
    }
    await _stampSyncedSettings();
  }

  Future<void> _stampSyncedSettings() async {
    await _put(SettingKeys.settingsUpdatedAt, nowStamp());
    _noteLocalWrite();
  }

  /// Adds one warmup to a heavy compound that does not already have one.
  /// [prescribeWarmup] false returns the sets unchanged, so a plan warmup is
  /// not removed when the setting is off.
  Future<List<JournalSet>> _setsForNewExercise({
  required String name,
  required String? libraryId,
  required String dateKey,
  required List<JournalSet> sets,
  required bool isCircuit,
  required bool isCardio,
  required bool prescribeWarmup,
}) async {
  final logged = sets.isEmpty
      ? [const JournalSet(id: '', sortOrder: 0, reps: '', weight: '')]
      : [...sets];
  if (!prescribeWarmup || isCardio || isCircuit) return logged;
  if (!qualifiesForWarmupPrescription(name, libraryId: libraryId)) return logged;
  if (logged.any((set) => set.isWarmup)) return logged;
  var working = '';
  for (final set in logged) {
    if (set.weight.trim().isNotEmpty) {
      working = set.weight;
      break;
    }
  }
  if (working.isEmpty) {
    final fill = await _fillForNewSet(
      name: name,
      libraryId: libraryId,
      targetReps: null,
      dateKey: dateKey,
      isCircuit: isCircuit,
      isCardio: isCardio,
    );
    working = fill?.weight ?? '';
  }
  return [
    JournalSet(
      id: '',
      sortOrder: 0,
      reps: '5',
      weight: warmupWeightLbsFromWorking(working) ?? '',
      isWarmup: true,
    ),
    ...logged,
  ];
}

Future<void> _matchSetCount({
  required String exerciseId,
  required List<WorkoutSet> sets,
  required int count,
  required String repsForNew,
  required String weightForNew,
}) async {
  final ordered = [...sets]..sort((a, b) => a.sortOrder.compareTo(b.sortOrder));
  final drop = <String>{};
  if (ordered.length > count) {
    var extra = ordered.length - count;
    for (final set in ordered.reversed) {
      if (extra <= 0) break;
      final logged = set.reps.trim().isNotEmpty || set.weight.trim().isNotEmpty;
      if (logged) continue;
      drop.add(set.id);
      extra -= 1;
    }
  }
  final kept = <WorkoutSet>[];
  for (final set in ordered) {
    if (!drop.contains(set.id)) {
      kept.add(set);
      continue;
    }
    await (db.delete(db.workoutSets)..where((row) => row.id.equals(set.id))).go();
  }
  if (kept.length >= count) return;
  final sort = kept.isEmpty
      ? 0
      : kept.map((set) => set.sortOrder).reduce((a, b) => a > b ? a : b) + 1;
  for (var index = 0; index < count - kept.length; index++) {
    await db.into(db.workoutSets).insert(
      WorkoutSetsCompanion.insert(
        id: newId(),
        exerciseId: exerciseId,
        sortOrder: sort + index,
        reps: Value(repsForNew),
        weight: Value(weightForNew),
      ),
    );
  }
  }
}

String? _blankToNull(String? value) {
  if (value == null) return null;
  final trimmed = value.trim();
  return trimmed.isEmpty ? null : trimmed;
}

/// A range goal replaces a blank or a stored range. A single count stays a hint.
bool _replaceEmptyRepField(String stored, String nextReps) {
  final next = nextReps.trim();
  if (next.isEmpty || RegExp(r'^\d+$').hasMatch(next)) return false;
  return !RegExp(r'^\d+$').hasMatch(stored.trim());
}
