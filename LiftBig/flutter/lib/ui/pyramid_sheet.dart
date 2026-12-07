import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../plans/pasted_plan.dart';
import '../theme.dart';
import 'keyboard_dismiss.dart';
import 'liftbig_sheet.dart';

class PyramidChoice {
  const PyramidChoice({
    required this.reps,
    required this.weightRises,
    required this.step,
  });

  final List<int> reps;
  final bool weightRises;
  final double step;
}

/// Reads `12, 10, 8, 6` or `12-6` into the rungs of a pyramid.
List<int>? parseRepLadderText(String raw) {
  final text = raw.trim();
  if (text.isEmpty) return null;
  if (text.contains(',')) {
    final values = [
      for (final part in text.split(',')) int.tryParse(part.trim()),
    ].whereType<int>().toList();
    if (values.length < 2 || values.length != text.split(',').length) {
      return null;
    }
    if (values.any((value) => value < 1 || value > 100)) return null;
    return values;
  }
  final range = RegExp(r'^(\d+)\s*[-–]\s*(\d+)$').firstMatch(text);
  if (range == null) return null;
  final start = int.parse(range.group(1)!);
  final end = int.parse(range.group(2)!);
  if (start < 1 || end < 1 || start > 100 || end > 100) return null;
  return repLadder(start: start, end: end);
}

/// Weight for each rung. [baseWeight] is the load on the highest rep count.
List<String> pyramidWeights({
  required List<int> reps,
  required String baseWeight,
  required bool weightRises,
  required double step,
}) {
  final base = double.tryParse(baseWeight.trim());
  if (base == null) return [for (final _ in reps) ''];
  final text = _trimWeight(base);
  if (!weightRises || step == 0) return [for (final _ in reps) text];
  // Repeated counts such as 10, 10, 8 share a rung, so they share a weight.
  final rungs = reps.toSet().toList()..sort((a, b) => b.compareTo(a));
  return [
    for (final value in reps)
      _trimWeight(base + rungs.indexOf(value) * step),
  ];
}

/// The load on the highest rep count in [rows], which [pyramidWeights] builds
/// from. Using the first row instead would compound weight on an ascending
/// ladder every time a pyramid is applied again.
String pyramidBaseWeight(
  List<({String reps, String weight})>? rows, {
  required String fallback,
}) {
  if (rows == null || rows.isEmpty) return fallback;
  int? bestReps;
  String? bestWeight;
  for (final row in rows) {
    final reps = int.tryParse(row.reps.trim());
    final weight = row.weight.trim();
    if (reps == null || weight.isEmpty) continue;
    if (bestReps == null || reps > bestReps) {
      bestReps = reps;
      bestWeight = weight;
    }
  }
  return bestWeight ?? fallback;
}

String _trimWeight(double value) {
  if (value == value.roundToDouble()) return value.round().toString();
  return value.toStringAsFixed(1);
}

Future<PyramidChoice?> showPyramidSheet(BuildContext context) {
  return showLiftBigSheet<PyramidChoice>(
    context,
    builder: (context) => const _PyramidSheet(),
  );
}

class _PyramidSheet extends StatefulWidget {
  const _PyramidSheet();

  @override
  State<_PyramidSheet> createState() => _PyramidSheetState();
}

class _PyramidSheetState extends State<_PyramidSheet> {
  final _reps = TextEditingController(text: '12, 10, 8, 6');
  final _step = TextEditingController(text: '10');
  var _rises = false;
  String? _error;

  @override
  void dispose() {
    _reps.dispose();
    _step.dispose();
    super.dispose();
  }

  void _save() {
    final reps = parseRepLadderText(_reps.text);
    if (reps == null) {
      setState(() => _error = 'Use 12, 10, 8, 6 or 12-6.');
      return;
    }
    final step = double.tryParse(_step.text.trim()) ?? 0;
    Navigator.pop(
      context,
      PyramidChoice(reps: reps, weightRises: _rises, step: step < 0 ? 0 : step),
    );
  }

  @override
  Widget build(BuildContext context) {
    final bottom = MediaQuery.paddingOf(context).bottom;
    return KeyboardDismiss(
      fill: false,
      child: Padding(
        padding: EdgeInsets.fromLTRB(20, 8, 20, 16 + bottom),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              'Pyramid',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 8),
            Text(
              'Each number becomes its own set. The weight already on the lift is the load for the highest reps.',
              style: TextStyle(color: context.liftBig.muted, height: 1.35),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _reps,
              decoration: const InputDecoration(
                labelText: 'Reps',
                hintText: '12, 10, 8, 6',
              ),
              onTap: scheduleRevealFocusedField,
            ),
            const SizedBox(height: 8),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Weight rises as reps fall'),
              value: _rises,
              onChanged: (value) => setState(() => _rises = value),
            ),
            if (_rises)
              TextField(
                controller: _step,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                inputFormatters: [
                  FilteringTextInputFormatter.allow(RegExp(r'[0-9.]')),
                ],
                decoration: const InputDecoration(labelText: 'Weight added each rung'),
                onTap: scheduleRevealFocusedField,
              ),
            if (_error != null) ...[
              const SizedBox(height: 8),
              Text(_error!, style: TextStyle(color: context.liftBig.primary)),
            ],
            const SizedBox(height: 12),
            FilledButton(
              onPressed: _save,
              style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(48)),
              child: const Text('Add sets'),
            ),
          ],
        ),
      ),
    );
  }
}
