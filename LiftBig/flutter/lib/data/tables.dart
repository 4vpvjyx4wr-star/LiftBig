import 'package:drift/drift.dart';

/// One journal day, keyed by local `YYYY-MM-DD`.
@TableIndex(name: 'idx_days_updated_at', columns: {#updatedAt})
class Days extends Table {
  TextColumn get dateKey => text()();
  TextColumn get notes => text().nullable()();
  BoolColumn get isRestDay => boolean().withDefault(const Constant(false))();

  /// Session that was logged. Backup JSON still calls this `planName`.
  TextColumn get workoutName => text().nullable()();

  /// Plan (Vue folder) that [workoutName] belonged to.
  TextColumn get planName => text().nullable()();

  /// Coaching notes from that workout. Backup JSON still calls this `planNotes`.
  TextColumn get workoutNotes => text().nullable()();

  /// ISO-8601 timestamp. The newer value wins when merging with Firestore.
  TextColumn get updatedAt => text()();

  /// Rest length chosen on this day. Null uses the settings average.
  IntColumn get chosenRestSeconds => integer().nullable()();

  /// Active energy Apple Health or Health Connect reported for this day.
  RealColumn get healthEnergyKcal => real().nullable()();

  @override
  Set<Column<Object>> get primaryKey => {dateKey};
}

/// Exercises belonging to a day. Sets are separate rows.
@TableIndex(name: 'idx_exercises_date_key', columns: {#dateKey})
class Exercises extends Table {
  TextColumn get id => text()();
  TextColumn get dateKey =>
      text().references(Days, #dateKey, onDelete: KeyAction.cascade)();
  IntColumn get sortOrder => integer()();
  TextColumn get name => text()();
  TextColumn get libraryId => text().nullable()();
  TextColumn get notes => text().nullable()();
  BoolColumn get isCircuit => boolean().withDefault(const Constant(false))();
  BoolColumn get isCardio => boolean().withDefault(const Constant(false))();
  BoolColumn get isCore => boolean().withDefault(const Constant(false))();
  TextColumn get targetDuration => text().nullable()();
  TextColumn get targetTimeSeconds => text().nullable()();
  TextColumn get targetDistance => text().nullable()();
  TextColumn get loggedCalories => text().nullable()();
  TextColumn get targetReps => text().nullable()();
  TextColumn get targetWeight => text().nullable()();
  TextColumn get supersetGroupId => text().nullable()();
  TextColumn get supersetLabel => text().nullable()();
  IntColumn get supersetOrder => integer().nullable()();

  /// JSON array of library ids.
  TextColumn get preferredSwapLibraryIds => text().nullable()();
  IntColumn get targetRestSeconds => integer().nullable()();

  /// Snapshot of the plan goal before the first pencil edit on this day.
  TextColumn get prescribedReps => text().nullable()();
  TextColumn get prescribedWeight => text().nullable()();
  IntColumn get prescribedSetCount => integer().nullable()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

/// Logged sets. [weight] is pounds, kept as text to match the Vue backup.
@TableIndex(name: 'idx_sets_exercise_id', columns: {#exerciseId})
class WorkoutSets extends Table {
  @override
  String get tableName => 'sets';

  TextColumn get id => text()();
  TextColumn get exerciseId =>
      text().references(Exercises, #id, onDelete: KeyAction.cascade)();
  IntColumn get sortOrder => integer()();
  TextColumn get reps => text().withDefault(const Constant(''))();
  TextColumn get weight => text().withDefault(const Constant(''))();
  TextColumn get durationSeconds => text().nullable()();
  BoolColumn get checked => boolean().withDefault(const Constant(false))();
  BoolColumn get isWarmup => boolean().withDefault(const Constant(false))();

  /// A lighter set taken right after a working set.
  BoolColumn get isDrop => boolean().withDefault(const Constant(false))();

  /// Easy, Moderate, or Difficult. Null until the lifter rates the set.
  TextColumn get difficulty => text().nullable()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

/// A deleted or moved-away date. [deletedAt] is compared with the day's
/// `updatedAt`. The newer stamp wins. Schema version 5.
class DeletedDays extends Table {
  TextColumn get dateKey => text()();

  /// ISO-8601. Matches the Firestore tombstone `updatedAt`.
  TextColumn get deletedAt => text()();

  @override
  Set<Column<Object>> get primaryKey => {dateKey};
}

/// Small local key/value store for the sync switch, templates, and settings.
class LocalSettings extends Table {
  TextColumn get key => text()();
  TextColumn get value => text()();

  @override
  Set<Column<Object>> get primaryKey => {key};
}

/// User-authored lifts that live alongside the bundled catalog.
class CustomLifts extends Table {
  TextColumn get id => text()();
  TextColumn get name => text()();

  /// JSON array of muscle group keys (e.g. `["chest","triceps"]`).
  TextColumn get muscleGroupsJson => text().withDefault(const Constant('[]'))();

  /// JSON array of display tags (e.g. `["Compound","Push"]`).
  TextColumn get tagsJson => text().withDefault(const Constant('[]'))();

  TextColumn get equipment => text().withDefault(const Constant(''))();
  TextColumn get summary => text().withDefault(const Constant(''))();
  BoolColumn get isCardio => boolean().withDefault(const Constant(false))();

  /// One of: bodyweight, yoga, cardio, dumbbell, barbell, machine, sport,
  /// movement patterns, or custom.
  TextColumn get iconKey => text().withDefault(const Constant('custom'))();

  /// JSON arrays of coaching copy, matching bundled catalog lifts.
  TextColumn get instructionsJson =>
      text().withDefault(const Constant('[]'))();
  TextColumn get tipsJson => text().withDefault(const Constant('[]'))();
  TextColumn get cuesJson => text().withDefault(const Constant('[]'))();
  TextColumn get tutorialUrl => text().withDefault(const Constant(''))();

  /// ISO-8601 timestamps for sort / sync.
  TextColumn get createdAt => text()();
  TextColumn get updatedAt => text()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}

/// Soft-delete markers for synced custom lifts. Schema version 9.
class DeletedCustomLifts extends Table {
  TextColumn get id => text()();

  /// ISO-8601. Compared with the lift's `updatedAt` during sync merge.
  TextColumn get deletedAt => text()();

  @override
  Set<Column<Object>> get primaryKey => {id};
}
