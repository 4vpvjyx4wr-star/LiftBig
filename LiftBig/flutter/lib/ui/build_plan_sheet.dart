import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../catalog/lift_search.dart';
import '../catalog/liftbig_catalog.dart';
import '../ids.dart';
import '../journal/journal_repository.dart';
import '../journal/lift_name_convergence.dart';
import '../journal/set_prescription.dart';
import '../plans/custom_plans.dart';
import '../plans/pasted_plan.dart';
import '../plans/plan_drafts.dart';
import '../theme.dart';
import 'exercise_info_sheet.dart';
import 'keyboard_dismiss.dart';
import 'liftbig_sheet.dart';
import 'motion.dart';
import 'pyramid_sheet.dart';
import 'set_value_sheet.dart';
import 'workout_shuffle_sheet.dart';

/// Returns true when a plan was saved into `templates_json`.
Future<bool> showBuildPlanSheet(
  BuildContext context, {
  required LiftBigCatalog catalog,
  required JournalRepository journal,
  ParsedPlan? initial,
  String? replacePlanId,
}) async {
  final saved = await showLiftBigSheet<bool>(
    context,
    isDismissible: false,
    enableDrag: false,
    builder: (context) => SizedBox(
      height: liftBigPreferredHeight(context, 0.92),
      child: _BuildPlanSheet(
        catalog: catalog,
        journal: journal,
        initial: initial,
        replacePlanId: replacePlanId,
      ),
    ),
  );
  return saved == true;
}

Future<bool> showPastePlanSheet(
  BuildContext context, {
  required LiftBigCatalog catalog,
  required JournalRepository journal,
}) async {
  final parsed = await _pasteUntilParsed(
    context,
    catalog: catalog,
    journal: journal,
    draftKey: SettingKeys.pastePlanDraft,
  );
  if (parsed == null || !context.mounted) return false;
  return showBuildPlanSheet(
    context,
    catalog: catalog,
    journal: journal,
    initial: parsed,
  );
}

/// Paste UI for one day: returns a workout ready to log, without saving a plan.
Future<CatalogWorkout?> showPasteWorkoutForDaySheet(
  BuildContext context, {
  required LiftBigCatalog catalog,
  required JournalRepository journal,
}) async {
  final parsed = await _pasteUntilParsed(
    context,
    catalog: catalog,
    journal: journal,
    draftKey: SettingKeys.pasteWorkoutDraft,
    title: 'Paste a plan',
    detail:
        'Paste your workout here, one lift on each line. If the notes are a mess, tap the "i" on the top right of this page, copy the prompt, and have any AI rewrite them. Then paste what it gives you into this box.',
    hintText:
        'Example (replace with yours)\nBench Press 3x8-12 @ 185\nRest 90s\nA1. Pull-Up 3x8\nA2. Dumbbell Curl 3x12 @ 30',
    boxName: 'Paste a plan',
    singleWorkout: true,
  );
  if (parsed == null || parsed.workouts.isEmpty) return null;
  await journal.clearLocalDraft(SettingKeys.pasteWorkoutDraft);
  return catalogWorkoutFromBuilt(parsed.workouts.first, id: 'pasted');
}

/// Opens the paste sheet until parse finds exercises, or the lifter leaves.
///
/// A failed parse reopens the same text instead of dropping it.
Future<ParsedPlan?> _pasteUntilParsed(
  BuildContext context, {
  required LiftBigCatalog catalog,
  required JournalRepository journal,
  required String draftKey,
  String title = 'Paste a plan',
  String? detail,
  String? hintText,
  String boxName = 'Paste a plan',
  bool singleWorkout = false,
}) async {
  String? retryText;
  PasteMode? retryMode;
  while (true) {
    if (!context.mounted) return null;
    final pasted = await showLiftBigSheet<_PasteResult>(
      context,
      isDismissible: false,
      enableDrag: false,
      builder: (context) => sheetAboveKeyboard(
        context,
        _PastePlanSheet(
          journal: journal,
          draftKey: draftKey,
          title: title,
          detail: detail ??
              'Paste your plan here. A day name, then one lift on each line, is plenty. If what you have is messy, tap the "i" on the top right of this page, copy the prompt, and let any AI tidy it before you paste it in.',
          hintText: hintText ??
              'Example (replace with yours)\nDay: Push\nBench Press 3x8-12 @ 185\nRest 90s\n\nDay: Pull\nBarbell Row 4x6 @ 135',
          boxName: boxName,
          singleWorkout: singleWorkout,
          initialText: retryText,
          initialMode: retryMode,
        ),
      ),
    );
    if (pasted == null || !context.mounted) return null;
    final parsed = parsePastedPlan(
      pasted.text,
      catalog.lifts,
      mode: singleWorkout ? PasteMode.singleWorkout : pasted.mode,
    );
    if (parsed != null && parsed.workouts.isNotEmpty) return parsed;
    showLiftBigNotice(context, 'No exercises were found in that text.');
    retryText = pasted.text;
    retryMode = pasted.mode;
  }
}

Future<bool> confirmDiscardPlanWork(
  BuildContext context, {
  required String title,
  required String message,
}) async {
  final discard = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(title),
      content: Text(message),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: const Text('Keep editing'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(context, true),
          child: const Text('Discard'),
        ),
      ],
    ),
  );
  return discard == true;
}

class LiftChoice {
  const LiftChoice.library(this.lift) : customName = null;
  const LiftChoice.custom(this.customName) : lift = null;

  final LibraryLift? lift;
  final String? customName;
}

class _DraftExercise {
  _DraftExercise({
    this.lift,
    this.customName = '',
    String? sets,
    String? reps,
    String? weight,
    this.supersetGroupId,
    this.supersetLabel,
    this.supersetOrder,
    this.targetRestSeconds,
    this.holdSeconds,
    this.isCircuit = false,
    this.notes = '',
    List<BuiltPlanSet>? prescribedSets,
  }) : sets = TextEditingController(text: sets ?? '$defaultBuiltSetCount'),
       reps = TextEditingController(text: reps ?? defaultBuiltReps),
       weight = TextEditingController(text: weight ?? ''),
       prescribedSets = prescribedSets == null ? null : [...prescribedSets] {
    _rememberFields();
    this.sets.addListener(_onFieldEdited);
    this.reps.addListener(_onFieldEdited);
    this.weight.addListener(_onFieldEdited);
  }

  factory _DraftExercise.fromBuilt(BuiltPlanExercise exercise) {
    return _DraftExercise(
      lift: exercise.lift,
      customName: exercise.customName ?? '',
      sets: '${exercise.setCount}',
      reps: exercise.targetReps,
      weight: exercise.targetWeight,
      supersetGroupId: exercise.supersetGroupId,
      supersetLabel: exercise.supersetLabel,
      supersetOrder: exercise.supersetOrder,
      targetRestSeconds: exercise.targetRestSeconds,
      holdSeconds: exercise.holdSeconds,
      isCircuit: exercise.isCircuit,
      notes: exercise.notes ?? '',
      prescribedSets: exercise.prescribedSets,
    );
  }

  factory _DraftExercise.fromDraft(
    PlanBuilderDraftExercise draft,
    List<LibraryLift> lifts,
  ) {
    final lift = draft.liftIn(lifts);
    return _DraftExercise(
      lift: lift,
      customName: lift == null
          ? (draft.customName.trim().isEmpty ? (draft.libraryId ?? '') : draft.customName)
          : '',
      sets: draft.sets,
      reps: draft.reps,
      weight: draft.weight,
      supersetGroupId: draft.supersetGroupId,
      supersetLabel: draft.supersetLabel,
      supersetOrder: draft.supersetOrder,
      targetRestSeconds: draft.targetRestSeconds,
      holdSeconds: draft.holdSeconds,
      isCircuit: draft.isCircuit,
      notes: draft.notes,
      prescribedSets: draft.prescribedSets,
    );
  }

  PlanBuilderDraftExercise toDraft() {
    return PlanBuilderDraftExercise(
      libraryId: lift?.id,
      customName: customName,
      sets: sets.text,
      reps: reps.text,
      weight: weight.text,
      supersetGroupId: supersetGroupId,
      supersetLabel: supersetLabel,
      supersetOrder: supersetOrder,
      targetRestSeconds: targetRestSeconds,
      holdSeconds: holdSeconds,
      isCircuit: isCircuit,
      notes: notes,
      prescribedSets: prescribedSets == null ? null : [...prescribedSets!],
    );
  }

  final key = UniqueKey();
  LibraryLift? lift;
  String customName;
  String? supersetGroupId;
  String? supersetLabel;
  int? supersetOrder;
  int? targetRestSeconds;
  int? holdSeconds;
  bool isCircuit;
  String notes;
  List<BuiltPlanSet>? prescribedSets;
  final TextEditingController sets;
  final TextEditingController reps;
  final TextEditingController weight;
  String _setsStamp = '';
  String _repsStamp = '';
  String _weightStamp = '';

  void _rememberFields() {
    _setsStamp = sets.text;
    _repsStamp = reps.text;
    _weightStamp = weight.text;
  }

  void _onFieldEdited() {
    if (sets.text == _setsStamp &&
        reps.text == _repsStamp &&
        weight.text == _weightStamp) {
      return;
    }
    prescribedSets = null;
    _rememberFields();
  }

  void adoptPrescription(List<BuiltPlanSet> rows) {
    prescribedSets = rows;
    sets.removeListener(_onFieldEdited);
    reps.removeListener(_onFieldEdited);
    weight.removeListener(_onFieldEdited);
    sets.text = '${rows.length}';
    if (rows.isNotEmpty) {
      reps.text = rows.map((set) => set.reps).where((reps) => reps.isNotEmpty).join(', ');
      weight.text = rows.first.weight;
    }
    _rememberFields();
    sets.addListener(_onFieldEdited);
    reps.addListener(_onFieldEdited);
    weight.addListener(_onFieldEdited);
  }

  void clearGroup() {
    supersetGroupId = null;
    supersetLabel = null;
    supersetOrder = null;
  }

  String get label {
    if (lift != null) return lift!.name;
    final written = customName.trim();
    return written.isEmpty ? 'Lift' : written;
  }

  void dispose() {
    sets.removeListener(_onFieldEdited);
    reps.removeListener(_onFieldEdited);
    weight.removeListener(_onFieldEdited);
    sets.dispose();
    reps.dispose();
    weight.dispose();
  }
}

class _DraftWorkout {
  _DraftWorkout({
    String name = 'Workout',
    String notes = '',
    List<_DraftExercise>? exercises,
  }) : name = TextEditingController(text: name),
       notes = TextEditingController(text: notes),
       showNotes = notes.trim().isNotEmpty,
       exercises = exercises ?? <_DraftExercise>[];

  final key = UniqueKey();
  final TextEditingController name;
  final TextEditingController notes;
  final List<_DraftExercise> exercises;
  bool collapsed = false;
  bool showNotes;

  factory _DraftWorkout.fromDraft(
    PlanBuilderDraftWorkout draft,
    List<LibraryLift> lifts,
  ) {
    final workout = _DraftWorkout(
      name: draft.name,
      notes: draft.notes,
      exercises: [
        for (final exercise in draft.exercises)
          _DraftExercise.fromDraft(exercise, lifts),
      ],
    );
    workout.collapsed = draft.collapsed;
    workout.showNotes = draft.showNotes || draft.notes.trim().isNotEmpty;
    return workout;
  }

  PlanBuilderDraftWorkout toDraft() {
    return PlanBuilderDraftWorkout(
      name: name.text,
      notes: notes.text,
      collapsed: collapsed,
      showNotes: showNotes,
      exercises: [for (final exercise in exercises) exercise.toDraft()],
    );
  }

  void dispose() {
    name.dispose();
    notes.dispose();
    for (final exercise in exercises) {
      exercise.dispose();
    }
  }
}

/// Clears groups broken up by a move or removal, drops one-lift groups, and
/// numbers each remaining group 1..n in list order.
void _settleDraftGroups(List<_DraftExercise> exercises) {
  final closed = <String>{};
  String? previous;
  for (final exercise in exercises) {
    final id = exercise.supersetGroupId;
    if (id != null && id != previous && closed.contains(id)) {
      exercise.clearGroup();
    }
    if (previous != null && previous != exercise.supersetGroupId) {
      closed.add(previous);
    }
    previous = exercise.supersetGroupId;
  }
  final sizes = <String, int>{};
  for (final exercise in exercises) {
    final id = exercise.supersetGroupId;
    if (id != null) sizes[id] = (sizes[id] ?? 0) + 1;
  }
  final orders = <String, int>{};
  for (final exercise in exercises) {
    final id = exercise.supersetGroupId;
    if (id == null) continue;
    if ((sizes[id] ?? 0) < 2) {
      exercise.clearGroup();
      continue;
    }
    exercise.supersetOrder = orders[id] = (orders[id] ?? 0) + 1;
  }
}

class _BuildPlanSheet extends StatefulWidget {
  const _BuildPlanSheet({
    required this.catalog,
    required this.journal,
    this.initial,
    this.replacePlanId,
  });

  final LiftBigCatalog catalog;
  final JournalRepository journal;
  final ParsedPlan? initial;
  final String? replacePlanId;

  @override
  State<_BuildPlanSheet> createState() => _BuildPlanSheetState();
}

class _BuildPlanSheetState extends State<_BuildPlanSheet> {
  late final TextEditingController _planName;
  late final List<_DraftWorkout> _workouts;
  var _saving = false;
  var _discarded = false;
  var _allowPop = false;
  var _draftReady = false;
  String _baseline = '';

  @override
  void initState() {
    super.initState();
    final initial = widget.initial;
    _planName = TextEditingController(text: initial?.name ?? '');
    if (initial == null || initial.workouts.isEmpty) {
      _workouts = [_DraftWorkout()];
    } else {
      _workouts = [
        for (final workout in initial.workouts)
          _DraftWorkout(
            name: workout.name,
            notes: workout.notes,
            exercises: [
              for (final exercise in workout.exercises)
                _DraftExercise.fromBuilt(exercise),
            ],
          ),
      ];
      for (final workout in _workouts) {
        _settleDraftGroups(workout.exercises);
      }
    }
    _planName.addListener(_persistDraft);
    for (final workout in _workouts) {
      _hookWorkout(workout);
    }
    _baseline = _encodeDraft().encode();
    _restoreDraft();
  }

  @override
  void dispose() {
    if (!_discarded) _persistDraft();
    _planName.dispose();
    for (final workout in _workouts) {
      workout.dispose();
    }
    super.dispose();
  }

  bool get _fromPaste =>
      widget.initial != null && widget.replacePlanId == null;

  PlanBuilderDraft _encodeDraft() {
    return PlanBuilderDraft(
      replacePlanId: widget.replacePlanId,
      name: _planName.text,
      workouts: [for (final workout in _workouts) workout.toDraft()],
    );
  }

  bool get _hasUnsavedWork {
    final draft = _encodeDraft();
    if (draft.isEmpty) return false;
    if (_fromPaste) return true;
    if (widget.replacePlanId != null) return draft.encode() != _baseline;
    return true;
  }

  void _hookWorkout(_DraftWorkout workout) {
    workout.name.addListener(_persistDraft);
    workout.notes.addListener(_persistDraft);
    for (final exercise in workout.exercises) {
      _hookExercise(exercise);
    }
  }

  void _hookExercise(_DraftExercise exercise) {
    exercise.sets.addListener(_persistDraft);
    exercise.reps.addListener(_persistDraft);
    exercise.weight.addListener(_persistDraft);
  }

  Future<void> _restoreDraft() async {
    if (_fromPaste) {
      _draftReady = true;
      _persistDraft();
      return;
    }
    try {
      final raw = await widget.journal.localDraftJson(SettingKeys.planBuilderDraft);
      final draft = PlanBuilderDraft.decode(raw);
      if (!mounted || draft == null || !draft.matches(widget.replacePlanId)) {
        return;
      }
      if (_encodeDraft().encode() != _baseline) return;
      setState(() {
        _planName.text = draft.name;
        for (final workout in _workouts) {
          workout.dispose();
        }
        _workouts
          ..clear()
          ..addAll([
            for (final workout in draft.workouts)
              _DraftWorkout.fromDraft(workout, widget.catalog.lifts),
          ]);
        if (_workouts.isEmpty) _workouts.add(_DraftWorkout());
        for (final workout in _workouts) {
          _settleDraftGroups(workout.exercises);
          _hookWorkout(workout);
        }
      });
    } finally {
      _draftReady = true;
    }
  }

  void _persistDraft() {
    if (!_draftReady || _discarded || _saving) return;
    final draft = _encodeDraft();
    if (draft.isEmpty) {
      widget.journal.clearLocalDraft(SettingKeys.planBuilderDraft);
      return;
    }
    widget.journal.setLocalDraftJson(
      SettingKeys.planBuilderDraft,
      draft.encode(),
    );
  }

  Future<void> _requestClose() async {
    if (_hasUnsavedWork) {
      final discard = await confirmDiscardPlanWork(
        context,
        title: 'Discard this plan?',
        message: 'The unsaved plan will be cleared.',
      );
      if (!discard || !mounted) return;
      _discarded = true;
      await widget.journal.clearLocalDraft(SettingKeys.planBuilderDraft);
    } else {
      _discarded = true;
      if (_encodeDraft().isEmpty) {
        await widget.journal.clearLocalDraft(SettingKeys.planBuilderDraft);
      }
    }
    if (!mounted) return;
    _allowPop = true;
    Navigator.pop(context, false);
  }

  LibraryLift? _libraryMatch(_DraftExercise exercise) {
    if (exercise.lift != null) return exercise.lift;
    final name = exercise.customName.trim();
    if (name.isEmpty) return null;
    return matchLoggedLibraryLift(widget.catalog.lifts, name: name);
  }

  void _openInfo(_DraftExercise exercise, LibraryLift lift) {
    showExerciseInfoSheet(
      context,
      journal: widget.journal,
      exerciseName: exercise.label,
      libraryId: lift.id,
    );
  }

  Future<LiftChoice?> _pickLift() {
    return showLiftBigSheet<LiftChoice>(
      context,
      builder: (context) => SizedBox(
        height: liftBigPreferredHeight(context, 0.8),
        child: _LiftPicker(lifts: widget.catalog.lifts),
      ),
    );
  }

  void _applyChoice(_DraftExercise exercise, LiftChoice choice) {
    if (choice.lift != null) {
      exercise.lift = choice.lift;
      exercise.customName = '';
      return;
    }
    exercise.lift = null;
    exercise.customName = choice.customName ?? '';
  }

  Future<void> _addExercise(_DraftWorkout workout) async {
    final choice = await _pickLift();
    if (choice == null || !mounted) return;
    setState(() {
      final exercise = _DraftExercise();
      _applyChoice(exercise, choice);
      _hookExercise(exercise);
      workout.exercises.add(exercise);
      workout.collapsed = false;
    });
  }

  Future<void> _shuffleInto(_DraftWorkout workout) async {
    final result = await showDayShuffleSheet(
      context,
      catalog: widget.catalog,
    );
    if (result == null || !mounted) return;
    setState(() {
      for (final lift in result.lifts) {
        final exercise = lift.isCardio
            ? _DraftExercise(
                lift: lift,
                sets: '1',
                reps: '30',
                holdSeconds: 30,
              )
            : _DraftExercise(lift: lift);
        _hookExercise(exercise);
        workout.exercises.add(exercise);
      }
      workout.collapsed = false;
    });
  }

  Future<void> _pasteInto(_DraftWorkout workout) async {
    final parsed = await _pasteUntilParsed(
      context,
      catalog: widget.catalog,
      journal: widget.journal,
      draftKey: SettingKeys.pasteExercisesDraft,
      title: 'Paste exercises',
      detail:
          'Paste this workout here, one lift on each line. If the notes are a mess, tap the "i" on the top right of this page, copy the prompt, and have any AI rewrite them. Then paste what it gives you into this box.',
      hintText:
          'Example (replace with yours)\nBench Press 3x8-12 @ 185\nRest 90s\nA1. Pull-Up 3x8\nA2. Dumbbell Curl 3x12 @ 30',
      boxName: 'Paste exercises',
      singleWorkout: true,
    );
    if (parsed == null || !mounted) return;
    await widget.journal.clearLocalDraft(SettingKeys.pasteExercisesDraft);
    if (!mounted) return;
    setState(() {
      final session = parsed.workouts.first;
      final defaultName = workout.name.text.trim().isEmpty ||
          workout.name.text.trim() == 'Workout';
      if (defaultName && session.name != 'Workout') {
        workout.name.text = session.name;
      }
      if (session.notes.trim().isNotEmpty) {
        final existing = workout.notes.text.trim();
        workout.notes.text =
            existing.isEmpty ? session.notes.trim() : '$existing\n${session.notes.trim()}';
        workout.showNotes = true;
      }
      final used = {
        for (final item in workout.exercises)
          if (item.supersetLabel != null) item.supersetLabel!,
      };
      final relabel = <String, String>{};
      for (final exercise in session.exercises) {
        final draft = _DraftExercise.fromBuilt(exercise);
        final group = draft.supersetGroupId;
        if (group != null) {
          draft.supersetLabel = relabel.putIfAbsent(group, () {
            final wanted = draft.supersetLabel ?? 'A';
            if (!used.contains(wanted)) {
              used.add(wanted);
              return wanted;
            }
            final label = _freeLabel(used);
            used.add(label);
            return label;
          });
        }
        _hookExercise(draft);
        workout.exercises.add(draft);
      }
      workout.collapsed = false;
      _settleDraftGroups(workout.exercises);
    });
  }

  Future<void> _editRest(_DraftExercise exercise) async {
    final picked = await showRestDurationDialog(
      context,
      initialSeconds: exercise.targetRestSeconds ?? 90,
      title: 'Rest',
    );
    if (picked == null || !mounted) return;
    setState(() => exercise.targetRestSeconds = picked);
  }

  Future<void> _editDuration(_DraftExercise exercise) async {
    final picked = await showRestDurationDialog(
      context,
      initialSeconds: exercise.holdSeconds ?? 30,
      title: 'Hold',
    );
    if (picked == null || !mounted) return;
    setState(() => exercise.holdSeconds = picked);
  }

  Future<void> _editNote(_DraftExercise exercise) async {
    final controller = TextEditingController(text: exercise.notes);
    final saved = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Note for ${exercise.label}'),
        content: TextField(
          controller: controller,
          autofocus: true,
          minLines: 2,
          maxLines: 5,
          textCapitalization: TextCapitalization.sentences,
          decoration: const InputDecoration(
            hintText: 'RPE 8, 3-1-1 tempo, pause at the bottom…',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, controller.text.trim()),
            child: const Text('Save'),
          ),
        ],
      ),
    );
    controller.dispose();
    if (saved == null || !mounted) return;
    setState(() => exercise.notes = saved);
  }

  /// Links the lift at [index] with its neighbor, or unlinks it.
  void _toggleSuperset(_DraftWorkout workout, int index, {required bool withNext}) {
    final list = workout.exercises;
    final other = withNext ? index + 1 : index - 1;
    if (index < 0 || index >= list.length || other < 0 || other >= list.length) {
      return;
    }
    final current = list[index];
    final partner = list[other];
    setState(() {
      if (current.supersetGroupId != null &&
          current.supersetGroupId == partner.supersetGroupId) {
        current.clearGroup();
        if (index > 0 && index < list.length - 1) {
          final before = list[index - 1];
          final after = list[index + 1];
          if (before.supersetGroupId != null &&
              before.supersetGroupId == after.supersetGroupId) {
            // The middle lift left, so the lifts after it start their own group.
            final split = newId();
            final label = _nextSupersetLabel(workout);
            for (var i = index + 1; i < list.length; i++) {
              if (list[i].supersetGroupId != before.supersetGroupId) break;
              list[i]
                ..supersetGroupId = split
                ..supersetLabel = label;
            }
          }
        }
      } else {
        if (current.supersetGroupId != null) current.clearGroup();
        var group = partner.supersetGroupId;
        if (group == null) {
          group = newId();
          partner
            ..supersetGroupId = group
            ..supersetLabel = _nextSupersetLabel(workout);
        }
        current
          ..supersetGroupId = group
          ..supersetLabel = partner.supersetLabel;
      }
      _settleDraftGroups(list);
    });
  }

  void _removeFromSuperset(_DraftWorkout workout, int index) {
    final list = workout.exercises;
    if (index > 0 && list[index - 1].supersetGroupId == list[index].supersetGroupId) {
      _toggleSuperset(workout, index, withNext: false);
    } else {
      _toggleSuperset(workout, index, withNext: true);
    }
  }

  void _toggleCircuit(_DraftWorkout workout, int index, {required bool withNext}) {
    final list = workout.exercises;
    if (index < 0 || index >= list.length) return;
    final current = list[index];
    setState(() {
      if (current.isCircuit) {
        current.isCircuit = false;
        return;
      }
      final other = withNext ? index + 1 : index - 1;
      if (other < 0 || other >= list.length) return;
      list[other].isCircuit = true;
      current.isCircuit = true;
    });
  }

  void _move(_DraftWorkout workout, int index, int delta) {
    final list = workout.exercises;
    final target = index + delta;
    if (target < 0 || target >= list.length) return;
    setState(() {
      final moved = list.removeAt(index);
      list.insert(target, moved);
      _settleDraftGroups(list);
    });
  }

  void _removeExercise(_DraftWorkout workout, int index) {
    setState(() {
      final removed = workout.exercises.removeAt(index);
      removed.dispose();
      _settleDraftGroups(workout.exercises);
    });
  }

  void _addDrop(_DraftExercise exercise) {
    final count = int.tryParse(exercise.sets.text.trim()) ?? defaultBuiltSetCount;
    final existing = exercise.prescribedSets;
    final base = existing ??
        [
          for (var index = 0; index < (count < 1 ? 1 : count); index++)
            BuiltPlanSet(
              reps: exercise.holdSeconds == null ? exercise.reps.text.trim() : '',
              weight: exercise.weight.text.trim(),
              holdSeconds: exercise.holdSeconds,
            ),
        ];
    final lastWeight = base.isEmpty ? exercise.weight.text.trim() : base.last.weight;
    exercise.adoptPrescription([
      ...base,
      BuiltPlanSet(
        reps: exercise.holdSeconds == null ? exercise.reps.text.trim() : '',
        weight: lighterDropWeight(lastWeight),
        isDrop: true,
        holdSeconds: exercise.holdSeconds,
      ),
    ]);
    setState(() {});
  }

  Future<void> _pyramid(_DraftExercise exercise) async {
    final choice = await showPyramidSheet(context);
    if (choice == null || !mounted) return;
    final weights = pyramidWeights(
      reps: choice.reps,
      baseWeight: pyramidBaseWeight(
        exercise.prescribedSets
            ?.map((set) => (reps: set.reps, weight: set.weight))
            .toList(),
        fallback: exercise.weight.text.trim(),
      ),
      weightRises: choice.weightRises,
      step: choice.step,
    );
    exercise.adoptPrescription([
      for (var index = 0; index < choice.reps.length; index++)
        BuiltPlanSet(reps: '${choice.reps[index]}', weight: weights[index]),
    ]);
    setState(() {});
  }

  String _nextSupersetLabel(_DraftWorkout workout) {
    return _freeLabel({
      for (final item in workout.exercises)
        if (item.supersetLabel != null && item.supersetLabel!.isNotEmpty)
          item.supersetLabel!,
    });
  }

  Future<void> _matchExercise(_DraftExercise exercise) async {
    final choice = await _pickLift();
    if (choice == null || !mounted) return;
    setState(() => _applyChoice(exercise, choice));
  }

  Future<void> _save() async {
    if (_saving) return;
    final built = <BuiltPlanWorkout>[];
    for (final workout in _workouts) {
      final exercises = <BuiltPlanExercise>[];
      for (final exercise in workout.exercises) {
        final rawCount = exercise.sets.text.trim();
        final count = int.tryParse(rawCount);
        if (count == null || count < 1 || count > 30) {
          showLiftBigNotice(context, 'Enter a set count from 1 to 30.');
          return;
        }
        if (exercise.lift == null && exercise.customName.trim().isEmpty) {
          showLiftBigNotice(context, 'Name each exercise before saving.');
          return;
        }
        exercises.add(
          BuiltPlanExercise(
            lift: exercise.lift,
            customName: exercise.lift == null ? exercise.customName : null,
            setCount: count,
            targetReps: exercise.holdSeconds == null ? exercise.reps.text : '',
            targetWeight: exercise.weight.text,
            supersetGroupId: exercise.supersetGroupId,
            supersetLabel: exercise.supersetLabel,
            supersetOrder: exercise.supersetOrder,
            targetRestSeconds: exercise.targetRestSeconds,
            holdSeconds: exercise.holdSeconds,
            isCircuit: exercise.isCircuit,
            notes: exercise.notes.trim().isEmpty ? null : exercise.notes.trim(),
            prescribedSets:
                exercise.prescribedSets != null &&
                    exercise.prescribedSets!.length == count
                ? exercise.prescribedSets
                : null,
          ),
        );
      }
      built.add(
        BuiltPlanWorkout(
          name: workout.name.text,
          notes: workout.notes.text,
          exercises: exercises,
        ),
      );
    }
    final payload = appendBuiltPlanToTemplatesJson(
      existing: await widget.journal.templatesJson(),
      planName: _planName.text,
      workouts: built,
      createId: newId,
      replacePlanId: widget.replacePlanId,
    );
    if (!mounted) return;
    if (payload == null) {
      showLiftBigNotice(
        context,
        'Add a plan name and at least one exercise.',
      );
      return;
    }
    setState(() => _saving = true);
    for (final workout in built) {
      for (final exercise in workout.exercises) {
        final custom = exercise.customName?.trim() ?? '';
        if (exercise.lift == null && custom.isNotEmpty) {
          await widget.journal.upsertCustomLiftByName(name: custom);
        }
      }
    }
    await widget.journal.saveTemplatesJson(payload);
    await widget.journal.clearLocalDraft(SettingKeys.planBuilderDraft);
    await widget.journal.clearLocalDraft(SettingKeys.pastePlanDraft);
    if (!mounted) return;
    _discarded = true;
    _allowPop = true;
    liftBigConfirmHaptic();
    Navigator.pop(context, true);
  }

  void _addWorkout() {
    setState(() {
      final workout = _DraftWorkout(name: 'Workout ${_workouts.length + 1}');
      _hookWorkout(workout);
      _workouts.add(workout);
    });
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.liftBig;
    final exerciseCount = _workouts.fold<int>(
      0,
      (sum, workout) => sum + workout.exercises.length,
    );
    if (_draftReady) _persistDraft();
    return PopScope(
      canPop: _allowPop || !_hasUnsavedWork,
      onPopInvokedWithResult: (didPop, result) {
        if (didPop) return;
        _requestClose();
      },
      child: KeyboardDismiss(
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 8, 0),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    widget.replacePlanId == null
                        ? 'Build Your Own Plan'
                        : 'Edit Plan',
                    style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800),
                  ),
                ),
                IconButton(
                  tooltip: 'Close',
                  onPressed: _requestClose,
                  icon: const Icon(Icons.close),
                ),
              ],
            ),
          ),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
              children: [
                _PlanNameField(
                  controller: _planName,
                  workoutCount: _workouts.length,
                  exerciseCount: exerciseCount,
                ),
                const SizedBox(height: 16),
                for (var i = 0; i < _workouts.length; i++) ...[
                  _WorkoutEditor(
                    key: _workouts[i].key,
                    index: i,
                    workout: _workouts[i],
                    canRemove: _workouts.length > 1,
                    libraryMatch: _libraryMatch,
                    onChanged: () => setState(() {}),
                    onAddExercise: () => _addExercise(_workouts[i]),
                    onPaste: () => _pasteInto(_workouts[i]),
                    onShuffle: () => _shuffleInto(_workouts[i]),
                    onAction: (index, action) =>
                        _runAction(_workouts[i], index, action),
                    onInfo: _openInfo,
                    onRemove: () {
                      final removed = _workouts.removeAt(i);
                      removed.dispose();
                      setState(() {});
                    },
                  ),
                  const SizedBox(height: 14),
                ],
                _AddWorkoutButton(onPressed: _addWorkout),
                const SizedBox(height: 8),
              ],
            ),
          ),
          DecoratedBox(
            decoration: BoxDecoration(
              color: colors.card,
              border: Border(top: BorderSide(color: colors.border)),
            ),
            child: Padding(
              padding: EdgeInsets.fromLTRB(
                16,
                10,
                16,
                10 + MediaQuery.paddingOf(context).bottom,
              ),
              child: FilledButton.icon(
                onPressed: _saving ? null : _save,
                style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
                icon: const Icon(Icons.check_rounded),
                label: Text(
                  _saving
                      ? 'Saving…'
                      : widget.replacePlanId == null
                      ? 'Save Plan'
                      : 'Save Changes',
                ),
              ),
            ),
          ),
        ],
      ),
    ),
    );
  }

  void _runAction(_DraftWorkout workout, int index, _LiftAction action) {
    final exercise = workout.exercises[index];
    switch (action) {
      case _LiftAction.change:
        _matchExercise(exercise);
      case _LiftAction.rest:
        _editRest(exercise);
      case _LiftAction.clearRest:
        setState(() => exercise.targetRestSeconds = null);
      case _LiftAction.duration:
        _editDuration(exercise);
      case _LiftAction.clearDuration:
        setState(() => exercise.holdSeconds = null);
      case _LiftAction.note:
        _editNote(exercise);
      case _LiftAction.supersetPrevious:
        _toggleSuperset(workout, index, withNext: false);
      case _LiftAction.supersetNext:
        _toggleSuperset(workout, index, withNext: true);
      case _LiftAction.leaveSuperset:
        _removeFromSuperset(workout, index);
      case _LiftAction.circuitPrevious:
        _toggleCircuit(workout, index, withNext: false);
      case _LiftAction.circuitNext:
        _toggleCircuit(workout, index, withNext: true);
      case _LiftAction.leaveCircuit:
        _toggleCircuit(workout, index, withNext: false);
      case _LiftAction.drop:
        _addDrop(exercise);
      case _LiftAction.pyramid:
        _pyramid(exercise);
      case _LiftAction.clearPrescription:
        setState(() => exercise.prescribedSets = null);
      case _LiftAction.moveUp:
        _move(workout, index, -1);
      case _LiftAction.moveDown:
        _move(workout, index, 1);
      case _LiftAction.remove:
        _removeExercise(workout, index);
    }
  }
}

String _freeLabel(Set<String> used) {
  for (var i = 0; i < 26; i++) {
    final label = String.fromCharCode(65 + i);
    if (!used.contains(label)) return label;
  }
  return 'Z';
}

enum _LiftAction {
  change,
  rest,
  clearRest,
  duration,
  clearDuration,
  note,
  supersetPrevious,
  supersetNext,
  leaveSuperset,
  circuitPrevious,
  circuitNext,
  leaveCircuit,
  drop,
  pyramid,
  clearPrescription,
  moveUp,
  moveDown,
  remove,
}

class _PlanNameField extends StatelessWidget {
  const _PlanNameField({
    required this.controller,
    required this.workoutCount,
    required this.exerciseCount,
  });

  final TextEditingController controller;
  final int workoutCount;
  final int exerciseCount;

  @override
  Widget build(BuildContext context) {
    final colors = context.liftBig;
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            colors.primary.withValues(alpha: 0.18),
            colors.card,
          ],
        ),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: colors.primary.withValues(alpha: 0.35)),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'PLAN',
              style: TextStyle(
                color: colors.primary,
                fontSize: 11,
                fontWeight: FontWeight.w800,
                letterSpacing: 1.4,
              ),
            ),
            TextField(
              controller: controller,
              textCapitalization: TextCapitalization.words,
              style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800),
              decoration: InputDecoration(
                hintText: 'Name your plan',
                hintStyle: TextStyle(
                  color: colors.muted.withValues(alpha: 0.6),
                  fontWeight: FontWeight.w700,
                ),
                filled: false,
                isDense: true,
                contentPadding: const EdgeInsets.symmetric(vertical: 6),
                border: InputBorder.none,
                enabledBorder: InputBorder.none,
                focusedBorder: InputBorder.none,
              ),
              onTap: scheduleRevealFocusedField,
            ),
            const SizedBox(height: 6),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                _StatPill(
                  icon: Icons.calendar_view_week_rounded,
                  text: workoutCount == 1 ? '1 workout' : '$workoutCount workouts',
                ),
                _StatPill(
                  icon: Icons.fitness_center_rounded,
                  text: exerciseCount == 1 ? '1 exercise' : '$exerciseCount exercises',
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _StatPill extends StatelessWidget {
  const _StatPill({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    final colors = context.liftBig;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: colors.cardInner,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: colors.border),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 14, color: colors.muted),
            const SizedBox(width: 6),
            Text(
              text,
              style: TextStyle(
                color: colors.foreground,
                fontSize: 12,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _AddWorkoutButton extends StatelessWidget {
  const _AddWorkoutButton({required this.onPressed});

  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final colors = context.liftBig;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onPressed,
        borderRadius: BorderRadius.circular(18),
        child: DecoratedBox(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            border: Border.all(
              color: colors.primary.withValues(alpha: 0.5),
              width: 1.5,
            ),
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 16),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(Icons.add_circle_outline_rounded, color: colors.primary),
                const SizedBox(width: 8),
                Text(
                  'Add a workout day',
                  style: TextStyle(
                    color: colors.primary,
                    fontWeight: FontWeight.w800,
                    fontSize: 15,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// A run of lifts shown together: one lift, a superset or giant set, or a circuit.
class _Block {
  _Block(this.start, this.kind);
  final int start;
  final _BlockKind kind;
  int length = 1;
}

enum _BlockKind { single, superset, circuit }

List<_Block> _blocksFor(List<_DraftExercise> exercises) {
  final blocks = <_Block>[];
  for (var i = 0; i < exercises.length; i++) {
    final exercise = exercises[i];
    final last = blocks.isEmpty ? null : blocks.last;
    if (last != null && i > 0) {
      final previous = exercises[i - 1];
      final sameGroup = last.kind == _BlockKind.superset &&
          exercise.supersetGroupId != null &&
          exercise.supersetGroupId == previous.supersetGroupId;
      final sameCircuit = last.kind == _BlockKind.circuit &&
          exercise.isCircuit &&
          exercise.supersetGroupId == null;
      if (sameGroup || sameCircuit) {
        last.length += 1;
        continue;
      }
    }
    final kind = exercise.supersetGroupId != null
        ? _BlockKind.superset
        : exercise.isCircuit
        ? _BlockKind.circuit
        : _BlockKind.single;
    blocks.add(_Block(i, kind));
  }
  return blocks;
}

class _WorkoutEditor extends StatelessWidget {
  const _WorkoutEditor({
    super.key,
    required this.index,
    required this.workout,
    required this.canRemove,
    required this.libraryMatch,
    required this.onChanged,
    required this.onAddExercise,
    required this.onPaste,
    required this.onShuffle,
    required this.onAction,
    required this.onInfo,
    required this.onRemove,
  });

  final int index;
  final _DraftWorkout workout;
  final bool canRemove;
  final LibraryLift? Function(_DraftExercise exercise) libraryMatch;
  final VoidCallback onChanged;
  final VoidCallback onAddExercise;
  final VoidCallback onPaste;
  final VoidCallback onShuffle;
  final void Function(int index, _LiftAction action) onAction;
  final void Function(_DraftExercise exercise, LibraryLift lift) onInfo;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final colors = context.liftBig;
    final count = workout.exercises.length;
    return Material(
      color: colors.card,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: BorderSide(color: colors.border),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            color: colors.cardInner.withValues(alpha: 0.6),
            padding: const EdgeInsets.fromLTRB(12, 8, 4, 8),
            child: Row(
              children: [
                Container(
                  width: 34,
                  height: 34,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: colors.primary,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    '${index + 1}',
                    style: TextStyle(
                      color: colors.onPrimary,
                      fontWeight: FontWeight.w900,
                      fontSize: 16,
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      TextField(
                        controller: workout.name,
                        textCapitalization: TextCapitalization.words,
                        style: const TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w800,
                        ),
                        decoration: InputDecoration(
                          hintText: 'Day ${index + 1} name',
                          filled: false,
                          isDense: true,
                          contentPadding: EdgeInsets.zero,
                          border: InputBorder.none,
                          enabledBorder: InputBorder.none,
                          focusedBorder: InputBorder.none,
                        ),
                        onTap: scheduleRevealFocusedField,
                      ),
                      const SizedBox(height: 2),
                      Text(
                        count == 1 ? '1 exercise' : '$count exercises',
                        style: TextStyle(color: colors.muted, fontSize: 12),
                      ),
                    ],
                  ),
                ),
                PopupMenuButton<String>(
                  tooltip: 'Workout options',
                  icon: Icon(Icons.more_horiz_rounded, color: colors.muted),
                  onSelected: (value) {
                    if (value == 'notes') {
                      workout.showNotes = true;
                      workout.collapsed = false;
                      onChanged();
                    }
                    if (value == 'remove') onRemove();
                  },
                  itemBuilder: (context) => [
                    PopupMenuItem(
                      value: 'notes',
                      child: Text(
                        workout.notes.text.trim().isEmpty
                            ? 'Add workout notes'
                            : 'Edit workout notes',
                      ),
                    ),
                    if (canRemove)
                      const PopupMenuItem(value: 'remove', child: Text('Remove workout')),
                  ],
                ),
                IconButton(
                  tooltip: workout.collapsed ? 'Expand' : 'Collapse',
                  onPressed: () {
                    workout.collapsed = !workout.collapsed;
                    onChanged();
                  },
                  icon: AnimatedRotation(
                    turns: workout.collapsed ? -0.25 : 0,
                    duration: LiftBigMotion.quick,
                    curve: LiftBigMotion.standard,
                    child: const Icon(Icons.expand_more_rounded),
                  ),
                ),
              ],
            ),
          ),
          AnimatedSize(
            duration: LiftBigMotion.medium,
            curve: LiftBigMotion.standard,
            alignment: Alignment.topCenter,
            child: workout.collapsed
                ? const SizedBox(width: double.infinity)
                : Padding(
                    padding: const EdgeInsets.fromLTRB(10, 10, 10, 10),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (workout.showNotes) ...[
                          TextField(
                            controller: workout.notes,
                            minLines: 1,
                            maxLines: 4,
                            textCapitalization: TextCapitalization.sentences,
                            style: const TextStyle(fontSize: 14),
                            decoration: const InputDecoration(
                              labelText: 'Workout notes',
                              hintText: 'Deload week, keep RPE 7…',
                              isDense: true,
                              prefixIcon: Icon(Icons.sticky_note_2_outlined, size: 18),
                            ),
                            onTap: scheduleRevealFocusedField,
                          ),
                          const SizedBox(height: 10),
                        ],
                        if (workout.exercises.isEmpty)
                          _EmptyWorkout(
                            onAddExercise: onAddExercise,
                            onShuffle: onShuffle,
                          )
                        else
                          ..._blockWidgets(context),
                        const SizedBox(height: 10),
                        Row(
                          children: [
                            Expanded(
                              child: FilledButton.tonalIcon(
                                onPressed: onAddExercise,
                                style: FilledButton.styleFrom(
                                  minimumSize: const Size.fromHeight(44),
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                  ),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                ),
                                icon: const Icon(Icons.add_rounded),
                                label: const Text('Add'),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: OutlinedButton.icon(
                                onPressed: onPaste,
                                style: OutlinedButton.styleFrom(
                                  minimumSize: const Size.fromHeight(44),
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                  ),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                ),
                                icon: const Icon(
                                  Icons.content_paste_rounded,
                                  size: 18,
                                ),
                                label: const Text('Paste'),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: OutlinedButton.icon(
                                onPressed: onShuffle,
                                style: OutlinedButton.styleFrom(
                                  minimumSize: const Size.fromHeight(44),
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                  ),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                ),
                                icon: const Icon(Icons.shuffle, size: 18),
                                label: const Text('Shuffle'),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
          ),
        ],
      ),
    );
  }

  List<Widget> _blockWidgets(BuildContext context) {
    final exercises = workout.exercises;
    final widgets = <Widget>[];
    final blocks = _blocksFor(exercises);
    for (var b = 0; b < blocks.length; b++) {
      final block = blocks[b];
      final tiles = <Widget>[];
      for (var offset = 0; offset < block.length; offset++) {
        final i = block.start + offset;
        final exercise = exercises[i];
        final inBlockEnd = offset == block.length - 1;
        tiles.add(
          _ExerciseTile(
            key: exercise.key,
            number: i + 1,
            exercise: exercise,
            libraryLift: libraryMatch(exercise),
            isFirst: i == 0,
            isLast: i == exercises.length - 1,
            linkedWithPrevious: i > 0 &&
                exercise.supersetGroupId != null &&
                exercise.supersetGroupId == exercises[i - 1].supersetGroupId,
            linkedWithNext: i < exercises.length - 1 &&
                exercise.supersetGroupId != null &&
                exercise.supersetGroupId == exercises[i + 1].supersetGroupId,
            onAction: (action) => onAction(i, action),
            onInfo: (lift) => onInfo(exercise, lift),
            onChanged: onChanged,
          ),
        );
        if (!inBlockEnd) {
          tiles.add(
            exercise.targetRestSeconds != null
                ? _RestChip(
                    seconds: exercise.targetRestSeconds!,
                    onTap: () => onAction(i, _LiftAction.rest),
                    compact: true,
                  )
                : _GroupConnector(kind: block.kind),
          );
        }
      }
      if (block.kind == _BlockKind.single) {
        widgets.addAll(tiles);
      } else {
        final first = exercises[block.start];
        widgets.add(
          _GroupFrame(
            kind: block.kind,
            label: first.supersetLabel,
            count: block.length,
            children: tiles,
          ),
        );
      }
      final lastExercise = exercises[block.start + block.length - 1];
      if (lastExercise.targetRestSeconds != null) {
        widgets.add(
          _RestChip(
            seconds: lastExercise.targetRestSeconds!,
            afterGroup: block.kind != _BlockKind.single,
            onTap: () => onAction(block.start + block.length - 1, _LiftAction.rest),
          ),
        );
      } else if (b < blocks.length - 1) {
        widgets.add(const SizedBox(height: 10));
      }
    }
    return widgets;
  }
}

class _EmptyWorkout extends StatelessWidget {
  const _EmptyWorkout({
    required this.onAddExercise,
    required this.onShuffle,
  });

  final VoidCallback onAddExercise;
  final VoidCallback onShuffle;

  @override
  Widget build(BuildContext context) {
    final colors = context.liftBig;
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 18, horizontal: 12),
      decoration: BoxDecoration(
        color: colors.cardInner.withValues(alpha: 0.5),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: colors.border),
      ),
      child: Column(
        children: [
          Icon(Icons.fitness_center_rounded, color: colors.muted),
          const SizedBox(height: 6),
          Text(
            'No exercises yet',
            style: TextStyle(
              color: colors.foreground,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            'Add from the library, paste a list, or shuffle a day.',
            textAlign: TextAlign.center,
            style: TextStyle(color: colors.muted, fontSize: 12),
          ),
          const SizedBox(height: 10),
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              TextButton(
                onPressed: onAddExercise,
                child: const Text('Add exercise'),
              ),
              TextButton(
                onPressed: onShuffle,
                child: const Text('Shuffle'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _GroupFrame extends StatelessWidget {
  const _GroupFrame({
    required this.kind,
    required this.label,
    required this.count,
    required this.children,
  });

  final _BlockKind kind;
  final String? label;
  final int count;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final colors = context.liftBig;
    final accent = kind == _BlockKind.circuit ? colors.blue : colors.primary;
    final String title;
    final IconData icon;
    if (kind == _BlockKind.circuit) {
      title = 'Circuit · $count stations';
      icon = Icons.loop_rounded;
    } else if (count >= 3) {
      title = 'Giant set ${label ?? ''} · $count lifts back to back';
      icon = Icons.layers_rounded;
    } else {
      title = 'Superset ${label ?? ''} · $count lifts back to back';
      icon = Icons.link_rounded;
    }
    return Container(
      decoration: BoxDecoration(
        color: accent.withValues(alpha: 0.07),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: accent.withValues(alpha: 0.4)),
      ),
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              width: 4,
              margin: const EdgeInsets.symmetric(vertical: 10),
              decoration: BoxDecoration(
                color: accent,
                borderRadius: const BorderRadius.horizontal(right: Radius.circular(4)),
              ),
            ),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(8, 8, 8, 8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Padding(
                      padding: const EdgeInsets.only(left: 2, bottom: 6),
                      child: Row(
                        children: [
                          Icon(icon, size: 15, color: accent),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              title.replaceAll('  ', ' '),
                              style: TextStyle(
                                color: accent,
                                fontSize: 12,
                                fontWeight: FontWeight.w800,
                                letterSpacing: 0.3,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    ...children,
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _GroupConnector extends StatelessWidget {
  const _GroupConnector({required this.kind});

  final _BlockKind kind;

  @override
  Widget build(BuildContext context) {
    final colors = context.liftBig;
    final accent = kind == _BlockKind.circuit ? colors.blue : colors.primary;
    return SizedBox(
      height: 18,
      child: Center(
        child: Icon(
          kind == _BlockKind.circuit ? Icons.arrow_downward_rounded : Icons.add_rounded,
          size: 14,
          color: accent.withValues(alpha: 0.8),
        ),
      ),
    );
  }
}

class _RestChip extends StatelessWidget {
  const _RestChip({
    required this.seconds,
    required this.onTap,
    this.afterGroup = false,
    this.compact = false,
  });

  final int seconds;
  final VoidCallback onTap;
  final bool afterGroup;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final colors = context.liftBig;
    final label = seconds >= 60 && seconds % 60 == 0
        ? '${seconds ~/ 60} min'
        : seconds > 60
        ? '${seconds ~/ 60}:${(seconds % 60).toString().padLeft(2, '0')}'
        : '${seconds}s';
    return Padding(
      padding: EdgeInsets.symmetric(vertical: compact ? 4 : 8),
      child: Row(
        children: [
          Expanded(child: Divider(color: colors.border, height: 1)),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: Material(
              color: colors.cardInner,
              shape: StadiumBorder(side: BorderSide(color: colors.border)),
              child: InkWell(
                onTap: onTap,
                customBorder: const StadiumBorder(),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.timer_outlined, size: 13, color: colors.muted),
                      const SizedBox(width: 4),
                      Text(
                        afterGroup ? 'Rest $label after the group' : 'Rest $label',
                        style: TextStyle(
                          color: colors.muted,
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          Expanded(child: Divider(color: colors.border, height: 1)),
        ],
      ),
    );
  }
}

class _ExerciseTile extends StatelessWidget {
  const _ExerciseTile({
    super.key,
    required this.number,
    required this.exercise,
    required this.libraryLift,
    required this.isFirst,
    required this.isLast,
    required this.linkedWithPrevious,
    required this.linkedWithNext,
    required this.onAction,
    required this.onInfo,
    required this.onChanged,
  });

  final int number;
  final _DraftExercise exercise;
  final LibraryLift? libraryLift;
  final bool isFirst;
  final bool isLast;
  final bool linkedWithPrevious;
  final bool linkedWithNext;
  final ValueChanged<_LiftAction> onAction;
  final ValueChanged<LibraryLift> onInfo;
  final VoidCallback onChanged;

  @override
  Widget build(BuildContext context) {
    final colors = context.liftBig;
    final prescribed = exercise.prescribedSets;
    final drops = prescribed?.where((set) => set.isDrop).length ?? 0;
    final varied = prescribed != null &&
        prescribed.where((set) => !set.isDrop).map((set) => '${set.reps}@${set.weight}').toSet().length >
            1;
    final tags = <Widget>[
      if (exercise.holdSeconds != null)
        _Tag(icon: Icons.av_timer_rounded, text: '${exercise.holdSeconds}s hold'),
      if (varied)
        _Tag(
          icon: Icons.signal_cellular_alt_rounded,
          text: 'Pyramid ${prescribed.where((set) => !set.isDrop).map((set) => set.reps).join('·')}',
        ),
      if (drops > 0)
        _Tag(
          icon: Icons.south_rounded,
          text: drops == 1
              ? 'Drop set to ${prescribed!.lastWhere((set) => set.isDrop).weight.isEmpty ? 'lighter' : prescribed.lastWhere((set) => set.isDrop).weight}'
              : '$drops drop sets',
        ),
      if (exercise.lift == null && libraryLift == null)
        const _Tag(icon: Icons.edit_note_rounded, text: 'Custom lift'),
    ];
    return Container(
      decoration: BoxDecoration(
        color: colors.cardInner,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: colors.border.withValues(alpha: 0.7)),
      ),
      padding: const EdgeInsets.fromLTRB(10, 6, 2, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Text(
                '$number',
                style: TextStyle(
                  color: colors.muted,
                  fontWeight: FontWeight.w800,
                  fontSize: 13,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  exercise.label,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15),
                ),
              ),
              if (libraryLift != null)
                IconButton(
                  tooltip: 'Exercise info',
                  visualDensity: VisualDensity.compact,
                  onPressed: () => onInfo(libraryLift!),
                  icon: Icon(Icons.info_outline_rounded, size: 20, color: colors.primary),
                ),
              _LiftMenu(
                exercise: exercise,
                isFirst: isFirst,
                isLast: isLast,
                linkedWithPrevious: linkedWithPrevious,
                linkedWithNext: linkedWithNext,
                onAction: onAction,
              ),
            ],
          ),
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: Row(
              children: [
                SizedBox(
                  width: 70,
                  child: _PillField(
                    label: 'Sets',
                    controller: exercise.sets,
                    keyboardType: TextInputType.number,
                    formatters: [FilteringTextInputFormatter.digitsOnly],
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: exercise.holdSeconds == null
                      ? _PillField(
                          label: 'Reps',
                          controller: exercise.reps,
                          keyboardType: TextInputType.text,
                        )
                      : _PillValue(
                          label: 'Seconds',
                          value: '${exercise.holdSeconds}',
                          onTap: () => onAction(_LiftAction.duration),
                        ),
                ),
                const SizedBox(width: 8),
                SizedBox(
                  width: 86,
                  child: _PillField(
                    label: 'Weight',
                    controller: exercise.weight,
                    keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  ),
                ),
              ],
            ),
          ),
          if (tags.isNotEmpty) ...[
            const SizedBox(height: 8),
            Wrap(spacing: 6, runSpacing: 6, children: tags),
          ],
          if (exercise.notes.trim().isNotEmpty) ...[
            const SizedBox(height: 8),
            InkWell(
              onTap: () => onAction(_LiftAction.note),
              borderRadius: BorderRadius.circular(8),
              child: Padding(
                padding: const EdgeInsets.only(right: 8),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(Icons.sticky_note_2_outlined, size: 14, color: colors.muted),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        exercise.notes.trim(),
                        style: TextStyle(
                          color: colors.muted,
                          fontSize: 12.5,
                          fontStyle: FontStyle.italic,
                          height: 1.3,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _LiftMenu extends StatelessWidget {
  const _LiftMenu({
    required this.exercise,
    required this.isFirst,
    required this.isLast,
    required this.linkedWithPrevious,
    required this.linkedWithNext,
    required this.onAction,
  });

  final _DraftExercise exercise;
  final bool isFirst;
  final bool isLast;
  final bool linkedWithPrevious;
  final bool linkedWithNext;
  final ValueChanged<_LiftAction> onAction;

  PopupMenuItem<_LiftAction> _item(_LiftAction value, IconData icon, String text) {
    return PopupMenuItem(
      value: value,
      child: Row(
        children: [
          Icon(icon, size: 18),
          const SizedBox(width: 12),
          Expanded(child: Text(text)),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final inGroup = exercise.supersetGroupId != null;
    return PopupMenuButton<_LiftAction>(
      tooltip: 'Edit lift',
      icon: const Icon(Icons.edit_outlined, size: 20),
      onSelected: onAction,
      itemBuilder: (context) => [
        _item(
          _LiftAction.change,
          Icons.swap_horiz_rounded,
          exercise.lift == null && exercise.customName.trim().isEmpty
              ? 'Choose lift'
              : 'Change lift',
        ),
        _item(
          _LiftAction.rest,
          Icons.timer_outlined,
          exercise.targetRestSeconds == null
              ? 'Set rest'
              : 'Rest ${exercise.targetRestSeconds}s',
        ),
        if (exercise.targetRestSeconds != null)
          _item(_LiftAction.clearRest, Icons.timer_off_outlined, 'Clear rest'),
        _item(
          _LiftAction.duration,
          Icons.av_timer_rounded,
          exercise.holdSeconds == null
              ? 'Set duration'
              : 'Duration ${exercise.holdSeconds}s',
        ),
        if (exercise.holdSeconds != null)
          _item(_LiftAction.clearDuration, Icons.close_rounded, 'Clear duration'),
        _item(
          _LiftAction.note,
          Icons.sticky_note_2_outlined,
          exercise.notes.trim().isEmpty ? 'Add note (RPE, tempo…)' : 'Edit note',
        ),
        const PopupMenuDivider(),
        if (!isFirst && !linkedWithPrevious)
          _item(_LiftAction.supersetPrevious, Icons.north_rounded, 'Superset with previous'),
        if (!isLast && !linkedWithNext)
          _item(_LiftAction.supersetNext, Icons.south_rounded, 'Superset with next'),
        if (inGroup)
          _item(_LiftAction.leaveSuperset, Icons.link_off_rounded, 'Remove from superset'),
        if (exercise.isCircuit)
          _item(_LiftAction.leaveCircuit, Icons.close_rounded, 'Remove from circuit')
        else ...[
          if (!isFirst)
            _item(_LiftAction.circuitPrevious, Icons.loop_rounded, 'Circuit with previous'),
          if (!isLast)
            _item(_LiftAction.circuitNext, Icons.loop_rounded, 'Circuit with next'),
        ],
        _item(_LiftAction.drop, Icons.south_rounded, 'Add drop set'),
        _item(_LiftAction.pyramid, Icons.signal_cellular_alt_rounded, 'Pyramid'),
        if (exercise.prescribedSets != null)
          _item(_LiftAction.clearPrescription, Icons.restart_alt_rounded, 'Back to straight sets'),
        const PopupMenuDivider(),
        if (!isFirst) _item(_LiftAction.moveUp, Icons.arrow_upward_rounded, 'Move up'),
        if (!isLast) _item(_LiftAction.moveDown, Icons.arrow_downward_rounded, 'Move down'),
        _item(_LiftAction.remove, Icons.delete_outline_rounded, 'Remove exercise'),
      ],
    );
  }
}

class _Tag extends StatelessWidget {
  const _Tag({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    final colors = context.liftBig;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: colors.card,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: colors.border),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 12, color: colors.muted),
            const SizedBox(width: 4),
            Text(
              text,
              style: TextStyle(
                color: colors.muted,
                fontSize: 11.5,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

InputDecoration _pillDecoration(BuildContext context, String label) {
  final colors = context.liftBig;
  final border = OutlineInputBorder(
    borderRadius: BorderRadius.circular(10),
    borderSide: BorderSide(color: colors.border),
  );
  return InputDecoration(
    labelText: label,
    isDense: true,
    filled: true,
    fillColor: colors.card,
    floatingLabelBehavior: FloatingLabelBehavior.always,
    contentPadding: const EdgeInsets.fromLTRB(10, 12, 8, 8),
    labelStyle: TextStyle(color: colors.muted, fontSize: 12),
    border: border,
    enabledBorder: border,
    focusedBorder: border.copyWith(
      borderSide: BorderSide(color: colors.primary, width: 1.5),
    ),
  );
}

class _PillField extends StatelessWidget {
  const _PillField({
    required this.label,
    required this.controller,
    required this.keyboardType,
    this.formatters,
  });

  final String label;
  final TextEditingController controller;
  final TextInputType keyboardType;
  final List<TextInputFormatter>? formatters;

  @override
  Widget build(BuildContext context) {
    return TextField(
      controller: controller,
      keyboardType: keyboardType,
      textInputAction: TextInputAction.done,
      inputFormatters: formatters,
      style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
      decoration: _pillDecoration(context, label),
      onTap: scheduleRevealFocusedField,
      onSubmitted: (_) => FocusManager.instance.primaryFocus?.unfocus(),
    );
  }
}

class _PillValue extends StatelessWidget {
  const _PillValue({required this.label, required this.value, required this.onTap});

  final String label;
  final String value;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: InputDecorator(
        decoration: _pillDecoration(context, label),
        child: Text(
          value,
          style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
        ),
      ),
    );
  }
}

class _PasteResult {
  const _PasteResult(this.text, this.mode);
  final String text;
  final PasteMode mode;
}

Future<PromptOptions> _loadPromptOptions(JournalRepository journal) async {
  final raw = await journal.pastePromptOptionsJson();
  if (raw == null || raw.trim().isEmpty) return const PromptOptions();
  try {
    return PromptOptions.fromJson(jsonDecode(raw));
  } catch (_) {
    return const PromptOptions();
  }
}

class _PastePlanSheet extends StatefulWidget {
  const _PastePlanSheet({
    required this.journal,
    required this.draftKey,
    this.title = 'Paste a plan',
    this.detail =
        'Paste your plan here. A day name, then one lift on each line, is plenty. If what you have is messy, tap the "i" on the top right of this page, copy the prompt, and let any AI tidy it before you paste it in.',
    this.hintText =
        'Example (replace with yours)\nDay: Push\nBench Press 3x8-12 @ 185\nRest 90s\n\nDay: Pull\nBarbell Row 4x6 @ 135',
    this.boxName = 'Paste a plan',
    this.singleWorkout = false,
    this.initialText,
    this.initialMode,
  });

  final JournalRepository journal;
  final String draftKey;
  final String title;
  final String detail;
  final String hintText;
  final String boxName;
  final bool singleWorkout;
  final String? initialText;
  final PasteMode? initialMode;

  @override
  State<_PastePlanSheet> createState() => _PastePlanSheetState();
}

class _PastePlanSheetState extends State<_PastePlanSheet> {
  final _text = TextEditingController();
  var _mode = PasteMode.auto;
  var _discarded = false;
  var _allowPop = false;
  var _reading = false;
  var _draftReady = false;
  final _headerKey = GlobalKey();
  var _headerHeight = 0.0;

  @override
  void initState() {
    super.initState();
    _text.addListener(_onText);
    if (widget.singleWorkout) {
      _mode = PasteMode.singleWorkout;
    }
    if (widget.initialText != null) {
      _text.text = widget.initialText!;
      if (!widget.singleWorkout && widget.initialMode != null) {
        _mode = widget.initialMode!;
      }
      _draftReady = true;
      _persistDraft();
    } else {
      _restoreDraft();
    }
    if (!widget.singleWorkout && widget.initialMode == null) {
      widget.journal.pastePromptOptionsJson().then((raw) async {
        if (raw == null || !mounted || _text.text.trim().isNotEmpty) return;
        final options = await _loadPromptOptions(widget.journal);
        if (!mounted || _text.text.trim().isNotEmpty) return;
        setState(() => _mode = options.pasteMode);
      });
    }
  }

  void _onText() {
    _persistDraft();
    setState(() {});
  }

  Future<void> _restoreDraft() async {
    try {
      final draft = PasteDraft.decode(
        await widget.journal.localDraftJson(widget.draftKey),
      );
      if (!mounted || draft == null || _text.text.trim().isNotEmpty) return;
      _text.text = draft.text;
      if (!widget.singleWorkout) _mode = draft.mode;
      if (mounted) setState(() {});
    } finally {
      _draftReady = true;
      if (mounted) _persistDraft();
    }
  }

  void _persistDraft() {
    if (!_draftReady || _discarded || _reading) return;
    final draft = PasteDraft(text: _text.text, mode: _mode);
    if (draft.isEmpty) {
      widget.journal.clearLocalDraft(widget.draftKey);
      return;
    }
    widget.journal.setLocalDraftJson(widget.draftKey, draft.encode());
  }

  bool get _hasUnsavedWork => _text.text.trim().isNotEmpty;

  Future<void> _requestClose() async {
    if (_hasUnsavedWork) {
      final discard = await confirmDiscardPlanWork(
        context,
        title: 'Discard this paste?',
        message: 'The pasted text will be cleared.',
      );
      if (!discard || !mounted) return;
      _discarded = true;
      await widget.journal.clearLocalDraft(widget.draftKey);
    } else {
      _discarded = true;
    }
    if (!mounted) return;
    _allowPop = true;
    Navigator.pop(context);
  }

  Future<void> _read() async {
    _reading = true;
    await widget.journal.setLocalDraftJson(
      widget.draftKey,
      PasteDraft(text: _text.text, mode: _mode).encode(),
    );
    if (!mounted) return;
    _allowPop = true;
    Navigator.pop(context, _PasteResult(_text.text.trim(), _mode));
  }

  @override
  void dispose() {
    if (!_discarded && !_reading) _persistDraft();
    _text.removeListener(_onText);
    _text.dispose();
    super.dispose();
  }

  Future<void> _showFormat(BuildContext context) async {
    final options = await showLiftBigSheet<PromptOptions>(
      context,
      builder: (context) => _PromptBuilderSheet(
        journal: widget.journal,
        boxName: widget.boxName,
        lockSingleWorkout: widget.singleWorkout,
      ),
    );
    if (options == null || !mounted || widget.singleWorkout) return;
    setState(() => _mode = options.pasteMode);
    _persistDraft();
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.liftBig;
    final hasText = _text.text.trim().isNotEmpty;
    final lineCount = _text.text
        .split('\n')
        .where((line) => line.trim().isNotEmpty)
        .length;
    final boxBorder = OutlineInputBorder(
      borderRadius: BorderRadius.circular(14),
      borderSide: BorderSide(
        color: hasText ? colors.primary : colors.border,
        width: hasText ? 1.5 : 1,
      ),
    );
    return PopScope(
      canPop: _allowPop || !_hasUnsavedWork,
      onPopInvokedWithResult: (didPop, result) {
        if (didPop) return;
        _requestClose();
      },
      child: KeyboardDismiss(
      fill: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
        child: LayoutBuilder(
          builder: (context, constraints) {
            const gap = 12.0;
            const lineCountHeight = 36.0;
            final field = TextField(
              key: const ValueKey('paste-field'),
              controller: _text,
              autofocus: true,
              expands: true,
              minLines: null,
              maxLines: null,
              textAlignVertical: TextAlignVertical.top,
              textCapitalization: TextCapitalization.sentences,
              style: TextStyle(
                color: colors.foreground,
                fontWeight: FontWeight.w600,
                height: 1.4,
              ),
              decoration: InputDecoration(
                hintText: widget.hintText,
                hintMaxLines: 6,
                hintStyle: TextStyle(
                  color: colors.muted.withValues(alpha: 0.45),
                  fontStyle: FontStyle.italic,
                  height: 1.4,
                ),
                alignLabelWithHint: true,
                filled: true,
                fillColor: hasText
                    ? colors.cardInner
                    : colors.cardInner.withValues(alpha: 0.5),
                border: boxBorder,
                enabledBorder: boxBorder,
                focusedBorder: boxBorder.copyWith(
                  borderSide: BorderSide(
                    color: colors.primary,
                    width: 2,
                  ),
                ),
              ),
              onTap: scheduleRevealFocusedField,
            );
            final lineCountRow = SizedBox(
              key: const ValueKey('paste-line-count'),
              height: lineCountHeight,
              child: hasText
                  ? Row(
                      children: [
                        Icon(
                          Icons.check_circle_rounded,
                          size: 16,
                          color: colors.primary,
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            lineCount == 1
                                ? '1 line pasted'
                                : '$lineCount lines pasted',
                            style: TextStyle(
                              color: colors.foreground,
                              fontWeight: FontWeight.w700,
                              fontSize: 13,
                            ),
                          ),
                        ),
                        TextButton(
                          onPressed: _text.clear,
                          style: TextButton.styleFrom(
                            visualDensity: VisualDensity.compact,
                          ),
                          child: const Text('Clear'),
                        ),
                      ],
                    )
                  : null,
            );
            final readButton = FilledButton(
              onPressed: hasText ? _read : null,
              style: FilledButton.styleFrom(
                minimumSize: const Size.fromHeight(48),
              ),
              child: Text(
                widget.singleWorkout ? 'Read exercises' : 'Read plan',
              ),
            );
            final header = Column(
              key: _headerKey,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  key: const ValueKey('paste-title-row'),
                  children: [
                    Expanded(
                      child: Text(
                        widget.title,
                        style: const TextStyle(
                          fontSize: 22,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                    IconButton(
                      tooltip: 'AI prompt and format',
                      onPressed: () => _showFormat(context),
                      icon: const Icon(Icons.info_outline),
                    ),
                    IconButton(
                      tooltip: 'Close',
                      onPressed: _requestClose,
                      icon: const Icon(Icons.close),
                    ),
                  ],
                ),
                const SizedBox(height: gap),
                Text(
                  widget.detail,
                  key: const ValueKey('paste-helper'),
                  style: TextStyle(color: colors.muted, height: 1.35),
                ),
                if (!widget.singleWorkout) ...[
                  const SizedBox(height: gap),
                  SegmentedButton<PasteMode>(
                    key: const ValueKey('paste-mode'),
                    showSelectedIcon: false,
                    style: SegmentedButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                      textStyle: const TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    segments: const [
                      ButtonSegment(
                        value: PasteMode.auto,
                        label: Text('Auto-detect'),
                      ),
                      ButtonSegment(
                        value: PasteMode.singleWorkout,
                        label: Text('One workout'),
                      ),
                      ButtonSegment(
                        value: PasteMode.multipleWorkouts,
                        label: Text('Several'),
                      ),
                    ],
                    selected: {_mode},
                    onSelectionChanged: (value) {
                      setState(() => _mode = value.first);
                      _persistDraft();
                    },
                  ),
                ],
              ],
            );
            final bounded = constraints.hasBoundedHeight &&
                constraints.maxHeight.isFinite;
            // Keep title, helper, mode, field, line count, and Read on one
            // even 12px rhythm. The field takes leftover height so the
            // keyboard can shrink the sheet without changing those gaps.
            if (!bounded) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                mainAxisSize: MainAxisSize.min,
                children: [
                  header,
                  const SizedBox(height: gap),
                  SizedBox(height: 180, child: field),
                  const SizedBox(height: gap),
                  lineCountRow,
                  const SizedBox(height: gap),
                  readButton,
                ],
              );
            }

            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (!mounted) return;
              final box =
                  _headerKey.currentContext?.findRenderObject() as RenderBox?;
              if (box == null || !box.hasSize) return;
              if ((box.size.height - _headerHeight).abs() < 0.5) return;
              setState(() => _headerHeight = box.size.height);
            });

            const minField = 72.0;
            final footer = gap + lineCountHeight + gap + 48;
            final leftover = _headerHeight <= 0
                ? 0.0
                : constraints.maxHeight - _headerHeight - gap - footer;
            // A short keyboard-open sheet cannot fit the header and a usable
            // field. Keep the same gaps and scroll instead of overflowing.
            if (_headerHeight <= 0 || leftover < minField) {
              return SingleChildScrollView(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    header,
                    const SizedBox(height: gap),
                    SizedBox(height: 96, child: field),
                    const SizedBox(height: gap),
                    lineCountRow,
                    const SizedBox(height: gap),
                    readButton,
                  ],
                ),
              );
            }
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                header,
                const SizedBox(height: gap),
                Expanded(child: field),
                const SizedBox(height: gap),
                lineCountRow,
                const SizedBox(height: gap),
                readButton,
              ],
            );
          },
        ),
      ),
    ),
    );
  }
}

/// Questions that tailor the AI prompt to the plan being imported.
class _PromptBuilderSheet extends StatefulWidget {
  const _PromptBuilderSheet({
    required this.journal,
    required this.boxName,
    required this.lockSingleWorkout,
  });

  final JournalRepository journal;
  final String boxName;
  final bool lockSingleWorkout;

  @override
  State<_PromptBuilderSheet> createState() => _PromptBuilderSheetState();
}

class _PromptBuilderSheetState extends State<_PromptBuilderSheet> {
  var _options = const PromptOptions();

  @override
  void initState() {
    super.initState();
    if (widget.lockSingleWorkout) {
      _options = _options.copyWith(multipleWorkouts: false);
    }
    _loadPromptOptions(widget.journal).then((options) {
      if (!mounted) return;
      setState(() {
        _options = widget.lockSingleWorkout
            ? options.copyWith(multipleWorkouts: false)
            : options;
      });
    });
  }

  void _update(PromptOptions next) {
    setState(() => _options = next);
    final stored = widget.lockSingleWorkout
        ? next.copyWith(multipleWorkouts: true)
        : next;
    widget.journal.setPastePromptOptionsJson(jsonEncode(stored.toJson()));
  }

  Widget _heading(BuildContext context, String text) {
    return Padding(
      padding: const EdgeInsets.only(top: 14, bottom: 6),
      child: Text(
        text,
        style: TextStyle(
          color: context.liftBig.primary,
          fontWeight: FontWeight.w800,
          fontSize: 13,
          letterSpacing: 0.4,
        ),
      ),
    );
  }

  Widget _choices<T>(List<(T, String)> items, T selected, ValueChanged<T> onPick) {
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (final (value, label) in items)
          ChoiceChip(
            label: Text(label),
            selected: value == selected,
            showCheckmark: false,
            onSelected: (_) => onPick(value),
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.liftBig;
    final bottom = MediaQuery.paddingOf(context).bottom;
    final maxHeight = MediaQuery.sizeOf(context).height * 0.78;
    final weightChoice = _options.keepWeights ? _options.units.name : 'blank';
    final prompt = buildLiftBigPrompt(_options);
    return Padding(
      padding: EdgeInsets.fromLTRB(20, 8, 20, 16 + bottom),
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: maxHeight),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              'AI prompt builder',
              style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 6),
            Text(
              'Have a plan in a screenshot, PDF, coach’s text, or another app? Answer these, copy the prompt, and paste it into any AI (ChatGPT, Gemini, Claude) with your plan. Then paste the answer into ${widget.boxName}.',
              style: TextStyle(color: colors.muted, height: 1.35),
            ),
            Flexible(
              child: SingleChildScrollView(
                key: const ValueKey('paste-prompt-scroll'),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (!widget.lockSingleWorkout) ...[
                      _heading(context, 'WHAT ARE YOU IMPORTING?'),
                      SegmentedButton<bool>(
                        showSelectedIcon: false,
                        segments: const [
                          ButtonSegment(
                            value: false,
                            icon: Icon(Icons.fitness_center_rounded, size: 18),
                            label: Text('One workout'),
                          ),
                          ButtonSegment(
                            value: true,
                            icon: Icon(Icons.calendar_view_week_rounded, size: 18),
                            label: Text('Several workouts'),
                          ),
                        ],
                        selected: {_options.multipleWorkouts},
                        onSelectionChanged: (value) =>
                            _update(_options.copyWith(multipleWorkouts: value.first)),
                      ),
                    ],
                    _heading(context, 'WHERE IS THE PLAN?'),
                    _choices<PromptSource>(
                      const [
                        (PromptSource.text, 'Text I’ll paste'),
                        (PromptSource.image, 'Photo or screenshot'),
                        (PromptSource.document, 'PDF or spreadsheet'),
                      ],
                      _options.source,
                      (value) => _update(_options.copyWith(source: value)),
                    ),
                    _heading(context, 'WEIGHTS'),
                    _choices<String>(
                      const [
                        ('lb', 'Pounds'),
                        ('kg', 'Kilograms'),
                        ('asWritten', 'As written'),
                        ('blank', 'Leave blank'),
                      ],
                      weightChoice,
                      (value) {
                        if (value == 'blank') {
                          _update(_options.copyWith(keepWeights: false));
                          return;
                        }
                        _update(
                          _options.copyWith(
                            keepWeights: true,
                            units: PromptUnits.values.byName(value),
                          ),
                        );
                      },
                    ),
                    _heading(context, 'DETAILS'),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      dense: true,
                      activeThumbColor: colors.primary,
                      title: const Text('Keep notes'),
                      subtitle: Text(
                        'RPE, RIR, tempo, % of max, and cues go into each lift’s notes.',
                        style: TextStyle(color: colors.muted),
                      ),
                      value: _options.keepNotes,
                      onChanged: (value) => _update(_options.copyWith(keepNotes: value)),
                    ),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      dense: true,
                      activeThumbColor: colors.primary,
                      title: const Text('Include warm-up sets'),
                      subtitle: Text(
                        'Off leaves warm-ups out. LiftBig can add its own.',
                        style: TextStyle(color: colors.muted),
                      ),
                      value: _options.includeWarmups,
                      onChanged: (value) =>
                          _update(_options.copyWith(includeWarmups: value)),
                    ),
                    if (_options.multipleWorkouts)
                      SwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        dense: true,
                        activeThumbColor: colors.primary,
                        title: const Text('Every week of a multi-week program'),
                        subtitle: Text(
                          'Off imports Week 1 only and notes how it progresses.',
                          style: TextStyle(color: colors.muted),
                        ),
                        value: _options.allWeeks,
                        onChanged: (value) => _update(_options.copyWith(allWeeks: value)),
                      ),
                    Theme(
                      data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
                      child: ExpansionTile(
                        tilePadding: EdgeInsets.zero,
                        childrenPadding: EdgeInsets.zero,
                        expandedAlignment: Alignment.centerLeft,
                        expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
                        title: const Text(
                          'Preview prompt',
                          style: TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
                        ),
                        children: [
                          Container(
                            key: const ValueKey('paste-prompt-preview'),
                            width: double.infinity,
                            padding: const EdgeInsets.all(10),
                            decoration: BoxDecoration(
                              color: colors.cardInner,
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: SelectableText(
                              prompt,
                              style: TextStyle(
                                color: colors.muted,
                                fontSize: 11.5,
                                height: 1.35,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 12),
            FilledButton.icon(
              onPressed: () async {
                await Clipboard.setData(ClipboardData(text: prompt));
                if (!context.mounted) return;
                liftBigConfirmHaptic();
                Navigator.pop(context, _options);
                showLiftBigNotice(
                  context,
                  _options.source == PromptSource.text
                      ? 'Prompt copied. Paste it into any AI, add your plan after it, then paste the answer here.'
                      : 'Prompt copied. Paste it into any AI with your file attached, then paste the answer here.',
                );
              },
              style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(48)),
              icon: const Icon(Icons.copy_rounded),
              label: const Text('Copy AI prompt'),
            ),
          ],
        ),
      ),
    );
  }
}

class _LiftPicker extends StatefulWidget {
  const _LiftPicker({required this.lifts});

  final List<LibraryLift> lifts;

  @override
  State<_LiftPicker> createState() => _LiftPickerState();
}

class _LiftPickerState extends State<_LiftPicker> {
  final _search = TextEditingController();

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final query = _search.text.trim().toLowerCase();
    final matches = [
      for (final lift in widget.lifts)
        if (query.isEmpty || libraryLiftMatchesQuery(lift, query)) lift,
    ];
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
          child: TextField(
            controller: _search,
            autofocus: true,
            decoration: const InputDecoration(
              hintText: 'Search exercises',
              prefixIcon: Icon(Icons.search),
            ),
            onTap: scheduleRevealFocusedField,
            onChanged: (_) => setState(() {}),
          ),
        ),
        Expanded(
          child: ListView(
            children: [
              if (query.isNotEmpty &&
                  !widget.lifts.any(
                    (lift) => lift.name.toLowerCase() == query,
                  ))
                ListTile(
                  title: Text('Use "${_search.text.trim()}"'),
                  subtitle: Text(
                    'Not in the library',
                    style: TextStyle(color: context.liftBig.muted),
                  ),
                  onTap: () => Navigator.pop(
                    context,
                    LiftChoice.custom(_search.text.trim()),
                  ),
                ),
              for (final lift in matches)
                ListTile(
                  title: Text(lift.name),
                  subtitle: Text(
                    lift.equipment,
                    style: TextStyle(color: context.liftBig.muted),
                  ),
                  onTap: () => Navigator.pop(context, LiftChoice.library(lift)),
                ),
            ],
          ),
        ),
      ],
    );
  }
}
