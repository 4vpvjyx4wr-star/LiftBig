import 'dart:convert';
import 'dart:math' as math;

import '../date_key.dart';
import '../journal/progressive_overload.dart';
import '../model/journal_day.dart';
import 'exercise_forecast.dart';
import 'lift_progress.dart';

/// How many future sessions to step while looking for the target weight.
const int maxCustomGoalProjectionSteps = 400;

/// Recent sessions of the lift used to estimate how often it is trained.
const int recentLiftSessionsForFrequency = 8;

/// One user-set lift and weight target, stored as JSON in `local_settings`.
class CustomGoal {
  const CustomGoal({
    required this.id,
    required this.lift,
    required this.targetWeightLbs,
    this.libraryId,
    this.note,
  });

  final String id;
  final String lift;
  final String? libraryId;
  final double targetWeightLbs;
  final String? note;

  CustomGoal copyWith({
    String? lift,
    String? libraryId,
    double? targetWeightLbs,
    String? note,
    bool clearLibraryId = false,
    bool clearNote = false,
  }) {
    return CustomGoal(
      id: id,
      lift: lift ?? this.lift,
      libraryId: clearLibraryId ? null : (libraryId ?? this.libraryId),
      targetWeightLbs: targetWeightLbs ?? this.targetWeightLbs,
      note: clearNote ? null : (note ?? this.note),
    );
  }

  Map<String, Object?> toJson() {
    return {
      'id': id,
      'lift': lift,
      if ((libraryId ?? '').trim().isNotEmpty) 'libraryId': libraryId!.trim(),
      'targetWeightLbs': targetWeightLbs,
      if ((note ?? '').trim().isNotEmpty) 'note': note!.trim(),
    };
  }

  static CustomGoal? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final id = '${raw['id'] ?? ''}'.trim();
    final lift = '${raw['lift'] ?? ''}'.trim();
    final target = raw['targetWeightLbs'];
    final weight = target is num
        ? target.toDouble()
        : double.tryParse('$target'.trim());
    if (id.isEmpty || lift.isEmpty || weight == null || weight <= 0) {
      return null;
    }
    final libraryId = '${raw['libraryId'] ?? ''}'.trim();
    final note = '${raw['note'] ?? ''}'.trim();
    return CustomGoal(
      id: id,
      lift: lift,
      libraryId: libraryId.isEmpty ? null : libraryId,
      targetWeightLbs: weight,
      note: note.isEmpty ? null : note,
    );
  }
}

/// Goals stored as a JSON array. Blank or unreadable values are none.
List<CustomGoal> customGoalsFromStored(String? raw) {
  if (raw == null || raw.trim().isEmpty) return const [];
  try {
    final decoded = jsonDecode(raw);
    if (decoded is! List) return const [];
    return [
      for (final item in decoded)
        if (CustomGoal.fromJson(item) != null) CustomGoal.fromJson(item)!,
    ];
  } catch (_) {
    return const [];
  }
}

String encodeCustomGoals(List<CustomGoal> goals) {
  return jsonEncode([for (final goal in goals) goal.toJson()]);
}

/// Best working-set weight for [goal], or 0 when that lift has no history.
double currentWeightForCustomGoal(List<JournalDay> days, CustomGoal goal) {
  final sessions = collectSameLiftHistory(
    days,
    name: goal.lift,
    libraryId: goal.libraryId,
  );
  var best = 0.0;
  for (final session in sessions) {
    if (session.maxWeightLbs > best) best = session.maxWeightLbs;
  }
  return best;
}

class CustomGoalProgress {
  const CustomGoalProgress({required this.goal, required this.currentLbs});

  final CustomGoal goal;
  final double currentLbs;

  double get ratio {
    if (goal.targetWeightLbs <= 0) return 0;
    return (currentLbs / goal.targetWeightLbs).clamp(0.0, 1.0).toDouble();
  }

  bool get reached => currentLbs >= goal.targetWeightLbs;
}

CustomGoalProgress customGoalProgress(List<JournalDay> days, CustomGoal goal) {
  return CustomGoalProgress(
    goal: goal,
    currentLbs: currentWeightForCustomGoal(days, goal),
  );
}

enum CustomGoalProjectionKind { noHistory, reached, projected, unreachable }

/// Time estimate for one custom goal from that lift's recent sessions.
class CustomGoalProjection {
  const CustomGoalProjection({
    required this.kind,
    required this.currentLbs,
    required this.targetLbs,
    this.sessionsRemaining,
    this.calendarDays,
    this.estimatedDateKey,
    this.averageDaysBetweenSessions,
  });

  final CustomGoalProjectionKind kind;
  final double currentLbs;
  final double targetLbs;
  final int? sessionsRemaining;
  final int? calendarDays;
  final String? estimatedDateKey;
  final double? averageDaysBetweenSessions;

  bool get hasHistory => kind != CustomGoalProjectionKind.noHistory;
}

/// Steps [predictFutureLiftSessions] until the suggested weight meets the
/// target. No history returns [CustomGoalProjectionKind.noHistory] and does
/// not invent a starting load.
CustomGoalProjection projectCustomGoal({
  required CustomGoal goal,
  required List<JournalDay> days,
  DateTime? today,
  int maxSteps = maxCustomGoalProjectionSteps,
}) {
  final current = currentWeightForCustomGoal(days, goal);
  final history = historySetsForLoggedLift(
    days,
    exerciseName: goal.lift,
    libraryId: goal.libraryId,
  );
  if (!predictWorkoutGoals(goal.lift, history).hasHistory) {
    return CustomGoalProjection(
      kind: CustomGoalProjectionKind.noHistory,
      currentLbs: current,
      targetLbs: goal.targetWeightLbs,
    );
  }
  if (current >= goal.targetWeightLbs) {
    return CustomGoalProjection(
      kind: CustomGoalProjectionKind.reached,
      currentLbs: current,
      targetLbs: goal.targetWeightLbs,
      sessionsRemaining: 0,
      calendarDays: 0,
    );
  }

  final predicted = predictFutureLiftSessions(
    exerciseName: goal.lift,
    history: history,
    steps: maxSteps,
  );
  var remaining = 0;
  for (var i = 0; i < predicted.length; i++) {
    if (predicted[i].weightLbs + 1e-6 >= goal.targetWeightLbs) {
      remaining = i + 1;
      break;
    }
  }
  if (remaining == 0) {
    return CustomGoalProjection(
      kind: CustomGoalProjectionKind.unreachable,
      currentLbs: current,
      targetLbs: goal.targetWeightLbs,
    );
  }

  final sessions = collectSameLiftHistory(
    days,
    name: goal.lift,
    libraryId: goal.libraryId,
  );
  final now = today ?? DateTime.now();
  final gap = averageDaysBetweenRecentLiftSessions(sessions);
  final calendarDays = calendarDaysForRemainingSessions(
    sessions: sessions,
    sessionsRemaining: remaining,
    today: now,
  );
  return CustomGoalProjection(
    kind: CustomGoalProjectionKind.projected,
    currentLbs: current,
    targetLbs: goal.targetWeightLbs,
    sessionsRemaining: remaining,
    calendarDays: calendarDays,
    estimatedDateKey: calendarDays == null
        ? null
        : addDaysToDateKey(
            toDateKey(DateTime(now.year, now.month, now.day)),
            calendarDays,
          ),
    averageDaysBetweenSessions: gap,
  );
}

/// Average gap, in days, between recent unique session dates of this lift.
double? averageDaysBetweenRecentLiftSessions(List<LiftSessionPoint> sessions) {
  final dates = uniqueSessionDateKeys(sessions);
  if (dates.length < 2) return null;
  final recent = dates.length <= recentLiftSessionsForFrequency
      ? dates
      : dates.sublist(dates.length - recentLiftSessionsForFrequency);
  final span = _calendarDaysBetween(recent.first, recent.last);
  if (span <= 0) return null;
  return span / (recent.length - 1);
}

/// Days from [today] until the last remaining session, using recent frequency.
/// Null when the lift has fewer than two dated sessions.
int? calendarDaysForRemainingSessions({
  required List<LiftSessionPoint> sessions,
  required int sessionsRemaining,
  required DateTime today,
}) {
  if (sessionsRemaining <= 0) return 0;
  final gap = averageDaysBetweenRecentLiftSessions(sessions);
  if (gap == null) return null;
  final dates = uniqueSessionDateKeys(sessions);
  final last = parseDateKey(dates.last);
  final todayDate = DateTime(today.year, today.month, today.day);
  final daysSinceLast = DateTime.utc(
    todayDate.year,
    todayDate.month,
    todayDate.day,
  ).difference(DateTime.utc(last.year, last.month, last.day)).inDays;
  final untilNext = math.max(0.0, gap - daysSinceLast);
  return (untilNext + (sessionsRemaining - 1) * gap).round();
}

List<String> uniqueSessionDateKeys(List<LiftSessionPoint> sessions) {
  final dates = <String>[];
  for (final session in sessions) {
    if (dates.isEmpty || dates.last != session.dateKey) {
      dates.add(session.dateKey);
    }
  }
  return dates;
}

int _calendarDaysBetween(String from, String to) {
  final a = parseDateKey(from);
  final b = parseDateKey(to);
  return DateTime.utc(
    b.year,
    b.month,
    b.day,
  ).difference(DateTime.utc(a.year, a.month, a.day)).inDays;
}
