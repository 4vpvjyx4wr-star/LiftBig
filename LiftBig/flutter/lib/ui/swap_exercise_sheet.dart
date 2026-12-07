import 'package:flutter/material.dart';

import '../catalog/comparable_lifts.dart';
import '../catalog/lift_search.dart';
import '../catalog/liftbig_catalog.dart';
import '../journal/journal_repository.dart';
import '../model/journal_day.dart';
import '../theme.dart';
import 'keyboard_dismiss.dart';
import 'liftbig_sheet.dart';

/// Lists similar lifts first, then the rest of the library. Returns true when swapped.
Future<bool> showSwapExerciseSheet(
  BuildContext context, {
  required JournalRepository journal,
  required JournalExercise exercise,
}) async {
  LiftBigCatalog catalog;
  try {
    catalog = await LiftBigCatalog.load();
  } catch (_) {
    return false;
  }
  if (!context.mounted) return false;
  final picked = await showLiftBigSheet<_SwapPick>(
    context,
    backgroundColor: context.liftBig.background,
    builder: (context) => _SwapExerciseSheet(
      exercise: exercise,
      catalog: catalog,
    ),
  );
  if (picked == null) return false;
  final lift = picked.lift;
  await journal.replaceExercise(
    exerciseId: exercise.id,
    name: lift?.name ?? picked.customName ?? exercise.name,
    libraryId: lift?.id,
    isCardio: lift?.isCardio ?? false,
    isCore: lift?.isCore ?? false,
  );
  return true;
}

class _SwapPick {
  const _SwapPick.library(this.lift) : customName = null;
  const _SwapPick.custom(this.customName) : lift = null;

  final LibraryLift? lift;
  final String? customName;
}

class _SwapExerciseSheet extends StatefulWidget {
  const _SwapExerciseSheet({required this.exercise, required this.catalog});

  final JournalExercise exercise;
  final LiftBigCatalog catalog;

  @override
  State<_SwapExerciseSheet> createState() => _SwapExerciseSheetState();
}

class _SwapExerciseSheetState extends State<_SwapExerciseSheet> {
  final _search = TextEditingController();
  late final List<LibraryLift> _ranked;

  @override
  void initState() {
    super.initState();
    _ranked = comparableLibraryLifts(
      library: widget.catalog.lifts,
      libraryId: widget.exercise.libraryId,
      name: widget.exercise.name,
      isCardio: widget.exercise.isCardio,
      preferredSwapLibraryIds: widget.exercise.preferredSwapLibraryIds,
    );
    _search.addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  List<LibraryLift> get _visible {
    final query = _search.text.trim().toLowerCase();
    if (query.isEmpty) return _ranked;
    return [
      for (final lift in _ranked)
        if (libraryLiftMatchesQuery(lift, query)) lift,
    ];
  }

  String? get _customName {
    final written = _search.text.trim();
    if (written.length < 2) return null;
    final lower = written.toLowerCase();
    for (final lift in _ranked) {
      if (lift.name.toLowerCase() == lower) return null;
    }
    return written;
  }

  @override
  Widget build(BuildContext context) {
    final lifts = _visible;
    return KeyboardDismiss(
      fill: false,
      child: SizedBox(
        height: liftBigPreferredHeight(context, 0.72),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
              child: Text(
                'Swap ${widget.exercise.name}',
                style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: TextField(
                controller: _search,
                decoration: const InputDecoration(
                  hintText: 'Search lifts.',
                ),
                onTap: scheduleRevealFocusedField,
              ),
            ),
            Expanded(
              child: ListView.builder(
                itemCount: lifts.length + (_customName == null ? 0 : 1),
                itemBuilder: (context, index) {
                  if (_customName != null && index == 0) {
                    return ListTile(
                      title: Text('Use "$_customName"'),
                      subtitle: const Text('Not in the library'),
                      onTap: () {
                        liftBigSelectionHaptic();
                        Navigator.of(context).pop(_SwapPick.custom(_customName!));
                      },
                    );
                  }
                  final lift = lifts[_customName == null ? index : index - 1];
                  final groups = [
                    for (final group in lift.muscleGroups)
                      muscleGroupLabels[group] ?? group,
                  ];
                  return ListTile(
                    title: Text(lift.name),
                    subtitle: groups.isEmpty ? null : Text(groups.join(', ')),
                    onTap: () {
                      liftBigSelectionHaptic();
                      Navigator.of(context).pop(_SwapPick.library(lift));
                    },
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}
