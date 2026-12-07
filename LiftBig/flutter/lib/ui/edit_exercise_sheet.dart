import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../catalog/lift_search.dart';
import '../catalog/liftbig_catalog.dart';
import '../journal/journal_repository.dart';
import '../model/journal_day.dart';
import '../theme.dart';
import 'keyboard_dismiss.dart';
import 'liftbig_sheet.dart';

/// Edits one logged lift: swap it from the library, and change goal reps and sets.
/// Returns true when the journal was updated.
Future<bool> showEditExerciseSheet(
  BuildContext context, {
  required JournalRepository journal,
  required JournalExercise exercise,
}) async {
  final saved = await showLiftBigSheet<bool>(
    context,
    backgroundColor: context.liftBig.background,
    builder: (context) => EditExerciseSheet(
      journal: journal,
      exercise: exercise,
    ),
  );
  return saved == true;
}

class EditExerciseSheet extends StatefulWidget {
  const EditExerciseSheet({
    super.key,
    required this.journal,
    required this.exercise,
  });

  final JournalRepository journal;
  final JournalExercise exercise;

  @override
  State<EditExerciseSheet> createState() => _EditExerciseSheetState();
}

class _EditExerciseSheetState extends State<EditExerciseSheet> {
  final _search = TextEditingController();
  final _reps = TextEditingController();
  final _sets = TextEditingController();
  LiftBigCatalog? _catalog;
  LibraryLift? _replacement;
  String? _customName;
  String? _error;
  var _saving = false;

  @override
  void initState() {
    super.initState();
    _reps.text = widget.exercise.targetReps ?? '';
    _sets.text = '${widget.exercise.sets.length}';
    _load();
  }

  @override
  void dispose() {
    _search.dispose();
    _reps.dispose();
    _sets.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final catalog = await LiftBigCatalog.load();
      if (!mounted) return;
      setState(() => _catalog = catalog);
    } catch (error) {
      if (!mounted) return;
      setState(() => _error = 'Could not load the exercise library.');
    }
  }

  bool get _hasExactMatch {
    final query = _search.text.trim().toLowerCase();
    if (query.isEmpty) return false;
    final catalog = _catalog;
    if (catalog == null) return false;
    return catalog.lifts.any((lift) => lift.name.toLowerCase() == query);
  }

  List<LibraryLift> get _matches {
    final catalog = _catalog;
    if (catalog == null) return const [];
    return rankExerciseSuggestions(catalog.lifts, _search.text).take(40).toList();
  }

  Future<void> _save() async {
    if (_saving) return;
    final count = int.tryParse(_sets.text.trim());
    if (count == null || count < 1 || count > 30) {
      setState(() => _error = 'Enter a set count from 1 to 30.');
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final replacement = _replacement;
      final customName = _customName?.trim();
      final exercise = widget.exercise;
      final swapped =
          replacement != null &&
          (replacement.id != exercise.libraryId ||
              replacement.name != exercise.name);
      if (customName != null && customName.isNotEmpty) {
        await widget.journal.replaceExercise(
          exerciseId: exercise.id,
          name: customName,
          isCardio: false,
          isCore: false,
        );
      } else if (replacement != null && swapped) {
        await widget.journal.replaceExercise(
          exerciseId: exercise.id,
          name: replacement.name,
          libraryId: replacement.id,
          isCardio: replacement.isCardio,
          isCore: replacement.isCore,
        );
      }
      await widget.journal.updateExerciseGoal(
        exerciseId: exercise.id,
        targetReps: _reps.text,
        targetWeight: !swapped && replacement?.isCardio == true
            ? null
            : exercise.targetWeight,
        setCount: count,
        writeTargetWeight: !swapped,
      );
      if (!mounted) return;
      Navigator.pop(context, true);
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _saving = false;
        _error = '$error';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final replacement = _replacement;
    final matches = _matches;
    return KeyboardDismiss(
      fill: false,
      child: SizedBox(
        height: liftBigPreferredHeight(context, 0.72),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
              child: Text(
                widget.exercise.name,
                style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
              ),
            ),
             Padding(
              padding: EdgeInsets.fromLTRB(16, 0, 16, 12),
              child: Text(
                'Swap this lift or change its goal. Logged sets stay with it.',
                style: TextStyle(color: context.liftBig.muted, fontSize: 13),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: TextField(
                controller: _search,
                textCapitalization: TextCapitalization.words,
                decoration: const InputDecoration(
                  hintText: 'Search to swap lifts.',
                  isDense: true,
                  prefixIcon: Icon(Icons.search, size: 20),
                ),
                onChanged: (_) => setState(() {
                  _customName = null;
                }),
                onTap: scheduleRevealFocusedField,
              ),
            ),
            if (_customName != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                child: Text(
                  'Swap to $_customName.',
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
              ),
            if (replacement != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                child: Row(
                  children: [
                     Icon(
                      Icons.swap_horiz,
                      size: 18,
                      color: context.liftBig.primary,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Swap to ${replacement.name}.',
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                    ),
                    IconButton(
                      tooltip: 'Keep Current Lift',
                      onPressed: () => setState(() => _replacement = null),
                      icon: const Icon(Icons.close, size: 18),
                    ),
                  ],
                ),
              ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _reps,
                      textInputAction: TextInputAction.done,
                      decoration: const InputDecoration(
                        labelText: 'Goal Reps',
                        isDense: true,
                      ),
                        onSubmitted: (_) =>
                          FocusManager.instance.primaryFocus?.unfocus(),
                        onTap: scheduleRevealFocusedField,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: TextField(
                      controller: _sets,
                      keyboardType: TextInputType.number,
                      textInputAction: TextInputAction.done,
                      inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                      decoration: const InputDecoration(
                        labelText: 'Sets',
                        isDense: true,
                      ),
                      onSubmitted: (_) =>
                          FocusManager.instance.primaryFocus?.unfocus(),
                      onTap: scheduleRevealFocusedField,
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: _catalog == null && _error == null
                  ? const Center(child: CircularProgressIndicator())
                  : ListView(
                      padding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
                      children: [
                        if (_search.text.trim().isEmpty)
                           Padding(
                            padding: EdgeInsets.all(16),
                            child: Text(
                              'Search the library to swap this lift.',
                              style: TextStyle(color: context.liftBig.muted),
                            ),
                          )
                        else ...[
                          if (!_hasExactMatch)
                            ListTile(
                              dense: true,
                              title: Text('Use "${_search.text.trim()}"'),
                              subtitle: Text(
                                'Not in the library',
                                style: TextStyle(color: context.liftBig.muted),
                              ),
                              trailing: _customName == _search.text.trim()
                                  ? Icon(
                                      Icons.check,
                                      color: context.liftBig.primary,
                                    )
                                  : null,
                              onTap: () {
                                liftBigSelectionHaptic();
                                setState(() {
                                  _customName = _search.text.trim();
                                  _replacement = null;
                                });
                              },
                            ),
                          if (matches.isEmpty && _hasExactMatch)
                           Padding(
                            padding: EdgeInsets.all(16),
                            child: Text(
                              'No matching lifts.',
                              style: TextStyle(color: context.liftBig.muted),
                            ),
                          ),
                          for (final lift in matches)
                            ListTile(
                              dense: true,
                              title: Text(lift.name),
                              subtitle: Text(
                                lift.equipment,
                                style:  TextStyle(color: context.liftBig.muted),
                              ),
                              trailing: _replacement?.id == lift.id
                                  ?  Icon(
                                      Icons.check,
                                      color: context.liftBig.primary,
                                    )
                                  : null,
                              onTap: () {
                                liftBigSelectionHaptic();
                                setState(() {
                                  _replacement = lift;
                                  _customName = null;
                                });
                              },
                            ),
                        ],
                      ],
                    ),
            ),
            if (_error != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                child: Text(
                  _error!,
                  style:  TextStyle(color: context.liftBig.primary),
                ),
              ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
              child: Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: _saving
                          ? null
                          : () => Navigator.pop(context, false),
                      child: const Text('Cancel'),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: FilledButton(
                      onPressed: _saving ? null : _save,
                      child: Text(_saving ? 'Saving…' : 'Save'),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
