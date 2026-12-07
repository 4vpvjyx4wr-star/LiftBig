import '../catalog/liftbig_catalog.dart';
import '../ids.dart';
import 'logged_day.dart';
import 'progressive_overload.dart';

/// Digits only, so the catalog value can be stored as logged reps.
bool isSingleRepCount(String raw) => RegExp(r'^\d+$').hasMatch(raw.trim());

/// A plain weight such as 135 or 62.5. Ranges and words stay on the goal.
bool isSingleWeight(String raw) =>
    RegExp(r'^\d+(?:[.,]\d+)?$').hasMatch(raw.trim());

/// About 20% lighter, rounded to the nearest 5. Blank when [weight] is not a number.
String lighterDropWeight(String weight) {
  final value = double.tryParse(weight.trim().replaceAll(',', '.'));
  if (value == null || value <= 0) return '';
  final lighter = (value * 0.8 / 5).round() * 5;
  if (lighter <= 0) return '';
  return '$lighter';
}

/// True when logged reps still hold a range such as 8-12 from an older assign.
bool storedRepsAreGoal(String raw) {
  final trimmed = raw.trim();
  if (trimmed.isEmpty || isSingleRepCount(trimmed)) return false;
  return RegExp(r'\d+\s*[-–]\s*\d+').hasMatch(trimmed);
}

class AssignedSet {
  const AssignedSet({required this.reps, required this.weight});

  final String reps;
  final String weight;
}

class AssignedPrescription {
  const AssignedPrescription({
    required this.targetReps,
    required this.targetWeight,
    required this.sets,
  });

  final String? targetReps;
  final String? targetWeight;
  final List<AssignedSet> sets;
}

class LoggedPlanSet {
  const LoggedPlanSet({
    required this.reps,
    required this.weight,
    this.isDrop = false,
  });

  final String reps;
  final String weight;
  final bool isDrop;
}

class LoggedPlanExercise {
  const LoggedPlanExercise({
    required this.targetReps,
    required this.targetWeight,
    required this.sets,
  });

  final String? targetReps;
  final String? targetWeight;
  final List<LoggedPlanSet> sets;
}

/// Circuits, drops, and ladders keep a row per set. Uniform work uses the goal.
bool keepCatalogSetRows({
  required bool isCircuit,
  required List<({String reps, String weight, bool isDrop})> sets,
}) {
  if (isCircuit || sets.any((set) => set.isDrop)) return true;
  final reps = {
    for (final set in sets)
      if (set.reps.trim().isNotEmpty) set.reps.trim(),
  };
  if (reps.length > 1) return true;
  final weights = {
    for (final set in sets)
      if (set.weight.trim().isNotEmpty) set.weight.trim(),
  };
  return weights.length > 1;
}

LoggedPlanExercise loggedPlanSets({
  required List<({String reps, String weight, bool isDrop})> sets,
  required bool keepEachSet,
  bool isCircuit = false,
}) {
  if (!keepEachSet) {
    final prescribed = prescriptionFromCatalogSets([
      for (final set in sets) (reps: set.reps, weight: set.weight),
    ]);
    return LoggedPlanExercise(
      targetReps: prescribed.targetReps,
      targetWeight: prescribed.targetWeight,
      sets: [
        for (final set in prescribed.sets)
          LoggedPlanSet(reps: set.reps, weight: set.weight),
      ],
    );
  }
  String? targetReps;
  String? targetWeight;
  for (final set in sets) {
    if (targetReps == null && set.reps.trim().isNotEmpty) {
      targetReps = set.reps.trim();
    }
    if (targetWeight == null && set.weight.trim().isNotEmpty) {
      targetWeight = set.weight.trim();
    }
  }
  // A ladder's rungs become the goal, one per working set, so the reps boxes
  // open empty instead of looking already logged. Circuits keep their rounds.
  final working = [
    for (final set in sets)
      if (!set.isDrop) set.reps.trim(),
  ];
  final ladder = !isCircuit &&
      working.length > 1 &&
      working.every(isSingleRepCount) &&
      working.toSet().length > 1;
  if (ladder) targetReps = working.join(', ');
  return LoggedPlanExercise(
    targetReps: targetReps,
    targetWeight: targetWeight,
    sets: [
      for (final set in sets)
        LoggedPlanSet(
          reps: isCircuit ? set.reps : (storedRepsAreGoal(set.reps) ? set.reps : ''),
          weight: isSingleWeight(set.weight)
              ? set.weight.replaceAll(',', '.')
              : set.weight.trim(),
          isDrop: set.isDrop,
        ),
    ],
  );
}

/// New group ids for one assignment, so a workout added twice to the same day
/// does not merge its supersets into one giant set.
Map<String, String> freshSupersetIds(Iterable<CatalogLift> lifts) {
  return {
    for (final lift in lifts)
      if (lift.supersetGroupId?.trim().isNotEmpty == true)
        lift.supersetGroupId!: '',
  }.map((key, _) => MapEntry(key, newId()));
}

LoggedPlanExercise loggedPlanFromLift(CatalogLift lift) {
  final rows = [
    for (final set in lift.sets)
      (reps: set.reps, weight: set.weight, isDrop: set.isDrop),
  ];
  return loggedPlanSets(
    sets: rows,
    keepEachSet: keepCatalogSetRows(isCircuit: lift.isCircuit, sets: rows),
    isCircuit: lift.isCircuit,
  );
}

/// Catalog reps and weight land on the lift goal. Logged reps stay empty.
AssignedPrescription prescriptionFromCatalogSets(
  List<({String reps, String weight})> sets,
) {
  final logged = <AssignedSet>[];
  String? targetReps;
  String? targetWeight;
  for (final set in sets) {
    final reps = set.reps.trim();
    final weight = set.weight.trim();
    if (targetReps == null && reps.isNotEmpty) targetReps = reps;
    if (targetWeight == null && weight.isNotEmpty) targetWeight = weight;
    logged.add(
      AssignedSet(
        reps: '',
        weight: isSingleWeight(weight) ? weight.replaceAll(',', '.') : '',
      ),
    );
  }
  return AssignedPrescription(
    targetReps: targetReps,
    targetWeight: targetWeight,
    sets: logged,
  );
}

/// Goal for the lift. A range left on any set counts when the goal column is empty.
String? exerciseGoalReps({
  required String? targetReps,
  required Iterable<String> storedReps,
}) {
  final goal = (targetReps ?? '').trim();
  if (goal.isNotEmpty) return goal;
  for (final stored in storedReps) {
    if (storedRepsAreGoal(stored)) return stored.trim();
  }
  return null;
}

/// Rungs of a ladder goal such as `12, 10, 8, 6`. Null for any other goal.
List<String>? ladderGoalRungs(String? targetReps) {
  final goal = (targetReps ?? '').trim();
  if (!goal.contains(',')) return null;
  final parts = [for (final part in goal.split(',')) part.trim()];
  if (parts.length < 2 || !parts.every(isSingleRepCount)) return null;
  return parts;
}

/// Goal shown for one set. A range left in the reps box counts as the goal.
/// For a ladder goal, [workingIndex] picks that set's rung.
String? goalRepsForSet({
  required String? targetReps,
  required String storedReps,
  int? workingIndex,
}) {
  final goal = (targetReps ?? '').trim();
  final rungs = ladderGoalRungs(goal);
  if (rungs != null && workingIndex != null) {
    return rungs[workingIndex.clamp(0, rungs.length - 1)];
  }
  if (goal.isNotEmpty) return goal;
  if (storedRepsAreGoal(storedReps)) return storedReps.trim();
  return null;
}

/// Reps box text. A stored range is not a logged count.
String loggedRepsField(String storedReps) {
  if (storedRepsAreGoal(storedReps)) return '';
  return storedReps;
}

/// Logged count only. [goalReps] is the ghost hint and is not written on open.
int? repSheetOpeningCount({
  required String loggedReps,
  required String? goalReps,
}) {
  final logged = loggedRepsField(loggedReps).trim();
  if (isSingleRepCount(logged)) return int.parse(logged);
  // [goalReps] is only the ghost hint, so an empty log does not open on a number.
  if (goalReps != null) return null;
  return null;
}

/// Null when the lifter did not pick a count, so Save writes nothing.
String? repSheetValueOnSave({required bool chose, required String pending}) {
  if (!chose) return null;
  final trimmed = pending.trim();
  if (!isSingleRepCount(trimmed)) return null;
  return trimmed;
}

/// Five rows at 44px. 8-12 opens on 12, 11, 10, 9, 8.
const double repSheetRowExtent = 44;
const int repSheetVisibleRows = 5;
const double repSheetViewportHeight = repSheetRowExtent * repSheetVisibleRows;

/// Inclusive goal band. Null for AMRAP and goals that are not a finite count.
({int min, int max})? repSheetGoalBand(String? goalReps) {
  final goal = (goalReps ?? '').trim();
  if (goal.isEmpty || isAmrap(goal)) return null;
  if (!RegExp(r'\d').hasMatch(goal)) return null;
  final range = parseRepRange(goal);
  if (range.min <= 0 || range.max <= 0 || range.max >= 9999) return null;
  if (range.min > range.max) return null;
  return (min: range.min, max: range.max);
}

/// Index in a high-to-low list (picker max at 0) that should sit on row one.
int? repSheetFiveRowAnchorIndex({
  required int pickerMax,
  required String? goalReps,
}) {
  final band = repSheetGoalBand(goalReps);
  if (band == null || pickerMax < 1) return null;
  if (band.max > pickerMax || band.max < 1) return null;
  return pickerMax - band.max;
}

/// The five counts visible on open, high to low, top of the range first.
List<String> repSheetOpeningWindow({
  required int pickerMax,
  required String? goalReps,
}) {
  final anchor = repSheetFiveRowAnchorIndex(
    pickerMax: pickerMax,
    goalReps: goalReps,
  );
  if (anchor == null) return const [];
  final options = [for (var reps = pickerMax; reps >= 1; reps--) '$reps'];
  if (anchor >= options.length) return const [];
  final end = anchor + repSheetVisibleRows;
  return options.sublist(anchor, end > options.length ? options.length : end);
}

/// Wheel and slider ceiling when a goal exists: five past the top of the range.
/// Null when the goal is not a finite count, so the sheet keeps its default.
int? repSheetGoalPickerMax(String? goalReps) {
  final goal = (goalReps ?? '').trim();
  if (goal.isEmpty || isAmrap(goal)) return null;
  if (!RegExp(r'\d').hasMatch(goal)) return null;
  final range = parseRepRange(goal);
  if (range.max <= 0 || range.max >= 9999) return null;
  return range.max + 5;
}

/// Edited rests are capped at 5:00. An untouched longer rest is returned as stored.
int restEditorValueOnSave({
  required int initialSeconds,
  required bool edited,
  required int pendingSeconds,
}) {
  if (!edited) return initialSeconds < 0 ? 0 : initialSeconds;
  return snapRestEditorSeconds(pendingSeconds);
}

const int restEditorMinSeconds = 5;
const int restEditorMaxSeconds = 300;

int snapRestEditorSeconds(int seconds) {
  final clamped = seconds.clamp(restEditorMinSeconds, restEditorMaxSeconds);
  final snapped =
      ((((clamped - restEditorMinSeconds) / 5).round()) * 5) +
      restEditorMinSeconds;
  return snapped.clamp(restEditorMinSeconds, restEditorMaxSeconds);
}

/// 30 seconds, then every 30 seconds through 5 minutes.
List<int> restEditorQuickPicks() {
  return [for (var seconds = 30; seconds <= restEditorMaxSeconds; seconds += 30) seconds];
}

/// Spoken label from one minute up. Shorter values stay a second count.
String restEditorDurationLabel(int seconds) {
  final safe = seconds < 0 ? 0 : seconds;
  if (safe >= 60) return formatRestDurationLabel(safe);
  return safe == 1 ? '1 second' : '$safe seconds';
}
