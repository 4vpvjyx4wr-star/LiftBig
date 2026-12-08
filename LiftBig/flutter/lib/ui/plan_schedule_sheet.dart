import 'package:flutter/material.dart';

import '../date_key.dart';
import '../theme.dart';
import 'liftbig_sheet.dart';

class PlanScheduleSheetResult {
  const PlanScheduleSheetResult({
    required this.startDateKey,
    this.endDateKey,
    this.preferredLiftWeekdays = const {},
    this.preferredRestWeekdays = const {},
  });

  final String startDateKey;
  final String? endDateKey;
  final Set<int> preferredLiftWeekdays;
  final Set<int> preferredRestWeekdays;
}

/// Bottom sheet to pick start/end dates and preferred lift/rest weekdays.
Future<PlanScheduleSheetResult?> showPlanScheduleStartDateSheet(
  BuildContext context, {
  required String planTitle,
  required int workoutCount,
  String? initialStartDateKey,
  String? initialEndDateKey,
  Set<int> initialLiftWeekdays = const {},
  Set<int> initialRestWeekdays = const {},
}) {
  return showLiftBigSheet<PlanScheduleSheetResult>(
    context,
    builder: (context) => _PlanScheduleStartSheet(
      planTitle: planTitle,
      workoutCount: workoutCount,
      initialStartDateKey: initialStartDateKey,
      initialEndDateKey: initialEndDateKey,
      initialLiftWeekdays: initialLiftWeekdays,
      initialRestWeekdays: initialRestWeekdays,
    ),
  );
}

const _weekdayChoices = <({int value, String label})>[
  (value: DateTime.monday, label: 'Mon'),
  (value: DateTime.tuesday, label: 'Tue'),
  (value: DateTime.wednesday, label: 'Wed'),
  (value: DateTime.thursday, label: 'Thu'),
  (value: DateTime.friday, label: 'Fri'),
  (value: DateTime.saturday, label: 'Sat'),
  (value: DateTime.sunday, label: 'Sun'),
];

class _PlanScheduleStartSheet extends StatefulWidget {
  const _PlanScheduleStartSheet({
    required this.planTitle,
    required this.workoutCount,
    this.initialStartDateKey,
    this.initialEndDateKey,
    this.initialLiftWeekdays = const {},
    this.initialRestWeekdays = const {},
  });

  final String planTitle;
  final int workoutCount;
  final String? initialStartDateKey;
  final String? initialEndDateKey;
  final Set<int> initialLiftWeekdays;
  final Set<int> initialRestWeekdays;

  @override
  State<_PlanScheduleStartSheet> createState() =>
      _PlanScheduleStartSheetState();
}

class _PlanScheduleStartSheetState extends State<_PlanScheduleStartSheet> {
  late DateTime _start;
  DateTime? _end;
  late Set<int> _liftDays;
  late Set<int> _restDays;

  @override
  void initState() {
    super.initState();
    final startKey = widget.initialStartDateKey;
    _start = (startKey != null && isValidDateKey(startKey))
        ? parseDateKey(startKey)
        : DateTime.now();
    final endKey = widget.initialEndDateKey;
    _end = (endKey != null && isValidDateKey(endKey))
        ? parseDateKey(endKey)
        : null;
    _liftDays = {...widget.initialLiftWeekdays};
    _restDays = {...widget.initialRestWeekdays};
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

  void _apply() {
    Navigator.pop(
      context,
      PlanScheduleSheetResult(
        startDateKey: toDateKey(_start),
        endDateKey: _end == null ? null : toDateKey(_end!),
        preferredLiftWeekdays: _liftDays,
        preferredRestWeekdays: _restDays,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final bottom = MediaQuery.paddingOf(context).bottom;
    final colors = context.liftBig;
    return Padding(
      padding: EdgeInsets.fromLTRB(16, 8, 16, 16 + bottom),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              'Add to Calendar',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 4),
            Text(
              widget.planTitle,
              textAlign: TextAlign.center,
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
            Text(
              '${widget.workoutCount} workouts · place them on the days you lift.',
              textAlign: TextAlign.center,
              style: TextStyle(color: colors.muted, fontSize: 12),
            ),
            const SizedBox(height: 16),
            Text(
              'Start Date',
              style: TextStyle(
                color: colors.muted,
                fontSize: 10,
                fontWeight: FontWeight.w700,
                letterSpacing: 0.5,
              ),
            ),
            const SizedBox(height: 8),
            OutlinedButton(
              onPressed: _pickStart,
              child: Align(
                alignment: Alignment.centerLeft,
                child: Text(formatDisplayDate(toDateKey(_start))),
              ),
            ),
            const SizedBox(height: 12),
            Text(
              'End Date (optional)',
              style: TextStyle(
                color: colors.muted,
                fontSize: 10,
                fontWeight: FontWeight.w700,
                letterSpacing: 0.5,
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
                            ? 'No end date'
                            : formatDisplayDate(toDateKey(_end!)),
                      ),
                    ),
                  ),
                ),
                if (_end != null) ...[
                  const SizedBox(width: 8),
                  IconButton(
                    onPressed: () => setState(() => _end = null),
                    icon: const Icon(Icons.clear),
                    tooltip: 'Clear end date',
                  ),
                ],
              ],
            ),
            const SizedBox(height: 14),
            Text(
              'Preferred lift days',
              style: TextStyle(
                color: colors.muted,
                fontSize: 10,
                fontWeight: FontWeight.w700,
                letterSpacing: 0.5,
              ),
            ),
            const SizedBox(height: 8),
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
            const SizedBox(height: 12),
            Text(
              'Preferred rest days',
              style: TextStyle(
                color: colors.muted,
                fontSize: 10,
                fontWeight: FontWeight.w700,
                letterSpacing: 0.5,
              ),
            ),
            const SizedBox(height: 8),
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
            const SizedBox(height: 8),
            Text(
              'Leave both empty to schedule one workout per consecutive day.',
              style: TextStyle(color: colors.muted, fontSize: 12, height: 1.35),
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: () => Navigator.pop(context),
                    child: const Text('Cancel'),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: FilledButton(
                    onPressed: _apply,
                    child: const Text('Apply to Calendar'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
