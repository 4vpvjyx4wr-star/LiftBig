import '../catalog/liftbig_catalog.dart';

class QuizAnswers {
  const QuizAnswers({
    this.experience,
    this.goal,
    this.daysPerWeek,
    this.duration,
    this.equipment,
    this.focus = const {},
    this.style,
  });

  final String? experience;
  final String? goal;
  final int? daysPerWeek;
  final String? duration;
  final String? equipment;

  /// Body parts to emphasize, from [quizFocusLabels]. Empty means no preference.
  final Set<String> focus;
  final String? style;

  QuizAnswers copyWith({
    String? experience,
    String? goal,
    int? daysPerWeek,
    String? duration,
    String? equipment,
    Set<String>? focus,
    String? style,
  }) {
    return QuizAnswers(
      experience: experience ?? this.experience,
      goal: goal ?? this.goal,
      daysPerWeek: daysPerWeek ?? this.daysPerWeek,
      duration: duration ?? this.duration,
      equipment: equipment ?? this.equipment,
      focus: focus ?? this.focus,
      style: style ?? this.style,
    );
  }
}

class PlanMatch {
  const PlanMatch({
    required this.entry,
    required this.score,
    required this.badge,
    required this.reasons,
  });

  final QuizEntry entry;
  final int score;
  final String badge;
  final List<String> reasons;
}

const quizGoalLabels = <String, String>{
  'strength': 'Build Strength',
  'size': 'Build Size',
  'weightLoss': 'Lose Weight',
  'powerlifting': 'Powerlifting',
  'liftBig': 'Lift Big',
};

const quizFocusLabels = <String, String>{
  'chest': 'Chest',
  'back': 'Back',
  'shoulders': 'Shoulders',
  'arms': 'Arms',
  'legs': 'Legs',
  'glutes': 'Glutes',
  'abs': 'Abs',
};

/// Plan tags that count as training each focus. The first tag is the closest fit.
const _focusPlanTags = <String, List<String>>{
  'chest': ['Chest', 'Push', 'Bench', 'Upper'],
  'back': ['Back', 'Pull', 'Deadlift', 'Upper'],
  'shoulders': ['Shoulders', 'Push', 'Upper'],
  'arms': ['Arms', 'Upper'],
  'legs': ['Legs', 'Lower', 'Squat'],
  'glutes': ['Glutes', 'Legs', 'Lower'],
  'abs': ['Core'],
};

/// Library muscle groups that show a workout already trains a focus.
const _focusMuscles = <String, Set<String>>{
  'chest': {'chest'},
  'back': {'back'},
  'shoulders': {'shoulders'},
  'arms': {'biceps', 'triceps'},
  'legs': {'quads', 'hamstrings'},
  'glutes': {'glutes'},
  'abs': {'core'},
};

/// Accessories added for each focus, in the order they are tried.
const _focusAccessories = <String, List<String>>{
  'chest': ['cable-fly', 'incline-dumbbell-press'],
  'back': ['chest-supported-row', 'single-arm-lat-pulldown'],
  'shoulders': ['cable-lateral-raise', 'rear-delt-fly'],
  'arms': ['incline-dumbbell-curl', 'overhead-cable-tricep-extension', 'hammer-curl', 'tricep-pushdown'],
  'legs': ['leg-extension', 'seated-leg-curl'],
  'glutes': ['hip-thrust', 'glute-kickback'],
  'abs': ['cable-crunch', 'hanging-knee-raise'],
};

const quizAddedNote = 'Added for your goals';

const quizDurationLabels = <String, String>{
  'quick': 'Quick duration',
  'standard': 'Standard duration',
  'long': 'Long sessions',
};

const quizExperienceLabels = <String, String>{
  'beginner': 'Beginner',
  'intermediate': 'Intermediate',
  'experienced': 'Experienced',
  'liftaholic': 'Liftaholic',
};

const _durationOrder = ['quick', 'standard', 'long'];

int scoreQuizEntry(QuizEntry entry, QuizAnswers answers) {
  var score = 0;
  if (answers.experience != null &&
      entry.experienceLevels.contains(answers.experience)) {
    score += 50;
  }
  if (answers.goal != null && entry.goals.contains(answers.goal)) {
    score += 40;
  } else if (answers.goal == 'powerlifting' && entry.goals.contains('strength')) {
    score += 20;
  }
  score += _focusScore(answers.focus, entry.primaryMuscles);
  score += _daysScore(answers.daysPerWeek, entry.days);
  score += _durationScore(answers.duration, entry.duration);
  if (answers.equipment != null &&
      _equipmentMatches(answers.equipment!, entry.equipment)) {
    score += 30;
  }
  if (answers.style != null && entry.styles.contains(answers.style)) {
    score += 20;
  }
  return score;
}

List<String> matchReasons(QuizEntry entry, QuizAnswers answers) {
  final reasons = <String>[];
  final goal = answers.goal;
  if (goal != null && entry.goals.contains(goal)) {
    reasons.add(quizGoalLabels[goal] ?? goal);
  }
  final days = answers.daysPerWeek;
  if (days != null && entry.days.any((target) => (target - days).abs() <= 1)) {
    reasons.add('$days days/week');
  }
  final duration = answers.duration;
  if (duration != null && entry.duration.contains(duration)) {
    reasons.add(quizDurationLabels[duration] ?? duration);
  }
  if (answers.equipment != null &&
      _equipmentMatches(answers.equipment!, entry.equipment)) {
    reasons.add('Equipment match');
  }
  if (answers.style != null && entry.styles.contains(answers.style)) {
    reasons.add('Style match');
  }
  final focused = [
    for (final focus in answers.focus)
      if (_focusPlanTags[focus]?.any(entry.primaryMuscles.contains) ?? false)
        quizFocusLabels[focus] ?? focus,
  ];
  if (focused.isNotEmpty) reasons.add('${focused.join(', ')} focus');
  final experience = answers.experience;
  if (experience != null && entry.experienceLevels.contains(experience)) {
    reasons.add(quizExperienceLabels[experience] ?? experience);
  }
  return reasons;
}

String quizHeadline(QuizAnswers answers) {
  final parts = <String>[];
  final goal = answers.goal;
  if (goal != null) {
    final phrase = switch (goal) {
      'strength' => 'build strength',
      'size' => 'build muscle',
      'weightLoss' => 'lose weight while keeping muscle',
      'powerlifting' => 'build your squat, bench, and deadlift',
      'liftBig' => 'lift big with high-volume training',
      _ => goal,
    };
    parts.add('aiming to $phrase');
  }
  final days = answers.daysPerWeek;
  if (days != null) {
    parts.add('can train $days ${days == 1 ? 'day' : 'days'}/week');
  }
  if (parts.isEmpty) {
    return "Here's what we'd start with based on your answers.";
  }
  return "Looks like you're ${parts.join(' and ')}. Here's what we'd start with.";
}

/// Top three premade plans, preferring different styles the way the Vue quiz does.
List<PlanMatch> recommendPlans(List<QuizEntry> catalog, QuizAnswers answers) {
  final scored = [
    for (final entry in catalog)
      if (_planAllowed(entry, answers))
        (entry: entry, score: scoreQuizEntry(entry, answers)),
  ]..sort((a, b) => b.score.compareTo(a.score));

  final picked = <({QuizEntry entry, int score})>[];
  final used = <String>{};
  for (final item in scored) {
    if (picked.length >= 3) break;
    final key = _archetype(item.entry);
    if (picked.isNotEmpty && used.contains(key)) continue;
    picked.add(item);
    used.add(key);
  }
  for (final item in scored) {
    if (picked.length >= 3) break;
    if (picked.every((chosen) => chosen.entry.id != item.entry.id)) {
      picked.add(item);
    }
  }

  const badges = ['Best Match', 'Great Alternative', 'Something Different'];
  return [
    for (var i = 0; i < picked.length; i++)
      PlanMatch(
        entry: picked[i].entry,
        score: picked[i].score,
        badge: badges[i],
        reasons: matchReasons(picked[i].entry, answers),
      ),
  ];
}

String _archetype(QuizEntry entry) {
  final style = entry.styles.isEmpty ? '' : entry.styles.first;
  return '$style|${entry.category}|${entry.goalTag}';
}

int _focusScore(Set<String> focus, List<String> primaryMuscles) {
  var score = 0;
  for (final item in focus) {
    final tags = _focusPlanTags[item] ?? const <String>[];
    if (tags.isEmpty) continue;
    if (primaryMuscles.contains(tags.first)) {
      score += 15;
    } else if (tags.any(primaryMuscles.contains)) {
      score += 5;
    }
  }
  return score > 30 ? 30 : score;
}

/// Adds one or two accessories per focus to the days that already train it.
///
/// Each workout gets at most two added lifts, and a lift already in a workout
/// is never added again. Added lifts carry [quizAddedNote] in their notes.
List<CatalogWorkout> augmentForFocus(
  List<CatalogWorkout> workouts,
  Set<String> focus,
  List<LibraryLift> library,
) {
  if (focus.isEmpty || workouts.isEmpty) return workouts;
  final byId = {for (final lift in library) lift.id: lift};
  final added = [for (final _ in workouts) <CatalogLift>[]];

  bool trains(CatalogWorkout workout, Set<String> muscles) => workout.lifts.any((lift) {
        final groups = byId[lift.libraryId]?.muscleGroups ?? const <String>[];
        return groups.any(muscles.contains);
      });

  bool hasLift(int index, String id) =>
      workouts[index].lifts.any((lift) => lift.libraryId == id) ||
      added[index].any((lift) => lift.libraryId == id);

  for (final item in quizFocusLabels.keys.where(focus.contains)) {
    final muscles = _focusMuscles[item] ?? const <String>{};
    final accessories = _focusAccessories[item] ?? const <String>[];
    final days = [
      for (var i = 0; i < workouts.length; i++)
        if (trains(workouts[i], muscles)) i,
    ];
    if (days.isEmpty) {
      var fewest = 0;
      for (var i = 1; i < workouts.length; i++) {
        if (workouts[i].lifts.length < workouts[fewest].lifts.length) fewest = i;
      }
      days.add(fewest);
    }
    var next = 0;
    var placed = 0;
    for (final day in days) {
      if (placed >= 2) break;
      if (added[day].length >= 2) continue;
      while (next < accessories.length && hasLift(day, accessories[next])) {
        next += 1;
      }
      if (next >= accessories.length) break;
      final lift = byId[accessories[next]];
      next += 1;
      if (lift == null) continue;
      added[day].add(_accessory(lift));
      placed += 1;
    }
  }

  return [
    for (var i = 0; i < workouts.length; i++)
      if (added[i].isEmpty)
        workouts[i]
      else
        CatalogWorkout(
          id: workouts[i].id,
          name: workouts[i].name,
          folderId: workouts[i].folderId,
          notes: workouts[i].notes,
          lifts: [...workouts[i].lifts, ...added[i]],
        ),
  ];
}

CatalogLift _accessory(LibraryLift lift) {
  return CatalogLift(
    name: lift.name,
    libraryId: lift.id,
    isCardio: lift.isCardio,
    isCore: lift.isCore,
    isCircuit: false,
    targetDuration: null,
    sets: const [
      CatalogSet(reps: '10-15', weight: ''),
      CatalogSet(reps: '10-15', weight: ''),
      CatalogSet(reps: '10-15', weight: ''),
    ],
    targetRestSeconds: 60,
    notes: quizAddedNote,
  );
}

int _daysScore(int? answer, List<int> targets) {
  if (answer == null || targets.isEmpty) return 0;
  var best = 0;
  for (final target in targets) {
    final diff = (answer - target).abs();
    final score = switch (diff) {
      0 => 30,
      1 => 20,
      2 => 10,
      _ => 0,
    };
    if (score > best) best = score;
  }
  return best;
}

int _durationScore(String? answer, List<String> targets) {
  if (answer == null) return 0;
  if (targets.contains(answer)) return 25;
  final answerIndex = _durationOrder.indexOf(answer);
  if (answerIndex < 0) return 0;
  for (final target in targets) {
    final index = _durationOrder.indexOf(target);
    if (index >= 0 && (answerIndex - index).abs() == 1) return 15;
  }
  return 0;
}

bool _equipmentMatches(String answer, List<String> equipment) {
  return equipment.contains(answer);
}

bool _planAllowed(QuizEntry entry, QuizAnswers answers) {
  return _experienceAllowed(answers.experience, entry) &&
      _equipmentAllowed(answers.equipment, entry.equipment);
}

/// Apartment answers only receive apartment plans. A commercial answer is not
/// filled with an apartment-only plan.
bool _equipmentAllowed(String? answer, List<String> equipment) {
  if (answer == null) return true;
  if (answer == 'apartmentGym') return equipment.contains('apartmentGym');
  if (!equipment.contains(answer)) return false;
  if (answer == 'commercialGym' &&
      equipment.contains('apartmentGym') &&
      !equipment.contains('commercialGym')) {
    return false;
  }
  return true;
}

/// A beginner cannot be given an experienced or liftaholic plan.
bool _experienceAllowed(String? answer, QuizEntry entry) {
  if (answer == null) return true;
  final levels = entry.experienceLevels;
  if (levels.contains(answer)) {
    if (answer == 'beginner' &&
        (entry.category == 'experienced' || entry.category == 'liftaholic')) {
      return false;
    }
    return true;
  }
  if (answer == 'beginner') {
    if (entry.category == 'experienced' || entry.category == 'liftaholic') {
      return false;
    }
    if (levels.contains('experienced') || levels.contains('liftaholic')) {
      return false;
    }
    return levels.contains('intermediate');
  }
  return false;
}

String quizFitSentence(QuizEntry entry, QuizAnswers answers) {
  final who = quizAudienceBullet(entry).replaceFirst('For ', '');
  final days = answers.daysPerWeek;
  final goal = switch (answers.goal) {
    'strength' => 'to get stronger',
    'size' => 'to build muscle',
    'weightLoss' => 'to lose weight while keeping muscle',
    'powerlifting' => 'a bigger squat, bench, and deadlift',
    'liftBig' => 'to train hard and often',
    _ => null,
  };
  if (days != null && goal != null) {
    final dayWord = days == 1 ? 'day' : 'days';
    return 'Chosen for ${who.toLowerCase()} who can train $days $dayWord a week and want $goal.';
  }
  return 'Chosen for ${who.toLowerCase()} from the answers you gave.';
}

String quizDaysBullet(List<int> days) {
  if (days.isEmpty) return 'Flexible weekly schedule';
  final sorted = [...days]..sort();
  if (sorted.length == 1) return '${sorted.first} days a week';
  return '${sorted.first}–${sorted.last} days a week';
}

String quizSessionBullet(int minutes) {
  if (minutes <= 0) return 'Session length varies';
  return 'About $minutes minutes';
}

String quizEquipmentBullet(List<String> equipment) {
  const labels = {
    'commercialGym': 'Large gym',
    'apartmentGym': 'Apartment gym',
    'homeGym': 'Home gym',
    'dumbbellsOnly': 'Dumbbells',
    'minimalEquipment': 'Minimal equipment',
  };
  if (equipment.isEmpty) return 'Any setup';
  return equipment.map((item) => labels[item] ?? item).join(', ');
}

String quizAudienceBullet(QuizEntry entry) {
  const labels = {
    'beginner': 'Beginners',
    'intermediate': 'People who train regularly',
    'experienced': 'Experienced lifters',
    'liftaholic': 'People who train most days',
  };
  if (entry.experienceLevels.isEmpty) {
    return entry.difficulty.isEmpty ? 'For most lifters' : 'For ${entry.difficulty}';
  }
  final who = entry.experienceLevels.map((level) => labels[level] ?? level).join(' and ');
  return 'For $who';
}
