import 'package:flutter/material.dart';

import '../catalog/lift_search.dart';
import '../catalog/liftbig_catalog.dart';
import '../date_key.dart';
import '../journal/journal_repository.dart';
import '../progress/custom_goals.dart';
import '../progress/lift_progress.dart';
import '../theme.dart';
import '../utils/weight_units.dart';
import 'keyboard_dismiss.dart';
import 'liftbig_sheet.dart';

class CustomGoalDraft {
  const CustomGoalDraft({
    required this.lift,
    required this.targetWeightLbs,
    this.libraryId,
    this.note,
  });

  final String lift;
  final String? libraryId;
  final double targetWeightLbs;
  final String? note;
}

Future<CustomGoalDraft?> showCustomGoalEditorSheet(
  BuildContext context, {
  required JournalRepository journal,
  required List<LiftSeries> series,
  CustomGoal? existing,
}) {
  return showLiftBigSheet<CustomGoalDraft>(
    context,
    builder: (context) => sheetAboveKeyboard(
      context,
      _CustomGoalEditorSheet(
        journal: journal,
        series: series,
        existing: existing,
      ),
    ),
  );
}

Future<void> showCustomGoalProjectionSheet(
  BuildContext context, {
  required CustomGoalProgress progress,
  required CustomGoalProjection projection,
  required WeightUnit unit,
  required VoidCallback onEdit,
  required VoidCallback onDelete,
}) {
  return showLiftBigSheet<void>(
    context,
    builder: (context) => _CustomGoalProjectionSheet(
      progress: progress,
      projection: projection,
      unit: unit,
      onEdit: onEdit,
      onDelete: onDelete,
    ),
  );
}

class _CustomGoalEditorSheet extends StatefulWidget {
  const _CustomGoalEditorSheet({
    required this.journal,
    required this.series,
    this.existing,
  });

  final JournalRepository journal;
  final List<LiftSeries> series;
  final CustomGoal? existing;

  @override
  State<_CustomGoalEditorSheet> createState() => _CustomGoalEditorSheetState();
}

class _CustomGoalEditorSheetState extends State<_CustomGoalEditorSheet> {
  late final TextEditingController _weight;
  late final TextEditingController _note;
  String _lift = '';
  String? _libraryId;
  var _unit = WeightUnit.lb;
  String? _error;
  var _ready = false;

  @override
  void initState() {
    super.initState();
    final existing = widget.existing;
    _lift = existing?.lift ?? '';
    _libraryId = existing?.libraryId;
    _weight = TextEditingController();
    _note = TextEditingController(text: existing?.note ?? '');
    _loadUnit();
  }

  Future<void> _loadUnit() async {
    final unit = await widget.journal.storedWeightUnit();
    if (!mounted) return;
    final existing = widget.existing;
    setState(() {
      _unit = unit;
      if (existing != null && _weight.text.isEmpty) {
        _weight.text = lbsToDisplayWeightString(existing.targetWeightLbs, unit);
      }
      _ready = true;
    });
  }

  @override
  void dispose() {
    _weight.dispose();
    _note.dispose();
    super.dispose();
  }

  Future<void> _pickLift() async {
    liftBigSelectionHaptic();
    final picked = await showLiftBigSheet<_PickedLift>(
      context,
      builder: (context) => sheetAboveKeyboard(
        context,
        _CustomGoalLiftPicker(
          journal: widget.journal,
          series: widget.series,
          selectedName: _lift,
        ),
      ),
    );
    if (picked == null || !mounted) return;
    setState(() {
      _lift = picked.name;
      _libraryId = picked.libraryId;
      _error = null;
    });
  }

  void _save() {
    final lift = _lift.trim();
    if (lift.isEmpty) {
      setState(() => _error = 'Choose a lift.');
      return;
    }
    final lbs = displayWeightToLbs(_weight.text, _unit);
    if (lbs == null || lbs <= 0) {
      setState(() => _error = 'Enter a target weight.');
      return;
    }
    final note = _note.text.trim();
    liftBigConfirmHaptic();
    Navigator.of(context).pop(
      CustomGoalDraft(
        lift: lift,
        libraryId: _libraryId,
        targetWeightLbs: lbs,
        note: note.isEmpty ? null : note,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.liftBig;
    final editing = widget.existing != null;
    final unitLabel = _unit == WeightUnit.kg ? 'kg' : 'lb';
    return KeyboardDismiss(
      fill: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              editing ? 'Edit goal' : 'Add a goal',
              style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 6),
            Text(
              'A lift and the working weight you want to hit.',
              style: TextStyle(color: palette.muted, height: 1.3),
            ),
            const SizedBox(height: 16),
            if (!_ready)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 24),
                child: Center(child: CircularProgressIndicator()),
              )
            else ...[
              Material(
                color: palette.cardInner,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                  side: BorderSide(color: palette.border),
                ),
                child: InkWell(
                  borderRadius: BorderRadius.circular(12),
                  onTap: _pickLift,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(14, 12, 12, 12),
                    child: Row(
                      children: [
                        Icon(Icons.fitness_center, color: palette.muted),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            _lift.isEmpty ? 'Choose a lift' : _lift,
                            style: const TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                        Icon(Icons.expand_more, color: palette.primary),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _weight,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                decoration: InputDecoration(
                  labelText: 'Target weight ($unitLabel)',
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: _note,
                textCapitalization: TextCapitalization.sentences,
                decoration: InputDecoration(
                  labelText: 'Note (optional)',
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
              ),
              if (_error != null) ...[
                const SizedBox(height: 10),
                Text(_error!, style: TextStyle(color: palette.primary)),
              ],
              const SizedBox(height: 16),
              FilledButton(
                onPressed: _save,
                style: FilledButton.styleFrom(
                  minimumSize: const Size.fromHeight(48),
                ),
                child: Text(editing ? 'Save goal' : 'Add goal'),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _PickedLift {
  const _PickedLift({required this.name, this.libraryId});

  final String name;
  final String? libraryId;
}

class _CustomGoalLiftPicker extends StatefulWidget {
  const _CustomGoalLiftPicker({
    required this.journal,
    required this.series,
    required this.selectedName,
  });

  final JournalRepository journal;
  final List<LiftSeries> series;
  final String selectedName;

  @override
  State<_CustomGoalLiftPicker> createState() => _CustomGoalLiftPickerState();
}

class _CustomGoalLiftPickerState extends State<_CustomGoalLiftPicker> {
  final _query = TextEditingController();
  List<LibraryLift> _lifts = const [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final merged = <String, LibraryLift>{};
    try {
      for (final lift in (await LiftBigCatalog.load()).lifts) {
        if (lift.isCardio) continue;
        merged[lift.id] = lift;
      }
    } catch (_) {}
    try {
      for (final lift in await widget.journal.listCustomLifts()) {
        if (lift.isCardio) continue;
        merged[lift.id] = lift;
      }
    } catch (_) {}
    if (!mounted) return;
    setState(
      () => _lifts = merged.values.toList()
        ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase())),
    );
  }

  @override
  void dispose() {
    _query.dispose();
    super.dispose();
  }

  void _choose(String name, {String? libraryId}) {
    liftBigSelectionHaptic();
    Navigator.of(context).pop(_PickedLift(name: name, libraryId: libraryId));
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.liftBig;
    final query = _query.text.trim();
    final searched = searchLifts(_lifts, query);
    final loggedNames = {
      for (final item in widget.series) item.name.trim().toLowerCase(),
    };
    final extraLogged = [
      for (final item in widget.series)
        if (query.isEmpty ||
            item.name.toLowerCase().contains(query.toLowerCase()))
          if (!_lifts.any(
            (lift) =>
                lift.name.trim().toLowerCase() ==
                item.name.trim().toLowerCase(),
          ))
            item.name,
    ];
    return SizedBox(
      height: liftBigPreferredHeight(context, 0.72),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Padding(
            padding: EdgeInsets.fromLTRB(16, 8, 16, 8),
            child: Text(
              'Choose a lift',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: TextField(
              controller: _query,
              textInputAction: TextInputAction.search,
              onChanged: (_) => setState(() {}),
              decoration: InputDecoration(
                hintText: 'Search lifts',
                prefixIcon: const Icon(Icons.search),
                suffixIcon: _query.text.isEmpty
                    ? null
                    : IconButton(
                        tooltip: 'Clear search',
                        onPressed: () => setState(_query.clear),
                        icon: const Icon(Icons.close),
                      ),
                isDense: true,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
            ),
          ),
          Expanded(
            child: ListView(
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
              children: [
                if (query.isNotEmpty &&
                    !_lifts.any(
                      (lift) =>
                          lift.name.trim().toLowerCase() == query.toLowerCase(),
                    ) &&
                    !loggedNames.contains(query.toLowerCase()))
                  ListTile(
                    leading: Icon(Icons.add, color: palette.primary),
                    title: Text('Use “$query”'),
                    onTap: () => _choose(query),
                  ),
                for (final name in extraLogged)
                  ListTile(
                    title: Text(name),
                    subtitle: const Text('Logged'),
                    onTap: () => _choose(name),
                  ),
                for (final lift in searched)
                  ListTile(
                    title: Text(lift.name),
                    subtitle:
                        loggedNames.contains(lift.name.trim().toLowerCase())
                        ? const Text('Logged')
                        : (lift.equipment.trim().isEmpty
                              ? null
                              : Text(lift.equipment)),
                    trailing: lift.name == widget.selectedName
                        ? Icon(Icons.check, color: palette.primary)
                        : null,
                    onTap: () => _choose(lift.name, libraryId: lift.id),
                  ),
                if (searched.isEmpty && extraLogged.isEmpty && query.isEmpty)
                  Padding(
                    padding: const EdgeInsets.all(16),
                    child: Text(
                      'Type a lift name to use it.',
                      style: TextStyle(color: palette.muted),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _CustomGoalProjectionSheet extends StatelessWidget {
  const _CustomGoalProjectionSheet({
    required this.progress,
    required this.projection,
    required this.unit,
    required this.onEdit,
    required this.onDelete,
  });

  final CustomGoalProgress progress;
  final CustomGoalProjection projection;
  final WeightUnit unit;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final palette = context.liftBig;
    final goal = progress.goal;
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            goal.lift,
            style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 4),
          Text(
            'Target ${formatWeightWithUnit(goal.targetWeightLbs, unit)}',
            style: TextStyle(color: palette.muted, fontWeight: FontWeight.w700),
          ),
          if ((goal.note ?? '').isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(goal.note!, style: const TextStyle(height: 1.3)),
          ],
          const SizedBox(height: 14),
          Text(
            projectionSummary(progress, projection, unit),
            style: const TextStyle(height: 1.35, fontWeight: FontWeight.w600),
          ),
          if (projection.kind == CustomGoalProjectionKind.projected) ...[
            const SizedBox(height: 10),
            Text(
              _projectionDetail(projection),
              style: TextStyle(color: palette.muted, height: 1.35),
            ),
          ],
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: OutlinedButton(
                  onPressed: () {
                    Navigator.of(context).pop();
                    onEdit();
                  },
                  child: const Text('Edit'),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: OutlinedButton(
                  onPressed: () {
                    Navigator.of(context).pop();
                    onDelete();
                  },
                  child: const Text('Delete'),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

String projectionSummary(
  CustomGoalProgress progress,
  CustomGoalProjection projection,
  WeightUnit unit,
) {
  switch (projection.kind) {
    case CustomGoalProjectionKind.noHistory:
      return 'No history yet for ${progress.goal.lift}. Log a working set to project when you might hit this goal.';
    case CustomGoalProjectionKind.reached:
      return 'Reached. Best working set is ${formatWeightWithUnit(progress.currentLbs, unit)}.';
    case CustomGoalProjectionKind.unreachable:
      return 'Recent sessions of this lift do not project to ${formatWeightWithUnit(progress.goal.targetWeightLbs, unit)} yet.';
    case CustomGoalProjectionKind.projected:
      final sessions = projection.sessionsRemaining ?? 0;
      final sessionWord = sessions == 1 ? 'session' : 'sessions';
      return '$sessions $sessionWord remaining from recent ${progress.goal.lift} sessions.';
  }
}

String _projectionDetail(CustomGoalProjection projection) {
  final days = projection.calendarDays;
  final dateKey = projection.estimatedDateKey;
  if (days == null || dateKey == null) {
    return 'Train this lift again to estimate a calendar date from how often you do it.';
  }
  if (days <= 0) return 'That lands around today if the same pace holds.';
  final weeks = days / 7;
  final pace = weeks >= 2
      ? 'About ${weeks.round()} weeks'
      : 'About $days ${days == 1 ? 'day' : 'days'}';
  return '$pace, around ${formatDisplayDate(dateKey)}, from how often you train this lift.';
}
