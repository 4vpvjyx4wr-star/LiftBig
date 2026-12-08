import '../catalog/liftbig_catalog.dart';
import '../ids.dart';
import '../journal/lift_name_convergence.dart';
import '../journal/set_prescription.dart';
import 'custom_plans.dart';

class ParsedPlan {
  const ParsedPlan({required this.name, required this.workouts});

  final String name;
  final List<BuiltPlanWorkout> workouts;
}

/// How a paste is split into workouts.
///
/// [singleWorkout] never starts a second workout, so a title such as
/// "Heavy Chest and Back" only names the one workout. [multipleWorkouts]
/// reads any short line without numbers at the top of a block as a day name.
enum PasteMode { auto, singleWorkout, multipleWorkouts }

/// Reads a pasted note into workouts. Returns null when no exercise is found.
///
/// A `Day: name` line, a day or session title, or a split name such as
/// "Heavy Chest and Back" starts a workout. An exercise can be one line
/// (`Bench Press 3x5 @ 185`) or a name followed by sets, reps, weight, rest,
/// and hold time on later lines. `A1` / `A2` and a `Superset` line group lifts.
/// `Note:` lines and inline RPE, RIR, tempo, and percentages become notes.
ParsedPlan? parsePastedPlan(
  String raw,
  List<LibraryLift> lifts, {
  PasteMode mode = PasteMode.auto,
}) {
  final index = LibraryNameIndex(lifts);
  final lines = raw.split(RegExp(r'\r?\n'));
  final workouts = <_Draft>[];
  _Draft? current;
  _OpenExercise? open;
  final letterGroups = <String, _LetterGroup>{};
  _Block? block;
  var circuitRounds = 0;
  var afterBlank = true;
  final pendingWorkoutNotes = <String>[];

  void ensureWorkout() {
    current ??= _Draft('Workout');
    if (workouts.isEmpty || !identical(workouts.last, current)) {
      workouts.add(current!);
    }
    if (pendingWorkoutNotes.isNotEmpty) {
      current!.notes.addAll(pendingWorkoutNotes);
      pendingWorkoutNotes.clear();
    }
  }

  void resetGroups() {
    open = null;
    block = null;
    circuitRounds = 0;
    letterGroups.clear();
  }

  void startWorkout(String name) {
    if (mode == PasteMode.singleWorkout) {
      ensureWorkout();
      if (current!.exercises.isEmpty && !current!.named) {
        current!
          ..name = name
          ..named = true;
      }
      resetGroups();
      return;
    }
    current = _Draft(name)..named = true;
    workouts.add(current!);
    if (pendingWorkoutNotes.isNotEmpty) {
      current!.notes.addAll(pendingWorkoutNotes);
      pendingWorkoutNotes.clear();
    }
    resetGroups();
  }

  void addWorkoutNote(String note) {
    if (current == null) {
      pendingWorkoutNotes.add(note);
    } else {
      current!.notes.add(note);
    }
  }

  void addNote(String note) {
    final target = open;
    if (target != null) {
      target.notes.add(note);
    } else {
      addWorkoutNote(note);
    }
  }

  void joinGroup(_OpenExercise exercise, String groupId, String wantedLabel) {
    final draft = current!;
    final members = draft.exercises
        .where((item) => item.supersetGroupId == groupId)
        .length;
    final label = draft.groupLabels.putIfAbsent(
      groupId,
      () => _freeLabel(draft, wantedLabel),
    );
    exercise
      ..supersetGroupId = groupId
      ..supersetLabel = label
      ..supersetOrder = members + 1;
  }

  void applyGrouping(_OpenExercise exercise, _MarkedLine marked) {
    ensureWorkout();
    final letter = marked.supersetLetter;
    if (letter != null) {
      block = null;
      var group = letterGroups[letter];
      final last = current!.exercises.isEmpty ? null : current!.exercises.last;
      final contiguous = group != null && last?.supersetGroupId == group.id;
      if (group == null || marked.supersetNumber <= group.lastNumber || !contiguous) {
        group = _LetterGroup(newId());
        letterGroups[letter] = group;
      }
      group.lastNumber = marked.supersetNumber;
      joinGroup(exercise, group.id, letter);
      return;
    }
    final active = block;
    if (active == null) return;
    joinGroup(exercise, active.id, active.label);
    active.count += 1;
    final limit = active.limit;
    if (limit != null && active.count >= limit) block = null;
  }

  void addExercise(_OpenExercise exercise, _MarkedLine marked) {
    ensureWorkout();
    if (circuitRounds > 0) {
      exercise.isCircuit = true;
      if (!exercise.setsSpecified && exercise.prescribedSets == null) {
        exercise.sets = circuitRounds;
      }
    }
    final pair = _pairedLiftNames(exercise.name, index);
    if (pair != null) {
      final first = exercise.renamed(pair.$1);
      final second = exercise.renamed(pair.$2);
      applyGrouping(first, marked);
      if (first.supersetGroupId == null) {
        joinGroup(first, newId(), marked.supersetLetter ?? 'A');
      }
      current!.exercises.add(first);
      joinGroup(second, first.supersetGroupId!, first.supersetLabel ?? 'A');
      current!.exercises.add(second);
      open = second;
      return;
    }
    applyGrouping(exercise, marked);
    current!.exercises.add(exercise);
    open = exercise;
  }

  String? nextLine(int from) {
    for (var i = from + 1; i < lines.length; i++) {
      final text = lines[i].trim();
      if (text.isNotEmpty) return text;
    }
    return null;
  }

  for (var i = 0; i < lines.length; i++) {
    final rawLine = lines[i];
    if (rawLine.trim().isEmpty) {
      final active = block;
      if (active != null && active.count >= 2) block = null;
      circuitRounds = 0;
      afterBlank = true;
      continue;
    }
    final startsBlock = afterBlank;
    afterBlank = false;
    final marked = _markLine(rawLine);
    if (marked == null) continue;
    if (_isWarmup(marked.text)) continue;

    final workoutNote = _workoutNoteLine(marked.text);
    if (workoutNote != null) {
      addWorkoutNote(workoutNote);
      continue;
    }
    final note = _noteLine(marked.text);
    if (note != null) {
      addNote(note);
      continue;
    }
    final split = _splitInlineNotes(marked.text);
    final line = split.text;
    if (line.isEmpty) {
      split.notes.forEach(addNote);
      continue;
    }

    final rest = _restSeconds(line);
    if (rest != null) {
      if (open != null) open!.restSeconds = rest;
      split.notes.forEach(addNote);
      continue;
    }
    if (open != null && _applyAttribute(line, open!)) {
      split.notes.forEach(addNote);
      continue;
    }
    final grouped = _groupingLine(line);
    if (grouped != null) {
      if (grouped.circuitRounds != null) {
        block = null;
        circuitRounds = grouped.circuitRounds!;
      } else {
        ensureWorkout();
        block = _Block(newId(), grouped.label ?? 'A', grouped.limit);
      }
      split.notes.forEach(addNote);
      for (final part in grouped.inlineExercises) {
        final station = _parseExerciseLine(part, index) ?? _OpenExercise(part);
        addExercise(station, const _MarkedLine('', null));
      }
      continue;
    }
    final drop = _dropAttachment(line);
    if (drop != null && open != null) {
      final target = open!;
      target.addDrop(
        dropWeight: drop.weight.isEmpty
            ? lighterDropWeight(target.lastWeight)
            : drop.weight,
        dropReps: drop.reps,
        count: drop.count,
      );
      split.notes.forEach(addNote);
      continue;
    }

    // Coaching lines under a day title belong in workout notes, not a new title.
    if (current != null && _looksLikeCoachingNote(line)) {
      addWorkoutNote(line);
      split.notes.forEach(addWorkoutNote);
      continue;
    }

    final day = _dayName(
      line,
      index: index,
      mode: mode,
      startsBlock: startsBlock,
      next: nextLine(i),
    );
    if (day != null) {
      final titled = _splitDayTitleAndNote(day.name);
      startWorkout(titled.name);
      if (titled.note != null) addWorkoutNote(titled.note!);
      split.notes.forEach(addWorkoutNote);
      continue;
    }

    final parsed = _parseExerciseLine(line, index);
    if (parsed == null) continue;
    addExercise(parsed, marked);
    split.notes.forEach(addNote);
  }

  final sessions = [
    for (final workout in workouts)
      if (workout.exercises.isNotEmpty)
        BuiltPlanWorkout(
          name: workout.name,
          notes: workout.notes.join('\n'),
          exercises: _settledGroups([
            for (final exercise in workout.exercises) exercise.freeze(index),
          ]),
        ),
  ];
  if (sessions.isEmpty) return null;
  final name = sessions.length == 1 ? sessions.first.name : 'My Plan';
  return ParsedPlan(name: name, workouts: sessions);
}

/// Drops one-lift groups and numbers each group 1..n in list order.
List<BuiltPlanExercise> _settledGroups(List<BuiltPlanExercise> exercises) {
  final sizes = <String, int>{};
  for (final exercise in exercises) {
    final id = exercise.supersetGroupId;
    if (id != null) sizes[id] = (sizes[id] ?? 0) + 1;
  }
  final seen = <String, int>{};
  return [
    for (final exercise in exercises)
      if (exercise.supersetGroupId == null)
        exercise
      else if ((sizes[exercise.supersetGroupId] ?? 0) < 2)
        exercise.copyWith(clearSuperset: true)
      else
        exercise.copyWith(
          supersetOrder: seen[exercise.supersetGroupId!] =
              (seen[exercise.supersetGroupId!] ?? 0) + 1,
        ),
  ];
}

String _freeLabel(_Draft draft, String wanted) {
  final used = draft.groupLabels.values.toSet();
  if (!used.contains(wanted)) return wanted;
  for (var i = 0; i < 26; i++) {
    final label = String.fromCharCode(65 + i);
    if (!used.contains(label)) return label;
  }
  return wanted;
}

/// Turns a saved custom plan back into the builder's draft.
/// A lift stays linked when its library id or exact name is still in [lifts].
ParsedPlan customPlanAsParsed(PremadePlan plan, List<LibraryLift> lifts) {
  return ParsedPlan(
    name: plan.name,
    workouts: [
      for (final workout in plan.workouts)
        BuiltPlanWorkout(
          name: workout.name,
          notes: workout.notes,
          exercises: [
            for (final exercise in workout.lifts)
              _parsedExercise(exercise, lifts),
          ],
        ),
    ],
  );
}

BuiltPlanExercise _parsedExercise(CatalogLift exercise, List<LibraryLift> lifts) {
  final linked = _libraryLiftForTemplate(exercise, lifts);
  final hold = exercise.holdSeconds;
  final reps = exercise.sets.isEmpty ? defaultBuiltReps : exercise.sets.first.reps;
  final weight = exercise.sets.isEmpty ? '' : exercise.sets.first.weight;
  final varied = exercise.sets.length > 1 &&
      (exercise.sets.map((set) => set.reps.trim()).toSet().length > 1 ||
          exercise.sets.map((set) => set.weight.trim()).toSet().length > 1 ||
          exercise.sets.any((set) => set.isDrop));
  return BuiltPlanExercise(
    lift: linked,
    customName: linked == null ? exercise.name : null,
    setCount: exercise.sets.isEmpty ? defaultBuiltSetCount : exercise.sets.length,
    targetReps: hold != null && hold > 0
        ? ''
        : (reps.trim().isEmpty ? defaultBuiltReps : reps),
    targetWeight: weight,
    supersetGroupId: exercise.supersetGroupId,
    supersetLabel: exercise.supersetLabel,
    supersetOrder: exercise.supersetOrder,
    targetRestSeconds: exercise.targetRestSeconds,
    holdSeconds: hold != null && hold > 0 ? hold : null,
    isCircuit: exercise.isCircuit,
    notes: exercise.notes,
    prescribedSets: varied
        ? [
            for (final set in exercise.sets)
              BuiltPlanSet(
                reps: set.reps,
                weight: set.weight,
                isDrop: set.isDrop,
              ),
          ]
        : null,
  );
}

LibraryLift? _libraryLiftForTemplate(CatalogLift exercise, List<LibraryLift> lifts) {
  final id = exercise.libraryId?.trim();
  if (id != null && id.isNotEmpty) {
    for (final lift in lifts) {
      if (lift.id == id) return lift;
    }
  }
  final key = exercise.name.trim().toLowerCase();
  if (key.isEmpty) return null;
  for (final lift in lifts) {
    if (lift.name.trim().toLowerCase() == key) return lift;
  }
  return null;
}

class _Draft {
  _Draft(this.name);
  String name;
  bool named = false;
  final exercises = <_OpenExercise>[];
  final notes = <String>[];
  final groupLabels = <String, String>{};
}

class _LetterGroup {
  _LetterGroup(this.id);
  final String id;
  int lastNumber = 0;
}

class _Block {
  _Block(this.id, this.label, this.limit);
  final String id;
  final String label;
  final int? limit;
  int count = 0;
}

class _OpenExercise {
  _OpenExercise(this.name);

  String name;
  int sets = defaultBuiltSetCount;
  bool setsSpecified = false;
  String reps = defaultBuiltReps;
  String weight = '';
  int? restSeconds;
  int? holdSeconds;
  bool isCircuit = false;
  List<BuiltPlanSet>? prescribedSets;
  String? supersetGroupId;
  String? supersetLabel;
  int? supersetOrder;
  final notes = <String>[];

  _OpenExercise renamed(String nextName) {
    final copy = _OpenExercise(nextName)
      ..sets = sets
      ..setsSpecified = setsSpecified
      ..reps = reps
      ..weight = weight
      ..restSeconds = restSeconds
      ..holdSeconds = holdSeconds
      ..isCircuit = isCircuit
      ..prescribedSets = prescribedSets == null ? null : [...prescribedSets!]
      ..notes.addAll(notes);
    return copy;
  }

  String get lastWeight {
    final rows = prescribedSets;
    if (rows != null && rows.isNotEmpty) return rows.last.weight;
    return weight;
  }

  void ensurePrescribed() {
    prescribedSets ??= [
      for (var index = 0; index < (sets < 1 ? 1 : sets); index++)
        BuiltPlanSet(
          reps: holdSeconds != null ? '' : reps,
          weight: weight,
          holdSeconds: holdSeconds,
        ),
    ];
  }

  void addDrop({required String dropWeight, String? dropReps, int count = 1}) {
    ensurePrescribed();
    final copies = count < 1 ? 1 : count;
    for (var index = 0; index < copies; index++) {
      prescribedSets!.add(
        BuiltPlanSet(
          reps: dropReps ?? (holdSeconds != null ? '' : reps),
          weight: dropWeight,
          isDrop: true,
        ),
      );
    }
    sets = prescribedSets!.length;
  }

  void applyLadder(List<int> ladder, String ladderWeight) {
    if (ladder.isEmpty) return;
    applyRows([
      for (final value in ladder) BuiltPlanSet(reps: '$value', weight: ladderWeight),
    ]);
  }

  void applyRows(List<BuiltPlanSet> rows) {
    if (rows.isEmpty) return;
    prescribedSets = rows;
    sets = rows.length;
    setsSpecified = true;
    reps = rows.map((row) => row.reps).join(',');
    weight = rows.first.weight;
    holdSeconds = null;
  }

  BuiltPlanExercise freeze(LibraryNameIndex index) {
    final match = index.matchName(name);
    final programmed = prescribedSets;
    return BuiltPlanExercise(
      lift: match,
      customName: match == null ? name : null,
      setCount: programmed != null
          ? programmed.length
          : (sets < 1 ? defaultBuiltSetCount : (sets > 30 ? 30 : sets)),
      targetReps: holdSeconds != null ? '' : reps,
      targetWeight: weight,
      targetRestSeconds: restSeconds,
      holdSeconds: holdSeconds,
      isCircuit: isCircuit,
      prescribedSets: programmed,
      supersetGroupId: supersetGroupId,
      supersetLabel: supersetLabel,
      supersetOrder: supersetOrder,
      notes: notes.isEmpty ? null : notes.join('\n'),
    );
  }
}

class _MarkedLine {
  const _MarkedLine(this.text, this.supersetLetter, [this.supersetNumber = 0]);

  final String text;
  final String? supersetLetter;
  final int supersetNumber;
}

_MarkedLine? _markLine(String raw) {
  var text = raw.trim();
  text = text.replaceFirst(RegExp(r'^[-*•–]\s+'), '');
  text = text.trim();
  if (text.isEmpty) return null;

  // A1. Bench / A2. Row
  final letterFirst = RegExp(
    r'^([A-Za-z])(\d{1,2})[.):\-\s]+(.+)$',
  ).firstMatch(text);
  if (letterFirst != null) {
    final body = letterFirst.group(3)!.trim();
    if (body.isNotEmpty) {
      return _MarkedLine(
        body,
        letterFirst.group(1)!.toUpperCase(),
        int.parse(letterFirst.group(2)!),
      );
    }
  }

  // 1a. Bench / 1b. Row
  final numberFirst = RegExp(
    r'^(\d{1,2})([A-Za-z])[.):\-\s]+(.+)$',
  ).firstMatch(text);
  if (numberFirst != null) {
    final body = numberFirst.group(3)!.trim();
    if (body.isNotEmpty) {
      final order =
          numberFirst.group(2)!.toLowerCase().codeUnitAt(0) - 'a'.codeUnitAt(0) + 1;
      return _MarkedLine(
        body,
        numberFirst.group(1)!,
        order < 1 ? 1 : order,
      );
    }
  }

  text = text.replaceFirst(RegExp(r'^\d{1,2}[.)]\s+'), '').trim();
  if (text.isEmpty) return null;
  return _MarkedLine(text, null);
}

bool _isWarmup(String line) {
  final lower = line.toLowerCase();
  return lower.startsWith('warmup') ||
      lower.startsWith('warm-up') ||
      lower.startsWith('warm up');
}

String? _workoutNoteLine(String line) {
  final match = RegExp(
    r'^(?:day|workout|session)\s+notes?\s*[:\-–]\s*(.+)$',
    caseSensitive: false,
  ).firstMatch(line.trim());
  return match?.group(1)!.trim();
}

bool _looksLikeCoachingNote(String line) {
  final trimmed = line.trim();
  if (trimmed.length < 8) return false;
  if (_hasPrescriptionDigits(trimmed)) return false;
  if (_looksPrescribed(trimmed)) return false;
  if (RegExp(r'^(?:day|workout|session)\s*[:\-–]', caseSensitive: false)
      .hasMatch(trimmed)) {
    return false;
  }
  final words = trimmed.split(RegExp(r'\s+'));
  if (words.length >= 8) return true;
  if (trimmed.length > 48) return true;
  return RegExp(
    r'\b(?:keep|leave|focus|aim|try|avoid|use|progressive|deload|overload|tank|squeeze|control|short|long|hard|easy|tempo|rpe|rir)\b',
    caseSensitive: false,
  ).hasMatch(trimmed);
}

({String name, String? note}) _splitDayTitleAndNote(String raw) {
  final trimmed = raw.trim();
  // "Push — leave 2 in the tank" / "Push - keep rests short" / "Push | notes"
  final split = RegExp(
    r'^(.{1,40}?)\s+(?:[—–\-|:]+)\s+(.+)$',
  ).firstMatch(trimmed);
  if (split == null) return (name: trimmed, note: null);
  final title = split.group(1)!.trim();
  final note = split.group(2)!.trim();
  if (title.length < 2 || note.isEmpty) return (name: trimmed, note: null);
  if (!_looksLikeCoachingNote(note) && note.split(RegExp(r'\s+')).length < 4) {
    // Short second half may still be part of the title ("Upper A - Strength").
    if (note.split(RegExp(r'\s+')).length <= 2 &&
        !RegExp(
          r'\b(?:keep|leave|focus|rest|rpe|rir|tempo|deload|progressive)\b',
          caseSensitive: false,
        ).hasMatch(note)) {
      return (name: trimmed, note: null);
    }
  }
  return (name: title, note: note);
}

const _joinedLiftNames = {
  'clean and jerk',
  'hang clean and jerk',
  'power clean and jerk',
  'squat clean and jerk',
  'snatch and overhead squat',
};

bool _isJoinedLiftName(String name) {
  final key = name.trim().toLowerCase().replaceAll(RegExp(r'\s+'), ' ');
  return _joinedLiftNames.contains(key);
}

bool _looksLikeLiftName(String name, LibraryNameIndex index) {
  final trimmed = name.trim();
  if (trimmed.length < 2) return false;
  if (index.matchName(trimmed) != null) return true;
  if (_exerciseWords.hasMatch(trimmed)) return true;
  if (_headerName(trimmed, index) != null) return false;
  // Capitalized multi-word lift titles without a prescription.
  final words = trimmed.split(RegExp(r'\s+'));
  if (words.length >= 2 && words.length <= 6) {
    return words.every((word) => RegExp(r"^[A-Za-z][A-Za-z'\-]*$").hasMatch(word));
  }
  return false;
}

/// Splits "Bench Press and Barbell Row" / "Bench / Row" into two lift names.
(String, String)? _pairedLiftNames(String name, LibraryNameIndex index) {
  final trimmed = name.trim();
  if (_isJoinedLiftName(trimmed)) return null;
  final parts = [
    for (final part in trimmed.split(
      RegExp(r'\s+(?:/+|&|\+)\s+|\s+and\s+', caseSensitive: false),
    ))
      if (part.trim().isNotEmpty) part.trim(),
  ];
  if (parts.length != 2) return null;
  if (!_looksLikeLiftName(parts[0], index)) return null;
  if (!_looksLikeLiftName(parts[1], index)) return null;
  return (parts[0], parts[1]);
}

String? _noteLine(String line) {
  final trimmed = line.trim();
  final labeled = RegExp(
    r'^(?:notes?|cues?|coach(?:ing)?\s*notes?|tips?|instructions?)\s*[:\-–]\s*(.*)$',
    caseSensitive: false,
  ).firstMatch(trimmed);
  if (labeled != null) {
    final text = labeled.group(1)!.trim();
    return text.isEmpty ? null : text;
  }
  if (RegExp(r'^(?:@\s*)?(?:rpe|rir|tempo)\b', caseSensitive: false).hasMatch(trimmed)) {
    return trimmed.replaceFirst(RegExp(r'^@\s*'), '');
  }
  if (RegExp(
    r'^(?:last|final|all|each|every)\s+(?:set|sets|rep|reps|round|rounds)\b',
    caseSensitive: false,
  ).hasMatch(trimmed)) {
    return trimmed;
  }
  final paren = RegExp(r'^\((.+)\)$').firstMatch(trimmed);
  if (paren != null) return paren.group(1)!.trim();
  return null;
}

final _noteWords = RegExp(
  r'rpe|rir|tempo|%|failure|each|per side|pause|slow|explosive|rest[- ]pause|myo|cluster|eccentric|1rm|top set|back-?off|amrap|squeeze|hold at|controlled',
  caseSensitive: false,
);

/// Pulls RPE, RIR, tempo, percentages, and coaching asides out of a line.
({String text, List<String> notes}) _splitInlineNotes(String line) {
  var text = line.trim();
  final notes = <String>[];

  String take(RegExp pattern, String Function(Match match) note) {
    return text.replaceAllMapped(pattern, (match) {
      notes.add(note(match));
      return ' ';
    });
  }

  text = text.replaceAllMapped(RegExp(r'\(([^)]*)\)'), (match) {
    final inner = match.group(1)!.trim();
    // Parentheses without a note word are part of the name, like "(Barbell)".
    if (!_noteWords.hasMatch(inner)) return match.group(0)!;
    notes.add(inner);
    return ' ';
  });

  text = take(
    RegExp(
      r'@?\s*\bRPE\s*:?\s*\d+(?:\.\d+)?(?:\s*[-–]\s*\d+(?:\.\d+)?)?',
      caseSensitive: false,
    ),
    (match) => match.group(0)!.replaceFirst('@', '').trim().replaceFirst(
          RegExp(r'^rpe', caseSensitive: false),
          'RPE',
        ),
  );
  text = take(
    RegExp(r'\bRIR\s*:?\s*\d+(?:\s*[-–]\s*\d+)?', caseSensitive: false),
    (match) => match.group(0)!.trim().replaceFirst(
          RegExp(r'^rir', caseSensitive: false),
          'RIR',
        ),
  );
  text = take(
    RegExp(
      r'\btempo\s*[:\-]?\s*[\dxX]{1,2}(?:[-/:][\dxX]{1,2}){2,3}',
      caseSensitive: false,
    ),
    (match) => match.group(0)!.trim(),
  );
  text = take(
    RegExp(
      r'@?\s*\b\d{1,3}(?:\.\d+)?\s*%(?:\s*(?:of\s*)?(?:1\s*RM|e1RM|max|TM))?',
      caseSensitive: false,
    ),
    (match) => match.group(0)!.replaceFirst('@', '').trim(),
  );
  text = take(
    RegExp(r'\b(?:to|until)\s+failure\b', caseSensitive: false),
    (match) => match.group(0)!.trim(),
  );
  text = take(
    RegExp(r'\b(?:each|per)\s+(?:side|leg|arm|hand)\b', caseSensitive: false),
    (match) => match.group(0)!.trim(),
  );

  text = text.replaceAll(RegExp(r'\s+'), ' ').trim();
  text = text.replaceFirst(RegExp(r'[\s,;@\-–]+$'), '').trim();

  if (_looksPrescribed(text)) {
    final aside = RegExp(r'\s+(?:—|–|-|\|)\s+([^\d].*)$').firstMatch(text);
    if (aside != null) {
      notes.add(aside.group(1)!.trim());
      text = text.substring(0, aside.start).trim();
    }
  }
  return (text: text, notes: notes);
}

final _namedSession = RegExp(
  r'^(?:'
  r'(?:monday|tuesday|wednesday|thursday|friday|saturday|sunday)'
  r'(?:\s*[-–:]\s*.+)?'
  r'|'
  r'(?:day\s*\d+|workout\s*[a-z0-9]+|session\s*\d+|week\s*\d+(?:\s*day\s*\d+)?)'
  r'(?:\s*[-–:]\s*.+)?'
  r'|'
  r'(?:push|pull|legs?|upper|lower|full\s+body|chest|back|shoulders|arms)'
  r'(?:\s+(?:day(?:\s*\d+)?|[a-d]|body|\d+))?'
  r'(?:\s+[-–]\s*.+|\s*:\s*.+)?'
  r')$',
  caseSensitive: false,
);

final _splitWords = RegExp(
  r'\b(?:chest|back|shoulders?|delts?|arms?|biceps|triceps|legs?|glutes?|quads?|hamstrings?|calves|core|abs|push|pull|upper|lower|full[\s-]?body|total[\s-]?body|heavy|light|power|strength|hypertrophy|volume|conditioning|cardio|recovery|mobility|accessory|accessories|day|workout|session|split|focus|posterior|anterior|chain)\b|&|\+',
  caseSensitive: false,
);

final _exerciseWords = RegExp(
  r'\b(?:press|presses|squats?|curls?|rows?|raises?|fly|flyes|flies|extensions?|deadlifts?|pulldowns?|pull-?ups?|push-?ups?|chin-?ups?|lunges?|dips?|planks?|crunch(?:es)?|shrugs?|kickbacks?|thrusts?|bridges?|pullovers?|machine|dumbbells?|barbells?|cables?|kettlebells?|smith|bench|jumps?|sprints?|carry|carries|walks?|twists?|rollouts?|step-?ups?|swings?|cleans?|snatch|jerks?|pushdowns?|skull|mornings?|rdl|ohp|face\s*pulls?|hyperextensions?|circles?|treadmill|bike|rower|elliptical|stairs?|sit-?ups?|v-?ups?|burpees?|climbers?|leg raises?)\b',
  caseSensitive: false,
);

class _DayName {
  const _DayName(this.name);
  final String name;
}

/// A workout title, or null when [line] is not one.
_DayName? _dayName(
  String line, {
  required LibraryNameIndex index,
  required PasteMode mode,
  required bool startsBlock,
  required String? next,
}) {
  final trimmed = line.trim();
  final marker = RegExp(
    r'^(?:day|workout|session)\s*[:\-–]\s*(.+)$',
    caseSensitive: false,
  ).firstMatch(trimmed);
  if (marker != null) {
    final name = _titleText(marker.group(1)!);
    if (name.isNotEmpty) return _DayName(name);
  }
  // Plain coaching sentences are notes, not day titles.
  if (_looksLikeCoachingNote(trimmed)) return null;
  final strict = _headerName(trimmed, index);
  if (strict != null) return _DayName(strict);
  if (next == null || trimmed.length > 48) return null;
  if (_hasPrescriptionDigits(trimmed)) return null;
  if (index.matchName(trimmed) != null) return null;
  if (_exerciseWords.hasMatch(trimmed)) return null;
  final words = trimmed.split(RegExp(r'\s+'));
  if (words.length > 6) return null;
  final split = _splitWords.hasMatch(trimmed);
  if (mode == PasteMode.multipleWorkouts && (startsBlock || split)) {
    return _DayName(_titleText(trimmed));
  }
  if (split) return _DayName(_titleText(trimmed));
  return null;
}

bool _hasPrescriptionDigits(String line) {
  final stripped = line.replaceAll(
    RegExp(r'\b(?:day|week|phase|workout|session|block)\s*\d+', caseSensitive: false),
    '',
  );
  return RegExp(r'\d').hasMatch(stripped);
}

String? _headerName(String line, LibraryNameIndex index) {
  if (_looksPrescribed(line)) return null;
  final trimmed = line.trim();
  final lower = trimmed.toLowerCase().replaceFirst(RegExp(r':$'), '').trim();
  if (_namedSession.hasMatch(lower)) return _titleText(trimmed);
  if (trimmed.endsWith(':') && trimmed.length <= 48) {
    final name = _titleText(trimmed);
    if (name.length < 2 || _looksPrescribed(name)) return null;
    if (index.matchName(name) != null) return null;
    return name;
  }
  return null;
}

String _titleText(String line) {
  final trimmed = line.trim();
  if (trimmed.endsWith(':')) {
    return trimmed.substring(0, trimmed.length - 1).trim();
  }
  return trimmed;
}

bool _looksPrescribed(String line) {
  return RegExp(r'\d+\s*[x×]\s*\d+', caseSensitive: false).hasMatch(line) ||
      RegExp(r'\d+\s+sets?\s+of\s+\d+', caseSensitive: false).hasMatch(line);
}

int? _secondsFromToken(String token, String? unit) {
  final clock = RegExp(r'^(\d+):(\d{2})$').firstMatch(token.trim());
  if (clock != null) {
    return int.parse(clock.group(1)!) * 60 + int.parse(clock.group(2)!);
  }
  final value = int.tryParse(token.trim());
  if (value == null) return null;
  final kind = (unit ?? '').toLowerCase();
  if (kind.startsWith('m')) return value * 60;
  return value;
}

int? _restSeconds(String line) {
  final match = RegExp(
    r'^rest(?:\s*time)?\s*[:\-]?\s*(\d+(?::\d{2})?)\s*(s|sec|secs|seconds|m|min|mins|minutes)?(?:\s+(?:between\s+.*|after\s+.*))?$',
    caseSensitive: false,
  ).firstMatch(line.trim());
  if (match == null) return null;
  return _secondsFromToken(match.group(1)!, match.group(2));
}

int? _holdSeconds(String line) {
  final labeled = RegExp(
    r'^(?:hold|duration|time)\s*[:\-]?\s*(\d+(?::\d{2})?)\s*(s|sec|secs|seconds|m|min|mins|minutes)?$',
    caseSensitive: false,
  ).firstMatch(line.trim());
  if (labeled != null) {
    return _secondsFromToken(labeled.group(1)!, labeled.group(2));
  }
  final bare = RegExp(
    r'^(\d+(?::\d{2})?)\s*(s|sec|secs|seconds|m|min|mins|minutes)$',
    caseSensitive: false,
  ).firstMatch(line.trim());
  if (bare != null) return _secondsFromToken(bare.group(1)!, bare.group(2));
  final clock = RegExp(r'^(\d+):(\d{2})$').firstMatch(line.trim());
  if (clock != null) {
    return int.parse(clock.group(1)!) * 60 + int.parse(clock.group(2)!);
  }
  return null;
}

bool _applyAttribute(String line, _OpenExercise open) {
  final sets = RegExp(
    r'^(?:sets?\s*[:\-]?\s*(\d+)|(\d+)\s*sets?)$',
    caseSensitive: false,
  ).firstMatch(line.trim());
  if (sets != null) {
    open.sets = int.tryParse(sets.group(1) ?? sets.group(2)!) ?? open.sets;
    open.setsSpecified = true;
    return true;
  }
  final reps = RegExp(
    r'^(?:reps?\s*[:\-]?\s*(\d+(?:\s*[-–]\s*\d+)?|amrap)|(\d+(?:\s*[-–]\s*\d+)?)\s*reps?)$',
    caseSensitive: false,
  ).firstMatch(line.trim());
  if (reps != null) {
    final value = (reps.group(1) ?? reps.group(2)!).replaceAll(' ', '');
    open.reps = value.toLowerCase() == 'amrap' ? 'AMRAP' : value;
    return true;
  }
  final weight = RegExp(
    r'^(?:(?:weight|load)\s*[:\-]?\s*)?(\d+(?:\.\d+)?)\s*(?:lb|lbs|kg|pounds?|kilos?)$',
    caseSensitive: false,
  ).firstMatch(line.trim());
  if (weight != null) {
    open.weight = weight.group(1)!;
    return true;
  }
  final at = RegExp(
    r'^@\s*(\d+(?:\.\d+)?)\s*(?:lb|lbs|kg)?$',
    caseSensitive: false,
  ).firstMatch(line.trim());
  if (at != null) {
    open.weight = at.group(1)!;
    return true;
  }
  final hold = _holdSeconds(line);
  if (hold != null) {
    open.holdSeconds = hold;
    return true;
  }
  final paired = RegExp(
    r'^(\d+)\s*[x×]\s*(\d+(?::\d{2})?|\d+(?:\s*[-–]\s*\d+)?)\s*(s|sec|secs|seconds|m|min|mins|minutes)?$',
    caseSensitive: false,
  ).firstMatch(line.trim());
  if (paired != null) {
    open.sets = int.tryParse(paired.group(1)!) ?? open.sets;
    open.setsSpecified = true;
    final token = paired.group(2)!.replaceAll(' ', '');
    final seconds = _secondsFromToken(token, paired.group(3));
    final unit = paired.group(3);
    if (unit != null || token.contains(':')) {
      open.holdSeconds = seconds;
    } else {
      open.reps = token;
    }
    return true;
  }
  return false;
}

_OpenExercise? _parseExerciseLine(String line, LibraryNameIndex index) {
  var rest = line.trim();
  int? restSeconds;
  final trailingRest = RegExp(
    r'[\s,;]+rest\s*[:\-]?\s*(\d+(?::\d{2})?)\s*(s|sec|secs|seconds|m|min|mins|minutes)?\s*$',
    caseSensitive: false,
  ).firstMatch(rest);
  if (trailingRest != null) {
    restSeconds = _secondsFromToken(trailingRest.group(1)!, trailingRest.group(2));
    rest = rest.substring(0, trailingRest.start).trim();
  }

  final perSet = RegExp(
    r'^(.*?)\s+((?:\d+\s*@\s*\d+(?:\.\d+)?\s*(?:lb|lbs|kg)?\s*,\s*)+\d+\s*@\s*\d+(?:\.\d+)?\s*(?:lb|lbs|kg)?)\s*$',
    caseSensitive: false,
  ).firstMatch(rest);
  if (perSet != null) {
    final name = perSet.group(1)!.replaceFirst(RegExp(r'\s*[-–:]\s*$'), '').trim();
    if (name.isNotEmpty && _headerName(name, index) == null) {
      final rows = [
        for (final part in perSet.group(2)!.split(','))
          if (RegExp(r'(\d+)\s*@\s*(\d+(?:\.\d+)?)').firstMatch(part) case final m?)
            BuiltPlanSet(reps: m.group(1)!, weight: m.group(2)!),
      ];
      final exercise = _OpenExercise(name)..restSeconds = restSeconds;
      exercise.applyRows(rows);
      return exercise;
    }
  }

  var weight = '';
  final at = RegExp(
    r'\s*@\s*(\d+(?:\.\d+)?)\s*(?:lb|lbs|kg)?\s*$',
    caseSensitive: false,
  ).firstMatch(rest);
  if (at != null) {
    weight = at.group(1)!;
    rest = rest.substring(0, at.start).trim();
  } else {
    final withUnit = RegExp(
      r'\s+(\d+(?:\.\d+)?)\s*(?:lb|lbs|kg)\s*$',
      caseSensitive: false,
    ).firstMatch(rest);
    if (withUnit != null) {
      weight = withUnit.group(1)!;
      rest = rest.substring(0, withUnit.start).trim();
    }
  }

  final amrap = RegExp(
    r'^(.*?)\s*[-–:]?\s*(\d+)\s*[x×]\s*amrap\s*$',
    caseSensitive: false,
  ).firstMatch(rest);
  if (amrap != null) {
    final name = amrap.group(1)!.trim();
    if (name.isNotEmpty && _headerName(name, index) == null) {
      return _OpenExercise(name)
        ..sets = int.tryParse(amrap.group(2)!) ?? defaultBuiltSetCount
        ..setsSpecified = true
        ..reps = 'AMRAP'
        ..weight = weight
        ..restSeconds = restSeconds;
    }
  }

  final prescribed = RegExp(
    r'^(.*?)\s*[-–:]?\s*(\d+)\s*[x×]\s*(\d+(?::\d{2})?|\d+(?:\s*[-–]\s*\d+)?)\s*(s|sec|secs|seconds|m|min|mins|minutes)?(?:\s+(\d+(?:\.\d+)?))?\s*$',
    caseSensitive: false,
  ).firstMatch(rest);
  final setsOf = prescribed == null
      ? RegExp(
          r'^(.*?)\s+(\d+)\s+sets?\s+of\s+(\d+(?:\s*[-–]\s*\d+)?)\s*(s|sec|secs|seconds|m|min|mins|minutes)?\s*$',
          caseSensitive: false,
        ).firstMatch(rest)
      : null;
  final match = prescribed ?? setsOf;
  if (match != null) {
    final name = match.group(1)!.replaceFirst(RegExp(r'\s*[-–:]\s*$'), '').trim();
    if (name.isEmpty || _headerName(name, index) != null) return null;
    final sets = int.tryParse(match.group(2)!) ?? defaultBuiltSetCount;
    final token = match.group(3)!.replaceAll(' ', '');
    final unit = match.group(4);
    final bare = match.groupCount >= 5 ? match.group(5) : null;
    if (weight.isEmpty && bare != null) weight = bare;
    final exercise = _OpenExercise(name)
      ..sets = sets
      ..setsSpecified = true
      ..weight = weight
      ..restSeconds = restSeconds;
    final seconds = _secondsFromToken(token, unit);
    if (unit != null || token.contains(':')) {
      exercise.holdSeconds = seconds;
      exercise.reps = '';
    } else {
      exercise.reps = token;
    }
    return exercise;
  }

  final pyramid = RegExp(
    r'^(.*?)\s+pyramid\s+(\d+)\s*[-–]\s*(\d+)(?:\s+by\s+(\d+))?\s*$',
    caseSensitive: false,
  ).firstMatch(rest);
  if (pyramid != null) {
    final name = pyramid.group(1)!.trim();
    if (name.isNotEmpty && _headerName(name, index) == null) {
      final exercise = _OpenExercise(name)
        ..weight = weight
        ..restSeconds = restSeconds;
      exercise.applyLadder(
        repLadder(
          start: int.parse(pyramid.group(2)!),
          end: int.parse(pyramid.group(3)!),
          step: int.tryParse(pyramid.group(4) ?? '') ?? 2,
        ),
        weight,
      );
      return exercise;
    }
  }

  final listed = RegExp(r'^(.*?)\s+(\d+(?:\s*,\s*\d+){1,})\s*$').firstMatch(rest);
  if (listed != null) {
    final name = listed.group(1)!.trim();
    final values = [
      for (final part in listed.group(2)!.split(',')) int.tryParse(part.trim()),
    ].whereType<int>().toList();
    if (name.isNotEmpty &&
        values.length >= 2 &&
        _headerName(name, index) == null) {
      final exercise = _OpenExercise(name)..restSeconds = restSeconds;
      exercise.applyLadder(values, weight);
      return exercise;
    }
  }

  final ranged = RegExp(
    r'^(.*?)\s+(\d+\s*[-–]\s*\d+|\d+)\s*(s|sec|secs|seconds|m|min|mins|minutes)?\s*$',
    caseSensitive: false,
  ).firstMatch(rest);
  if (ranged != null) {
    final name = ranged.group(1)!.trim();
    if (name.isNotEmpty &&
        _headerName(name, index) == null &&
        _headerName(rest, index) == null) {
      final token = ranged.group(2)!.replaceAll(' ', '');
      final unit = ranged.group(3);
      final exercise = _OpenExercise(name)
        ..weight = weight
        ..restSeconds = restSeconds;
      final single = int.tryParse(token);
      if (unit != null && single != null) {
        exercise.holdSeconds = _secondsFromToken(token, unit);
        exercise.reps = '';
      } else if (unit != null) {
        final minutes = unit.toLowerCase().startsWith('m');
        exercise.reps = '$token ${minutes ? 'min' : 'sec'}';
      } else if (single != null && single > 30 && weight.isEmpty) {
        exercise.weight = token;
      } else {
        exercise.reps = token;
      }
      return exercise;
    }
  }

  if (_headerName(rest, index) != null || rest.length < 2) return null;
  if (!RegExp(r'[A-Za-z]').hasMatch(rest)) return null;
  if (_applyAttribute(rest, _OpenExercise('unused'))) return null;
  return _OpenExercise(rest)
    ..weight = weight
    ..restSeconds = restSeconds;
}

class _Grouping {
  const _Grouping({
    this.label,
    this.circuitRounds,
    this.limit,
    this.inlineExercises = const [],
  });

  final String? label;
  final int? circuitRounds;

  /// Lifts a `Superset:` (2) or `Tri-set:` (3) header holds before it closes.
  final int? limit;
  final List<String> inlineExercises;
}

List<String> _inlineParts(String remainder) {
  final text = remainder.trim();
  if (text.isEmpty) return const [];
  if (_isJoinedLiftName(text)) return [text];
  return [
    for (final part in text.split(
      RegExp(
        r'\s+[+&/]\s+|\s*;\s*|\s+then\s+|\s+and\s+',
        caseSensitive: false,
      ),
    ))
      if (part.trim().isNotEmpty) part.trim(),
  ];
}

_Grouping? _groupingLine(String line) {
  final trimmed = line.trim();
  final circuit = RegExp(
    r'^(?:circuits?|amrap\s+circuit|emom)\s*(?:[:\-–]|\b)\s*(.*)$',
    caseSensitive: false,
  ).firstMatch(trimmed);
  if (circuit != null) {
    var remainder = circuit.group(1)!.trim();
    var rounds = 3;
    final count = RegExp(
      r'^\(?\s*(?:x\s*(\d+)|(\d+)\s*(?:rounds?|x|times))\s*\)?\s*[:\-–]?\s*',
      caseSensitive: false,
    ).firstMatch(remainder);
    if (count != null) {
      rounds = int.tryParse(count.group(1) ?? count.group(2)!) ?? 3;
      remainder = remainder.substring(count.end).trim();
    }
    return _Grouping(
      circuitRounds: rounds < 1 ? 1 : (rounds > 30 ? 30 : rounds),
      inlineExercises: _inlineParts(remainder),
    );
  }
  final rounds = RegExp(
    r'^(\d+)\s+rounds?\s*(?:of)?\s*:?\s*(.*)$',
    caseSensitive: false,
  ).firstMatch(trimmed);
  if (rounds != null) {
    final count = int.tryParse(rounds.group(1)!) ?? 3;
    return _Grouping(
      circuitRounds: count < 1 ? 1 : (count > 30 ? 30 : count),
      inlineExercises: _inlineParts(rounds.group(2)!),
    );
  }
  final group = RegExp(
    r'^(super\s*-?\s*sets?|ss|giant\s*-?\s*sets?|tri\s*-?\s*sets?)\s*([a-z])?\s*(?:[:\-–]\s*(.*)|$)',
    caseSensitive: false,
  ).firstMatch(trimmed);
  if (group == null) return null;
  final kind = group.group(1)!.toLowerCase();
  final int? limit;
  if (kind.startsWith('giant')) {
    limit = null;
  } else if (kind.startsWith('tri')) {
    limit = 3;
  } else {
    limit = 2;
  }
  final parts = _inlineParts(group.group(3) ?? '');
  return _Grouping(
    label: group.group(2)?.toUpperCase(),
    limit: parts.length > (limit ?? 0) ? null : limit,
    inlineExercises: parts,
  );
}

class _DropAttachment {
  const _DropAttachment({required this.weight, this.reps, required this.count});

  final String weight;
  final String? reps;
  final int count;
}

_DropAttachment? _dropAttachment(String line) {
  final head = RegExp(
    r'^drops?(?:\s*-?\s*sets?)?\s*[:\-–]?\s*(to\b)?\s*(.*)$',
    caseSensitive: false,
  ).firstMatch(line.trim());
  if (head == null) return null;
  final hasTo = head.group(1) != null;
  final body = head.group(2)!.trim();
  if (body.isEmpty) return const _DropAttachment(weight: '', count: 1);
  final countReps = RegExp(
    r'^(\d{1,2})\s*[x×]\s*(\d+(?:\s*[-–]\s*\d+)?)\s*(?:reps?)?$',
    caseSensitive: false,
  ).firstMatch(body);
  if (!hasTo && countReps != null && int.parse(countReps.group(1)!) <= 10) {
    final count = int.parse(countReps.group(1)!);
    return _DropAttachment(
      weight: '',
      reps: countReps.group(2)!.replaceAll(' ', ''),
      count: count < 1 ? 1 : count,
    );
  }
  final weighted = RegExp(
    r'^@?\s*(\d+(?:\.\d+)?)\s*(?:lb|lbs|kg)?(?:\s*(?:[x×]|for)\s*(\d+(?:\s*[-–]\s*\d+)?)\s*(?:reps?)?)?$',
    caseSensitive: false,
  ).firstMatch(body);
  if (weighted == null) return null;
  return _DropAttachment(
    weight: weighted.group(1)!,
    reps: weighted.group(2)?.replaceAll(' ', ''),
    count: 1,
  );
}

/// Reps from [start] toward [end], stepping by [step], always including [end].
List<int> repLadder({required int start, required int end, int step = 2}) {
  final size = step < 1 ? 1 : step;
  if (start == end) return [start];
  final values = <int>[];
  if (start > end) {
    for (var value = start; value >= end; value -= size) {
      values.add(value);
    }
  } else {
    for (var value = start; value <= end; value += size) {
      values.add(value);
    }
  }
  if (values.isEmpty || values.last != end) values.add(end);
  return values;
}

/// Where the plan the AI should convert comes from.
enum PromptSource { text, image, document }

enum PromptUnits { lb, kg, asWritten }

/// Choices on the prompt builder. Each one changes the text that is copied.
class PromptOptions {
  const PromptOptions({
    this.multipleWorkouts = true,
    this.source = PromptSource.text,
    this.units = PromptUnits.lb,
    this.keepNotes = true,
    this.includeWarmups = false,
    this.keepWeights = true,
    this.allWeeks = false,
  });

  final bool multipleWorkouts;
  final PromptSource source;
  final PromptUnits units;
  final bool keepNotes;
  final bool includeWarmups;
  final bool keepWeights;
  final bool allWeeks;

  PasteMode get pasteMode =>
      multipleWorkouts ? PasteMode.multipleWorkouts : PasteMode.singleWorkout;

  PromptOptions copyWith({
    bool? multipleWorkouts,
    PromptSource? source,
    PromptUnits? units,
    bool? keepNotes,
    bool? includeWarmups,
    bool? keepWeights,
    bool? allWeeks,
  }) {
    return PromptOptions(
      multipleWorkouts: multipleWorkouts ?? this.multipleWorkouts,
      source: source ?? this.source,
      units: units ?? this.units,
      keepNotes: keepNotes ?? this.keepNotes,
      includeWarmups: includeWarmups ?? this.includeWarmups,
      keepWeights: keepWeights ?? this.keepWeights,
      allWeeks: allWeeks ?? this.allWeeks,
    );
  }

  Map<String, Object?> toJson() => {
    'multipleWorkouts': multipleWorkouts,
    'source': source.name,
    'units': units.name,
    'keepNotes': keepNotes,
    'includeWarmups': includeWarmups,
    'keepWeights': keepWeights,
    'allWeeks': allWeeks,
  };

  static PromptOptions fromJson(Object? raw) {
    if (raw is! Map) return const PromptOptions();
    T pick<T extends Enum>(List<T> values, Object? name, T fallback) {
      for (final value in values) {
        if (value.name == name) return value;
      }
      return fallback;
    }

    bool flag(String key, bool fallback) {
      final value = raw[key];
      return value is bool ? value : fallback;
    }

    return PromptOptions(
      multipleWorkouts: flag('multipleWorkouts', true),
      source: pick(PromptSource.values, raw['source'], PromptSource.text),
      units: pick(PromptUnits.values, raw['units'], PromptUnits.lb),
      keepNotes: flag('keepNotes', true),
      includeWarmups: flag('includeWarmups', false),
      keepWeights: flag('keepWeights', true),
      allWeeks: flag('allWeeks', false),
    );
  }
}

/// Text a person pastes into any AI, with their plan, to get LiftBig's format.
String buildLiftBigPrompt([PromptOptions options = const PromptOptions()]) {
  final source = switch (options.source) {
    PromptSource.text => 'The plan is pasted at the end of this message.',
    PromptSource.image =>
      'The plan is in the attached image(s). Read every row, column, and margin note, including small or handwritten text. Keep the order top to bottom, then left to right.',
    PromptSource.document =>
      'The plan is in the attached file (PDF, spreadsheet, or document). Read every page, sheet, and tab. In a table, the sets, reps, weight, and rest on a row belong to the exercise on that row.',
  };
  final units = switch (options.units) {
    PromptUnits.lb =>
      '- Weights are in pounds. Convert kilograms to pounds (multiply by 2.2, round to the nearest 5). Write only the number.',
    PromptUnits.kg =>
      '- Weights are in kilograms. Convert pounds to kilograms (divide by 2.2, round to the nearest 2.5). Write only the number.',
    PromptUnits.asWritten => '- Copy weight numbers exactly as written. Write only the number.',
  };
  final weights = options.keepWeights
      ? units
      : '- Leave every weight off. The lifter will fill weights in inside LiftBig.';
  final structure = options.multipleWorkouts
      ? '- Start every workout with a line "Day: <name>", using the plan\'s own name for it, such as "Day: Heavy Chest and Back" or "Day: Monday - Push". Day lines are the only thing that starts a new workout, so never write a workout name any other way. Put a blank line between workouts. Keep the plan\'s workout order.'
      : '- This is ONE workout. Write "Day: <name>" on the first line, using the plan\'s title or a short name such as "Full Body". Never split it into more than one Day, even if it has sections such as "Main lifts" or "Finisher"; put a section name in a Note instead.';
  final weeks = options.multipleWorkouts
      ? (options.allWeeks
            ? '- If the program runs several weeks, write every week\'s workouts as their own Day, named like "Day: Week 2 - Upper A".'
            : '- If the program runs several weeks, write only Week 1. Describe how it progresses in a "Day note:" on the first Day.')
      : '- If the plan lists several weeks, write only Week 1 and describe the progression in a "Day note:".';
  final warmups = options.includeWarmups
      ? '- Keep warm-up sets: count them in that exercise\'s sets and add "Note: includes N warm-up sets". Leave out general warm-ups like stretching or foam rolling.'
      : '- Leave out warm-up sets and general warm-ups (stretching, foam rolling, easy cardio).';
  final notes = options.keepNotes
      ? '- Everything else about an exercise (RPE, RIR, tempo, % of 1RM, to failure, pauses, each side, cues, swaps) goes on its own line directly under it, starting with "Note:", such as "Note: RPE 8, 3-1-1 tempo". A note about the whole workout goes right under its Day line as "Day note: ...".'
      : '- Leave out coaching notes, cues, RPE, RIR, and tempo. Keep only exercises, sets, reps, weight, and rest.';
  final example = options.multipleWorkouts
      ? '''
Day: Upper A
Day note: Heavy week. Add 5 lb when every set hits the top of the range.
Bench Press 4x6-8 @ 185
Rest 2 min
Note: RPE 8
A1. Pull-Up 3x8
A2. Dumbbell Shoulder Press 3x10 @ 50
Rest 90s
Triceps Pushdown 3x12-15
Drop to 30

Day: Lower A
Back Squat 5x5 @ 225
Romanian Deadlift 12@135, 10@155, 8@175
Circuit: 3 rounds
Plank 1x45s
Walking Lunge 1x12'''
      : '''
Day: Heavy Chest and Back
Bench Press 4x6-8 @ 185
Rest 2 min
Note: RPE 8
A1. Barbell Row 3x8 @ 135
A2. Incline Dumbbell Press 3x10 @ 60
Rest 90s
Cable Fly 3x12-15
Drop to 30''';

  return '''
You are converting a workout plan so it can be imported into LiftBig.

LiftBig is a strength-training app. It logs every set's reps and weight, runs rest timers, shows form cues and videos for each exercise, and saves plans as reusable workouts the lifter will follow for weeks. Your answer is pasted straight into LiftBig's importer, which reads it line by line, so follow the format exactly.

$source

RULES
- Reply with only the converted plan as plain text. No introduction, summary, headings, tables, markdown, bold, or code fences.
- Never invent anything. If the plan does not give sets, reps, weight, or rest, leave it out. Do not add exercises, cues, or progressions.
- Keep every exercise, in order. Use the standard gym name with its equipment so LiftBig can match its exercise library: expand shorthand such as DB to Dumbbell, BB to Barbell, KB to Kettlebell, RDL to Romanian Deadlift, OHP to Overhead Press, and fix obvious typos.
- Write exactly one exercise on each physical line. Never join exercises with "+", "/", "&", "and", commas, or semicolons.
- If something is unclear, use the most literal reading and explain it in a Note rather than guessing.

FORMAT
$structure
- Exercise line: Name SETSxREPS @ WEIGHT, such as "Bench Press 3x8-12 @ 185". Reps can be a range (8-12), AMRAP, or a time for holds and cardio ("Plank 3x45s", "Incline Walk 1x20 min"). Leave "@ WEIGHT" off when there is none.
$weights
- Rest goes on its own line under the exercise: "Rest 90s" or "Rest 2 min".
$notes
$warmups
$weeks

GROUPS (only when the plan really groups exercises)
- Superset, tri-set, or giant set: put every member on its own separate line, labeled A1., A2., A3., then B1., B2., etc. Never write an inline form such as "Superset: Bench Press + Barbell Row".
- Circuit: a line "Circuit: 3 rounds" (use the plan's round count), one exercise per line, then a blank line.
- Drop set: one line per drop under the exercise: "Drop to 135", or "Drop to 135 x 8" when reps are given.
- Pyramid, ladder, or sets that change: put every set on one line as reps@weight separated by commas: "Bench Press 12@135, 10@155, 8@175". If the weight stays the same: "Bench Press 12, 10, 8 @ 135".

EXAMPLE OF THE EXACT FORMAT
$example
${options.source == PromptSource.text ? '\nPlan:\n' : ''}''';
}

/// The prompt with default choices, for places that do not show the builder.
final String liftBigPastePrompt = buildLiftBigPrompt();
