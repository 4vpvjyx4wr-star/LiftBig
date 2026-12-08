import 'package:flutter/material.dart';

import '../catalog/liftbig_catalog.dart';
import '../date_key.dart';
import '../ids.dart';
import '../journal/journal_repository.dart';
import '../plans/custom_plans.dart';
import '../plans/pasted_plan.dart';
import '../plans/plan_schedule.dart';
import '../theme.dart';
import 'build_plan_sheet.dart';
import 'liftbig_sheet.dart';

const _weekdayChoices = <({int value, String label})>[
  (value: DateTime.monday, label: 'Mon'),
  (value: DateTime.tuesday, label: 'Tue'),
  (value: DateTime.wednesday, label: 'Wed'),
  (value: DateTime.thursday, label: 'Thu'),
  (value: DateTime.friday, label: 'Fri'),
  (value: DateTime.saturday, label: 'Sat'),
  (value: DateTime.sunday, label: 'Sun'),
];

/// Opens the Current Plan visual editor with schedule controls.
Future<bool> showActivePlanEditorSheet(
  BuildContext context, {
  required JournalRepository journal,
  required LiftBigCatalog catalog,
  required PremadePlan plan,
  required List<PremadePlan> customPlans,
  ActivePlanSchedule? initialSchedule,
}) async {
  final saved = await showLiftBigSheet<bool>(
    context,
    backgroundColor: context.liftBig.background,
    builder: (context) => SizedBox(
      height: liftBigPreferredHeight(context, 0.94),
      child: _ActivePlanEditorSheet(
        journal: journal,
        catalog: catalog,
        plan: plan,
        customPlans: customPlans,
        initialSchedule: initialSchedule,
      ),
    ),
  );
  return saved == true;
}

class _ActivePlanEditorSheet extends StatefulWidget {
  const _ActivePlanEditorSheet({
    required this.journal,
    required this.catalog,
    required this.plan,
    required this.customPlans,
    this.initialSchedule,
  });

  final JournalRepository journal;
  final LiftBigCatalog catalog;
  final PremadePlan plan;
  final List<PremadePlan> customPlans;
  final ActivePlanSchedule? initialSchedule;

  @override
  State<_ActivePlanEditorSheet> createState() => _ActivePlanEditorSheetState();
}

class _ActivePlanEditorSheetState extends State<_ActivePlanEditorSheet> {
  late PremadePlan _plan;
  late List<PlanScheduleSlot> _slots;
  late DateTime _start;
  DateTime? _end;
  late Set<int> _liftDays;
  late Set<int> _restDays;
  var _expanded = <int>{};
  var _applying = false;
  var _saving = false;

  @override
  void initState() {
    super.initState();
    _plan = widget.plan;
    final schedule = widget.initialSchedule;
    _slots = slotsFromMarkers(_plan.workouts, schedule?.slotMarkers ?? const []);
    final startKey = schedule?.startDateKey;
    _start = (startKey != null && isValidDateKey(startKey))
        ? parseDateKey(startKey)
        : DateTime.now();
    final endKey = schedule?.endDateKey;
    _end = (endKey != null && isValidDateKey(endKey))
        ? parseDateKey(endKey)
        : null;
    _liftDays = {...?schedule?.preferredLiftWeekdays};
    _restDays = {...?schedule?.preferredRestWeekdays};
  }

  List<SchedulePreviewEntry> get _preview => buildAvailabilitySchedule(
        startDateKey: toDateKey(_start),
        endDateKey: _end == null ? null : toDateKey(_end!),
        slots: _slots,
        preferredLiftWeekdays: _liftDays,
        preferredRestWeekdays: _restDays,
      );

  ActivePlanSchedule _schedulePrefs() {
    return ActivePlanSchedule(
      planName: _plan.name,
      planId: _plan.id,
      startDateKey: toDateKey(_start),
      endDateKey: _end == null ? null : toDateKey(_end!),
      preferredLiftWeekdays: _liftDays,
      preferredRestWeekdays: _restDays,
      slotMarkers: markersFromSlots(_slots),
    );
  }

  Future<void> _pickStart() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _start,
      firstDate: DateTime(2020),
      lastDate: DateTime(2100),
    );
    if (picked != null) {
      setState(() {
        _start = picked;
        if (_end != null && _end!.isBefore(_start)) _end = null;
      });
    }
  }

  Future<void> _pickEnd() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _end ?? _start,
      firstDate: _start,
      lastDate: DateTime(2100),
    );
    if (picked != null) setState(() => _end = picked);
  }

  void _insertRestAfter(int index) {
    setState(() {
      _slots = [
        ..._slots.take(index + 1),
        const PlanScheduleSlot.rest(),
        ..._slots.skip(index + 1),
      ];
    });
  }

  void _removeSlot(int index) {
    final slot = _slots[index];
    if (!slot.isRest) return;
    setState(() {
      _slots = [..._slots]..removeAt(index);
    });
  }

  Future<void> _editWorkouts() async {
    final isCustom = widget.customPlans.any((plan) => plan.id == _plan.id) ||
        _plan.id.startsWith('custom:');
    final previous = List<PlanScheduleSlot>.from(_slots);
    final saved = await showBuildPlanSheet(
      context,
      catalog: widget.catalog,
      journal: widget.journal,
      initial: customPlanAsParsed(_plan, widget.catalog.lifts),
      replacePlanId: isCustom ? _plan.id : null,
    );
    if (!mounted || saved != true) return;
    final custom = await loadCustomPlans(
      journal: widget.journal,
      catalog: widget.catalog,
    );
    PremadePlan? next;
    for (final plan in custom) {
      if ((isCustom && plan.id == _plan.id) ||
          plan.name.toLowerCase() == _plan.name.toLowerCase()) {
        next = plan;
        break;
      }
    }
    if (next == null || next.workouts.isEmpty) {
      showLiftBigNotice(
        context,
        'Plan saved, but workouts could not be reloaded.',
      );
      return;
    }
    setState(() {
      _plan = next!;
      _slots = _rebuildSlotsKeepingRests(next.workouts, previous);
    });
    showLiftBigNotice(context, 'Plan workouts updated.');
  }

  List<PlanScheduleSlot> _rebuildSlotsKeepingRests(
    List<CatalogWorkout> workouts,
    List<PlanScheduleSlot> previous,
  ) {
    final markers = <String>[];
    var workoutIndex = 0;
    for (final slot in previous) {
      if (slot.isRest) {
        markers.add('rest');
      } else if (workoutIndex < workouts.length) {
        markers.add('w$workoutIndex');
        workoutIndex += 1;
      }
    }
    while (workoutIndex < workouts.length) {
      markers.add('w$workoutIndex');
      workoutIndex += 1;
    }
    return slotsFromMarkers(workouts, markers);
  }

  Future<void> _ensurePlanPersisted() async {
    final knownCustom = widget.customPlans.any((plan) => plan.id == _plan.id);
    final knownCatalog = widget.catalog.plans.any((plan) => plan.id == _plan.id);
    if (knownCustom || knownCatalog) return;
    final existing = await widget.journal.templatesJson();
    final payload = appendBuiltPlanToTemplatesJson(
      existing: existing,
      planName: _plan.name,
      workouts: [
        for (final workout in _plan.workouts) builtWorkoutFromCatalog(workout),
      ],
      createId: newId,
    );
    if (payload == null) return;
    await widget.journal.saveTemplatesJson(payload);
    final custom = await loadCustomPlans(
      journal: widget.journal,
      catalog: widget.catalog,
    );
    for (final plan in custom) {
      if (plan.name.toLowerCase() == _plan.name.toLowerCase() &&
          plan.workouts.isNotEmpty) {
        _plan = plan;
        break;
      }
    }
  }

  Future<void> _savePrefsOnly() async {
    if (_saving) return;
    setState(() => _saving = true);
    try {
      await _ensurePlanPersisted();
      await widget.journal.saveActivePlanSchedule(_schedulePrefs());
      if (mounted) Navigator.pop(context, true);
    } catch (error) {
      if (!mounted) return;
      showLiftBigNotice(context, '$error');
      setState(() => _saving = false);
    }
  }

  Future<void> _applyToCalendar() async {
    if (_applying) return;
    setState(() => _applying = true);
    try {
      await _ensurePlanPersisted();
      await widget.journal.saveActivePlanSchedule(_schedulePrefs());
      final workouts = [
        for (final slot in _slots)
          if (!slot.isRest && slot.workout != null) slot.workout!,
      ];
      final written = await applyPlanScheduleToJournal(
        journal: widget.journal,
        startDateKey: toDateKey(_start),
        endDateKey: _end == null ? null : toDateKey(_end!),
        planName: _plan.name,
        workouts: workouts,
        slots: _slots,
        preferredLiftWeekdays: _liftDays,
        preferredRestWeekdays: _restDays,
        onlyFutureUnlogged: true,
        confirmConflict: (message) async {
          final ok = await showDialog<bool>(
            context: context,
            builder: (context) => AlertDialog(
              title: const Text('Dates Already Have Workouts'),
              content: Text(message),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(context, false),
                  child: const Text('Cancel'),
                ),
                FilledButton(
                  onPressed: () => Navigator.pop(context, true),
                  child: const Text('Continue'),
                ),
              ],
            ),
          );
          return ok == true;
        },
      );
      if (!mounted) return;
      if (written == null) {
        setState(() => _applying = false);
        return;
      }
      showLiftBigNotice(
        context,
        written == 0
            ? 'Nothing was scheduled.'
            : '${_plan.name} applied to $written ${written == 1 ? 'day' : 'days'}.',
      );
      Navigator.pop(context, true);
    } catch (error) {
      if (!mounted) return;
      showLiftBigNotice(context, '$error');
      setState(() => _applying = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.liftBig;
    final preview = _preview;
    final workoutCount = _slots.where((slot) => !slot.isRest).length;
    final restCount = _slots.where((slot) => slot.isRest).length;

    return Column(
      children: [
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
            children: [
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: [
                      colors.primary.withValues(alpha: 0.28),
                      colors.card,
                    ],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: colors.border),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _plan.name,
                      style: const TextStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      '$workoutCount workouts · $restCount rest ${restCount == 1 ? 'day' : 'days'} in plan',
                      style: TextStyle(color: colors.muted),
                    ),
                    const SizedBox(height: 12),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        FilledButton.tonal(
                          onPressed: _editWorkouts,
                          child: const Text('Edit workouts'),
                        ),
                        OutlinedButton(
                          onPressed: () => setState(() {
                            _slots = [..._slots, const PlanScheduleSlot.rest()];
                          }),
                          child: const Text('Add rest day'),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 18),
              Text(
                'Schedule',
                style: TextStyle(
                  fontWeight: FontWeight.w800,
                  color: colors.primary,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                'Set start/end dates and the weekdays you lift or rest. Apply only rewrites upcoming unlogged days.',
                style: TextStyle(color: colors.muted, height: 1.35),
              ),
              const SizedBox(height: 10),
              OutlinedButton(
                onPressed: _pickStart,
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Text('Start · ${formatDisplayDate(toDateKey(_start))}'),
                ),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: _pickEnd,
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: Text(
                          _end == null
                              ? 'End · none'
                              : 'End · ${formatDisplayDate(toDateKey(_end!))}',
                        ),
                      ),
                    ),
                  ),
                  if (_end != null)
                    IconButton(
                      onPressed: () => setState(() => _end = null),
                      icon: const Icon(Icons.clear),
                    ),
                ],
              ),
              const SizedBox(height: 10),
              Text('Lift days', style: TextStyle(color: colors.muted, fontSize: 12)),
              const SizedBox(height: 6),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final day in _weekdayChoices)
                    FilterChip(
                      label: Text(day.label),
                      selected: _liftDays.contains(day.value),
                      onSelected: (selected) => setState(() {
                        if (selected) {
                          _liftDays.add(day.value);
                          _restDays.remove(day.value);
                        } else {
                          _liftDays.remove(day.value);
                        }
                      }),
                    ),
                ],
              ),
              const SizedBox(height: 10),
              Text('Rest days', style: TextStyle(color: colors.muted, fontSize: 12)),
              const SizedBox(height: 6),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final day in _weekdayChoices)
                    FilterChip(
                      label: Text(day.label),
                      selected: _restDays.contains(day.value),
                      onSelected: (selected) => setState(() {
                        if (selected) {
                          _restDays.add(day.value);
                          _liftDays.remove(day.value);
                        } else {
                          _restDays.remove(day.value);
                        }
                      }),
                    ),
                ],
              ),
              const SizedBox(height: 14),
              Text(
                'Preview (${preview.length})',
                style: TextStyle(
                  fontWeight: FontWeight.w800,
                  color: colors.primary,
                ),
              ),
              const SizedBox(height: 8),
              if (preview.isEmpty)
                Text(
                  'Nothing to schedule yet.',
                  style: TextStyle(color: colors.muted),
                )
              else
                for (final entry in preview.take(21))
                  Padding(
                    padding: const EdgeInsets.only(bottom: 6),
                    child: Row(
                      children: [
                        SizedBox(
                          width: 108,
                          child: Text(
                            formatNumericDate(entry.dateKey),
                            style: const TextStyle(fontWeight: FontWeight.w700),
                          ),
                        ),
                        Expanded(
                          child: Text(
                            entry.isRest
                                ? 'Rest'
                                : (entry.workout?.name ?? 'Workout'),
                            style: TextStyle(
                              color: entry.isRest ? colors.muted : null,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
              if (preview.length > 21)
                Text(
                  '+ ${preview.length - 21} more…',
                  style: TextStyle(color: colors.muted),
                ),
              const SizedBox(height: 18),
              Text(
                'Plan days',
                style: TextStyle(
                  fontWeight: FontWeight.w800,
                  color: colors.primary,
                ),
              ),
              const SizedBox(height: 8),
              for (var i = 0; i < _slots.length; i++)
                _slotCard(context, i, colors),
            ],
          ),
        ),
        SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
            child: Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: _applying || _saving ? null : _savePrefsOnly,
                    child: Text(_saving ? 'Saving…' : 'Save'),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: FilledButton(
                    onPressed: _applying || _saving ? null : _applyToCalendar,
                    child: Text(_applying ? 'Applying…' : 'Apply to calendar'),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _slotCard(BuildContext context, int index, LiftBigPalette colors) {
    final slot = _slots[index];
    final expanded = _expanded.contains(index);
    if (slot.isRest) {
      return Container(
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: colors.cardInner,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: colors.border),
        ),
        child: Row(
          children: [
            CircleAvatar(
              radius: 14,
              backgroundColor: colors.border,
              child: Text('${index + 1}', style: const TextStyle(fontSize: 12)),
            ),
            const SizedBox(width: 10),
            const Expanded(
              child: Text(
                'Rest day',
                style: TextStyle(fontWeight: FontWeight.w700),
              ),
            ),
            IconButton(
              onPressed: () => _removeSlot(index),
              icon: const Icon(Icons.delete_outline),
              tooltip: 'Remove rest day',
            ),
          ],
        ),
      );
    }
    final workout = slot.workout!;
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(
        color: colors.card,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: colors.border),
      ),
      child: Column(
        children: [
          ListTile(
            leading: CircleAvatar(
              radius: 14,
              backgroundColor: colors.primary.withValues(alpha: 0.2),
              child: Text(
                '${index + 1}',
                style: TextStyle(
                  fontSize: 12,
                  color: colors.primary,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
            title: Text(
              workout.name,
              style: const TextStyle(fontWeight: FontWeight.w800),
            ),
            subtitle: Text(
              '${workout.lifts.length} lifts',
              style: TextStyle(color: colors.muted),
            ),
            trailing: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                IconButton(
                  onPressed: () => _insertRestAfter(index),
                  icon: const Icon(Icons.hotel_outlined),
                  tooltip: 'Insert rest day after',
                ),
                IconButton(
                  onPressed: () => setState(() {
                    if (expanded) {
                      _expanded.remove(index);
                    } else {
                      _expanded.add(index);
                    }
                  }),
                  icon: Icon(expanded ? Icons.expand_less : Icons.expand_more),
                ),
              ],
            ),
          ),
          if (expanded)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
              child: Column(
                children: [
                  for (final lift in workout.lifts)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: colors.cardInner,
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: colors.border),
                        ),
                        child: Text(
                          [
                            lift.name,
                            if (lift.sets.isNotEmpty)
                              '${lift.sets.length}×${lift.sets.first.reps}'
                                  '${lift.sets.first.weight.trim().isEmpty ? '' : ' @ ${lift.sets.first.weight}'}',
                          ].join(' · '),
                          style: const TextStyle(fontWeight: FontWeight.w600),
                        ),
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
