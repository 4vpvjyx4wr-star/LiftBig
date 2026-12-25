import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../catalog/liftbig_catalog.dart';
import '../date_key.dart';
import '../journal/journal_repository.dart';
import '../model/journal_day.dart';
import '../progress/custom_goals.dart';
import '../progress/lift_progress.dart';
import '../theme.dart';
import '../utils/weight_units.dart';
import 'chart_axis_labels.dart';
import 'custom_goal_sheets.dart';
import 'keyboard_dismiss.dart';
import 'liftbig_sheet.dart';
import 'motion.dart';
import 'section_card.dart';

class ProgressPage extends StatefulWidget {
  const ProgressPage({
    super.key,
    required this.journal,
    this.refreshToken = 0,
  });

  final JournalRepository journal;
  final int refreshToken;

  @override
  State<ProgressPage> createState() => _ProgressPageState();
}

class _ProgressPageState extends State<ProgressPage> {
  List<LiftSeries> _series = const [];
  List<LiftRecord> _records = const [];
  Set<String> _earned = const {};
  TrainingSnapshot? _snapshot;
  List<JournalDay> _days = const [];
  List<CustomGoalProgress> _customGoals = const [];
  WeightUnit _unit = WeightUnit.lb;
  String? _selected;
  var _loaded = false;
  var _showLocked = false;
  var _showAllSessions = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(ProgressPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.refreshToken != widget.refreshToken) _load();
  }

  Future<void> _load() async {
    final days = await widget.journal.allDays();
    if (!mounted) return;
    List<LibraryLift> lifts = const [];
    try {
      lifts = (await LiftBigCatalog.load()).lifts;
    } catch (_) {}
    if (!mounted) return;
    final series = strengthSeries(days, lifts: lifts);
    final goals = await widget.journal.customGoals();
    final unit = await widget.journal.storedWeightUnit();
    if (!mounted) return;
    setState(() {
      _days = days;
      _series = series;
      _records = liftRecords(series);
      _earned = unlockedAchievements(days);
      _snapshot = trainingSnapshot(days);
      _customGoals = [
        for (final goal in goals) customGoalProgress(days, goal),
      ];
      _unit = unit;
      _selected = series.any((item) => item.name == _selected)
          ? _selected
          : (series.isEmpty ? null : series.first.name);
      _loaded = true;
    });
  }

  Future<void> _addCustomGoal() async {
    liftBigSelectionHaptic();
    final draft = await showCustomGoalEditorSheet(
      context,
      journal: widget.journal,
      series: _series,
    );
    if (draft == null || !mounted) return;
    await widget.journal.addCustomGoal(
      lift: draft.lift,
      targetWeightLbs: draft.targetWeightLbs,
      libraryId: draft.libraryId,
      note: draft.note,
    );
    if (!mounted) return;
    await _load();
  }

  Future<void> _editCustomGoal(CustomGoal goal) async {
    liftBigSelectionHaptic();
    final draft = await showCustomGoalEditorSheet(
      context,
      journal: widget.journal,
      series: _series,
      existing: goal,
    );
    if (draft == null || !mounted) return;
    await widget.journal.updateCustomGoal(
      id: goal.id,
      lift: draft.lift,
      targetWeightLbs: draft.targetWeightLbs,
      libraryId: draft.libraryId,
      note: draft.note,
    );
    if (!mounted) return;
    await _load();
  }

  Future<void> _deleteCustomGoal(CustomGoal goal) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete this goal?'),
        content: Text(
          '${goal.lift} · ${formatWeightWithUnit(goal.targetWeightLbs, _unit)}',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('Keep'),
          ),
          TextButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    await widget.journal.deleteCustomGoal(goal.id);
    if (!mounted) return;
    await _load();
  }

  Future<void> _openCustomGoal(CustomGoalProgress progress) async {
    liftBigSelectionHaptic();
    final projection = projectCustomGoal(goal: progress.goal, days: _days);
    await showCustomGoalProjectionSheet(
      context,
      progress: progress,
      projection: projection,
      unit: _unit,
      onEdit: () => _editCustomGoal(progress.goal),
      onDelete: () => _deleteCustomGoal(progress.goal),
    );
  }

  Future<void> _pickLift(BuildContext context) async {
    liftBigSelectionHaptic();
    final picked = await showLiftBigSheet<String>(
      context,
      builder: (context) => sheetAboveKeyboard(
        context,
        _LiftPickerSheet(series: _series, selected: _selected),
      ),
    );
    if (picked == null || !mounted) return;
    setState(() {
      _selected = picked;
      _showAllSessions = false;
    });
  }

  void _showAchievement(BuildContext context, Achievement item, bool earned) {
    liftBigSelectionHaptic();
    showLiftBigSheet<void>(
      context,
      builder: (context) => _AchievementDetail(item: item, earned: earned),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (!_loaded) {
      return const Center(child: CircularProgressIndicator());
    }
    LiftSeries? selected;
    for (final item in _series) {
      if (item.name == _selected) selected = item;
    }
    final earned = [
      for (final item in achievements)
        if (_earned.contains(item.id)) item,
    ];
    final locked = [
      for (final item in achievements)
        if (!_earned.contains(item.id)) item,
    ];
    final snapshot = _snapshot;
    final level = snapshot == null
        ? null
        : progressLevel(
            trainedDays: snapshot.trainedDays,
            achievementsEarned: earned.length,
            totalVolumeLb: snapshot.totalVolumeLb,
          );

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
      children: [
        if (snapshot != null && level != null) ...[
          _HeroHeader(snapshot: snapshot, level: level),
          const SizedBox(height: 16),
          if (snapshot.trainedDays == 0)
            Padding(
              padding: const EdgeInsets.only(bottom: 16),
              child: Text(
                'Your numbers start with a working set. A plan on the Plans tab sets up the next one.',
                style: TextStyle(color: context.liftBig.muted, height: 1.35),
              ),
            ),
          if (snapshot.trainedDays > 0) _RecordsSection(snapshot: snapshot, records: _records),
          _GoalSection(
            customGoals: _customGoals,
            goals: snapshot.trainedDays > 0 ? snapshot.nextGoals : const [],
            unit: _unit,
            onAdd: _addCustomGoal,
            onOpenCustom: _openCustomGoal,
            onEditCustom: (progress) => _editCustomGoal(progress.goal),
            onDeleteCustom: (progress) => _deleteCustomGoal(progress.goal),
          ),
        ],
        LiftBigSectionCard(
          title: 'Lifts Over Time',
          children: [
            Text(
              'Working sets only. Warmup sets stay in the log and do not move these numbers.',
              style: TextStyle(color: context.liftBig.muted),
            ),
            const SizedBox(height: 12),
            if (_series.isEmpty)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Text(
                  'Log a working set to see a lift over time.',
                  style: TextStyle(color: context.liftBig.muted),
                ),
              )
            else ...[
              _LiftPickerButton(selected: selected, onTap: () => _pickLift(context)),
              if (selected != null) ...[
                const SizedBox(height: 14),
                _LiftStats(series: selected),
                const SizedBox(height: 12),
                _WeightChart(key: ValueKey(selected.name), sessions: selected.sessions),
                const SizedBox(height: 12),
                for (final point in selected.sessions.reversed.take(_showAllSessions ? selected.sessions.length : 5))
                  _SessionRow(point: point),
                if (selected.sessions.length > 5)
                  Align(
                    alignment: Alignment.centerLeft,
                    child: TextButton(
                      onPressed: () => setState(() => _showAllSessions = !_showAllSessions),
                      child: Text(_showAllSessions ? 'Show fewer' : 'Show all ${selected.sessions.length} sessions'),
                    ),
                  ),
              ],
            ],
          ],
        ),
        LiftBigSectionCard(
          title: 'Achievements',
          trailing: _CountPill(text: '${earned.length} / ${achievements.length}'),
          children: [
            if (earned.isEmpty)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Text(
                  'None earned yet. A logged working day unlocks the first one.',
                  style: TextStyle(color: context.liftBig.muted),
                ),
              ),
            _AchievementGrid(
              items: [
                for (final item in earned) (item: item, earned: true),
                if (_showLocked)
                  for (final item in locked) (item: item, earned: false),
              ],
              onTap: (item, isEarned) => _showAchievement(context, item, isEarned),
            ),
            if (locked.isNotEmpty)
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  onPressed: () {
                    liftBigSelectionHaptic();
                    setState(() => _showLocked = !_showLocked);
                  },
                  icon: Icon(_showLocked ? Icons.expand_less : Icons.lock_outline, size: 18),
                  label: Text(_showLocked ? 'Hide locked' : 'See ${locked.length} locked'),
                ),
              ),
          ],
        ),
      ],
    );
  }
}

String _fmt(double value) {
  final whole = value.round().toString();
  final buffer = StringBuffer();
  for (var i = 0; i < whole.length; i++) {
    final fromEnd = whole.length - i;
    buffer.write(whole[i]);
    if (fromEnd > 1 && fromEnd % 3 == 1 && whole[i] != '-') buffer.write(',');
  }
  return buffer.toString();
}

class _CountPill extends StatelessWidget {
  const _CountPill({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    final palette = context.liftBig;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: palette.primary.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        text,
        style: TextStyle(color: palette.primary, fontWeight: FontWeight.w800),
      ),
    );
  }
}

class _HeroHeader extends StatelessWidget {
  const _HeroHeader({required this.snapshot, required this.level});

  final TrainingSnapshot snapshot;
  final ProgressLevel level;

  @override
  Widget build(BuildContext context) {
    final palette = context.liftBig;
    final streak = snapshot.currentStreak;
    final next = snapshot.nextStreakGoal;
    final previous = snapshot.previousWeekVolumeLb;
    final delta = previous == null ? null : snapshot.weekVolumeLb - previous;
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 16),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: palette.primary.withValues(alpha: 0.5)),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [palette.primary.withValues(alpha: 0.22), palette.card],
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              _LevelRing(level: level),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Level ${level.level}',
                      style: TextStyle(
                        fontSize: 26,
                        fontWeight: FontWeight.w900,
                        color: palette.foreground,
                        height: 1.1,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${_fmt(level.xp.toDouble())} XP · ${_fmt(level.xpToNext.toDouble())} to level ${level.level + 1}',
                      style: TextStyle(color: palette.muted, fontWeight: FontWeight.w600),
                    ),
                    const SizedBox(height: 10),
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      children: [
                        _HeroPill(
                          icon: Icons.local_fire_department,
                          text: streak == 0 ? 'No streak yet' : '$streak-day streak',
                          highlight: streak > 0,
                        ),
                        _HeroPill(
                          icon: Icons.emoji_events_outlined,
                          text: 'Best ${snapshot.longestStreak}',
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
          if (next != null && streak > 0) ...[
            const SizedBox(height: 14),
            Text(
              '$streak of $next days to the next streak badge',
              style: TextStyle(color: palette.muted, fontWeight: FontWeight.w700, fontSize: 13),
            ),
            const SizedBox(height: 6),
            _AnimatedBar(value: next == 0 ? 0 : streak / next),
          ],
          const SizedBox(height: 16),
          _WeekDots(trained: snapshot.weekTrained),
          const SizedBox(height: 12),
          Row(
            children: [
              _HeroStat(value: '${snapshot.weekSessions}', label: 'sessions'),
              _HeroStat(value: '${snapshot.weekSets}', label: 'sets'),
              _HeroStat(value: _fmt(snapshot.weekVolumeLb), label: 'lb this week'),
            ],
          ),
          if (delta != null) ...[
            const SizedBox(height: 8),
            Row(
              children: [
                Icon(
                  delta >= 0 ? Icons.trending_up : Icons.trending_down,
                  size: 18,
                  color: delta >= 0 ? palette.success : palette.muted,
                ),
                const SizedBox(width: 6),
                Text(
                  delta >= 0
                      ? '${_fmt(delta)} lb more than last week'
                      : '${_fmt(delta.abs())} lb less than last week',
                  style: TextStyle(color: palette.muted, fontWeight: FontWeight.w600),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _LevelRing extends StatelessWidget {
  const _LevelRing({required this.level});

  final ProgressLevel level;

  @override
  Widget build(BuildContext context) {
    final palette = context.liftBig;
    return SizedBox(
      width: 76,
      height: 76,
      child: TweenAnimationBuilder<double>(
        tween: Tween(begin: 0, end: level.ratio),
        duration: LiftBigMotion.slow,
        curve: LiftBigMotion.enter,
        builder: (context, value, child) => Stack(
          fit: StackFit.expand,
          children: [
            CircularProgressIndicator(
              value: value,
              strokeWidth: 7,
              strokeCap: StrokeCap.round,
              color: palette.primary,
              backgroundColor: palette.cardInner,
            ),
            child!,
          ],
        ),
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'LV',
                style: TextStyle(
                  color: palette.muted,
                  fontSize: 11,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 1,
                ),
              ),
              Text(
                '${level.level}',
                style: TextStyle(
                  color: palette.primary,
                  fontSize: 26,
                  fontWeight: FontWeight.w900,
                  height: 1,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _HeroPill extends StatelessWidget {
  const _HeroPill({required this.icon, required this.text, this.highlight = false});

  final IconData icon;
  final String text;
  final bool highlight;

  @override
  Widget build(BuildContext context) {
    final palette = context.liftBig;
    final color = highlight ? palette.primary : palette.muted;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: palette.background.withValues(alpha: 0.45),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: color.withValues(alpha: 0.5)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 16, color: color),
          const SizedBox(width: 4),
          Text(text, style: TextStyle(color: palette.foreground, fontWeight: FontWeight.w700, fontSize: 13)),
        ],
      ),
    );
  }
}

class _HeroStat extends StatelessWidget {
  const _HeroStat({required this.value, required this.label});

  final String value;
  final String label;

  @override
  Widget build(BuildContext context) {
    final palette = context.liftBig;
    return Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            value,
            style: TextStyle(fontSize: 22, fontWeight: FontWeight.w900, color: palette.foreground),
          ),
          Text(label, style: TextStyle(color: palette.muted, fontSize: 13, fontWeight: FontWeight.w600)),
        ],
      ),
    );
  }
}

class _WeekDots extends StatelessWidget {
  const _WeekDots({required this.trained});

  final List<bool> trained;

  @override
  Widget build(BuildContext context) {
    const labels = ['M', 'T', 'W', 'T', 'F', 'S', 'S'];
    final palette = context.liftBig;
    final today = DateTime.now().weekday - 1;
    return Row(
      children: [
        for (var i = 0; i < 7; i++)
          Expanded(
            child: Center(
              child: AnimatedContainer(
                duration: LiftBigMotion.medium,
                curve: LiftBigMotion.standard,
                width: 32,
                height: 32,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: i < trained.length && trained[i] ? palette.primary : palette.background.withValues(alpha: 0.5),
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: i == today ? palette.primary : palette.border,
                    width: i == today ? 2 : 1,
                  ),
                ),
                child: i < trained.length && trained[i]
                    ? Icon(Icons.check, size: 18, color: palette.onPrimary)
                    : Text(
                        labels[i],
                        style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: palette.muted),
                      ),
              ),
            ),
          ),
      ],
    );
  }
}

class _AnimatedBar extends StatelessWidget {
  const _AnimatedBar({required this.value});

  final double value;

  @override
  Widget build(BuildContext context) {
    final palette = context.liftBig;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: value.clamp(0, 1).toDouble()),
      duration: LiftBigMotion.slow,
      curve: LiftBigMotion.enter,
      builder: (context, animated, _) => LinearProgressIndicator(
        value: animated,
        minHeight: 8,
        borderRadius: BorderRadius.circular(8),
        color: palette.primary,
        backgroundColor: palette.cardInner,
      ),
    );
  }
}

class _RecordsSection extends StatelessWidget {
  const _RecordsSection({required this.snapshot, required this.records});

  final TrainingSnapshot snapshot;
  final List<LiftRecord> records;

  @override
  Widget build(BuildContext context) {
    final palette = context.liftBig;
    final heaviest = snapshot.heaviest;
    return LiftBigSectionCard(
      title: 'Records',
      children: [
        Row(
          children: [
            _BigLiftTile(label: 'Bench', value: snapshot.benchLb),
            const SizedBox(width: 8),
            _BigLiftTile(label: 'Squat', value: snapshot.squatLb),
            const SizedBox(width: 8),
            _BigLiftTile(label: 'Deadlift', value: snapshot.deadliftLb),
          ],
        ),
        const SizedBox(height: 12),
        if (heaviest != null)
          Text(
            'Heaviest set: ${heaviest.name} ${_fmt(heaviest.weightLb)} lb',
            style: const TextStyle(fontWeight: FontWeight.w700),
          ),
        Text(
          '${snapshot.trainedDays} trained days · ${_fmt(snapshot.totalVolumeLb)} lb moved',
          style: TextStyle(color: palette.muted),
        ),
        if (records.isNotEmpty) ...[
          const SizedBox(height: 12),
          Text(
            'Personal records',
            style: TextStyle(color: palette.muted, fontWeight: FontWeight.w800, fontSize: 13),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [for (final record in records.take(6)) _RecordChip(record: record)],
          ),
        ],
        const SizedBox(height: 6),
      ],
    );
  }
}

class _BigLiftTile extends StatelessWidget {
  const _BigLiftTile({required this.label, required this.value});

  final String label;
  final double value;

  @override
  Widget build(BuildContext context) {
    final palette = context.liftBig;
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 10),
        decoration: BoxDecoration(
          color: palette.cardInner,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: value > 0 ? palette.primary.withValues(alpha: 0.4) : palette.border),
        ),
        child: Column(
          children: [
            Text(
              value > 0 ? _fmt(value) : '—',
              style: TextStyle(
                fontSize: 22,
                fontWeight: FontWeight.w900,
                color: value > 0 ? palette.foreground : palette.muted,
              ),
            ),
            Text(
              value > 0 ? '$label · lb' : label,
              style: TextStyle(color: palette.muted, fontSize: 12, fontWeight: FontWeight.w700),
            ),
          ],
        ),
      ),
    );
  }
}

class _RecordChip extends StatelessWidget {
  const _RecordChip({required this.record});

  final LiftRecord record;

  @override
  Widget build(BuildContext context) {
    final palette = context.liftBig;
    return Container(
      padding: const EdgeInsets.fromLTRB(10, 6, 10, 6),
      decoration: BoxDecoration(
        color: record.isNew ? palette.primary.withValues(alpha: 0.14) : palette.cardInner,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: record.isNew ? palette.primary : palette.border),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Flexible(
            child: Text(
              '${record.name} · ${_fmt(record.weightLb)} lb',
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
          ),
          if (record.isNew) ...[
            const SizedBox(width: 6),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              decoration: BoxDecoration(color: palette.primary, borderRadius: BorderRadius.circular(6)),
              child: Text(
                'New!',
                style: TextStyle(color: palette.onPrimary, fontSize: 11, fontWeight: FontWeight.w900),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _GoalSection extends StatelessWidget {
  const _GoalSection({
    required this.customGoals,
    required this.goals,
    required this.unit,
    required this.onAdd,
    required this.onOpenCustom,
    required this.onEditCustom,
    required this.onDeleteCustom,
  });

  final List<CustomGoalProgress> customGoals;
  final List<GoalProgress> goals;
  final WeightUnit unit;
  final VoidCallback onAdd;
  final ValueChanged<CustomGoalProgress> onOpenCustom;
  final ValueChanged<CustomGoalProgress> onEditCustom;
  final ValueChanged<CustomGoalProgress> onDeleteCustom;

  @override
  Widget build(BuildContext context) {
    final palette = context.liftBig;
    final count = customGoals.length + goals.length;
    return LiftBigSectionCard(
      title: 'Up Next',
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextButton(
            onPressed: onAdd,
            child: const Text('Add'),
          ),
          _CountPill(text: '$count'),
        ],
      ),
      children: [
        if (customGoals.isEmpty && goals.isEmpty)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Text(
              'Add a lift and weight to chase. Built-in achievements stay below once training starts.',
              style: TextStyle(color: palette.muted, height: 1.3),
            ),
          ),
        for (var i = 0; i < customGoals.length; i++) ...[
          if (i > 0) ...[
            const SizedBox(height: 12),
            Divider(height: 1, color: palette.border),
            const SizedBox(height: 12),
          ],
          _CustomGoalRow(
            progress: customGoals[i],
            unit: unit,
            onOpen: () => onOpenCustom(customGoals[i]),
            onEdit: () => onEditCustom(customGoals[i]),
            onDelete: () => onDeleteCustom(customGoals[i]),
          ),
        ],
        for (var i = 0; i < goals.length; i++) ...[
          if (customGoals.isNotEmpty || i > 0) ...[
            const SizedBox(height: 12),
            Divider(height: 1, color: palette.border),
            const SizedBox(height: 12),
          ],
          _GoalRow(goal: goals[i]),
        ],
        const SizedBox(height: 4),
      ],
    );
  }
}

class _CustomGoalRow extends StatelessWidget {
  const _CustomGoalRow({
    required this.progress,
    required this.unit,
    required this.onOpen,
    required this.onEdit,
    required this.onDelete,
  });

  final CustomGoalProgress progress;
  final WeightUnit unit;
  final VoidCallback onOpen;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final palette = context.liftBig;
    final goal = progress.goal;
    final note = (goal.note ?? '').trim();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: InkWell(
                onTap: onOpen,
                borderRadius: BorderRadius.circular(12),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Row(
                    children: [
                      Icon(Icons.flag, color: palette.primary, size: 20),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          '${goal.lift} · ${formatWeightWithUnit(goal.targetWeightLbs, unit)}',
                          style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15),
                        ),
                      ),
                      Text(
                        '${(progress.ratio * 100).round()}%',
                        style: TextStyle(
                          color: palette.muted,
                          fontWeight: FontWeight.w700,
                          fontSize: 12,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            IconButton(
              tooltip: 'Edit goal',
              visualDensity: VisualDensity.compact,
              onPressed: onEdit,
              icon: const Icon(Icons.edit_outlined, size: 18),
            ),
            IconButton(
              tooltip: 'Delete goal',
              visualDensity: VisualDensity.compact,
              onPressed: onDelete,
              icon: const Icon(Icons.delete_outline, size: 18),
            ),
          ],
        ),
        InkWell(
          onTap: onOpen,
          borderRadius: BorderRadius.circular(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const SizedBox(height: 4),
              Text(
                note.isEmpty
                    ? (progress.currentLbs <= 0
                        ? 'No working sets logged for this lift yet.'
                        : '${formatWeightWithUnit(progress.currentLbs, unit)} of ${formatWeightWithUnit(goal.targetWeightLbs, unit)}')
                    : note,
                style: TextStyle(color: palette.muted, height: 1.3),
              ),
              const SizedBox(height: 8),
              _AnimatedBar(value: progress.ratio),
              const SizedBox(height: 4),
              Text(
                '${formatWeightWithUnit(progress.currentLbs, unit)} of ${formatWeightWithUnit(goal.targetWeightLbs, unit)}',
                style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _GoalRow extends StatelessWidget {
  const _GoalRow({required this.goal});

  final GoalProgress goal;

  @override
  Widget build(BuildContext context) {
    final palette = context.liftBig;
    final current = goal.current >= 100
        ? _fmt(goal.current)
        : goal.current.toStringAsFixed(
            goal.current == goal.current.roundToDouble() ? 0 : 1,
          );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Icon(Icons.flag_outlined, color: palette.primary, size: 20),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                goal.achievement.title,
                style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15),
              ),
            ),
            Text(
              '${(goal.ratio * 100).round()}%',
              style: TextStyle(
                color: palette.muted,
                fontWeight: FontWeight.w700,
                fontSize: 12,
              ),
            ),
          ],
        ),
        const SizedBox(height: 4),
        Text(
          goal.achievement.description,
          style: TextStyle(color: palette.muted, height: 1.3),
        ),
        const SizedBox(height: 8),
        _AnimatedBar(value: goal.ratio.toDouble()),
        const SizedBox(height: 4),
        Text(
          '$current of ${_fmt(goal.target)}',
          style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
        ),
      ],
    );
  }
}

class _LiftPickerButton extends StatelessWidget {
  const _LiftPickerButton({required this.selected, required this.onTap});

  final LiftSeries? selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final palette = context.liftBig;
    final item = selected;
    return Material(
      color: palette.cardInner,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: palette.border),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 12, 12, 12),
          child: Row(
            children: [
              Icon(Icons.search, color: palette.muted),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      item?.name ?? 'Choose a Lift',
                      style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
                    ),
                    if (item != null) ...[
                      const SizedBox(height: 2),
                      Text(
                        '${item.latestCompleted ? 'Completed' : 'Not completed'}'
                        ' · ${item.sessions.length} ${item.sessions.length == 1 ? 'time' : 'times'}.',
                        style: TextStyle(color: palette.muted),
                      ),
                    ],
                  ],
                ),
              ),
              Icon(Icons.expand_more, color: palette.primary),
            ],
          ),
        ),
      ),
    );
  }
}

class _LiftPickerSheet extends StatefulWidget {
  const _LiftPickerSheet({required this.series, required this.selected});

  final List<LiftSeries> series;
  final String? selected;

  @override
  State<_LiftPickerSheet> createState() => _LiftPickerSheetState();
}

class _LiftPickerSheetState extends State<_LiftPickerSheet> {
  final _query = TextEditingController();

  @override
  void dispose() {
    _query.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.liftBig;
    final words = _query.text.trim().toLowerCase().split(RegExp(r'\s+')).where((word) => word.isNotEmpty);
    final matches = [
      for (final item in widget.series)
        if (words.every(item.name.toLowerCase().contains)) item,
    ];
    return SizedBox(
      height: liftBigPreferredHeight(context, 0.72),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Padding(
            padding: EdgeInsets.fromLTRB(16, 8, 16, 8),
            child: Text(
              'Lifts Over Time',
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
                hintText: 'Search your lifts',
                prefixIcon: const Icon(Icons.search),
                suffixIcon: _query.text.isEmpty
                    ? null
                    : IconButton(
                        tooltip: 'Clear search',
                        onPressed: () => setState(_query.clear),
                        icon: const Icon(Icons.close),
                      ),
                isDense: true,
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
              ),
            ),
          ),
          Expanded(
            child: matches.isEmpty
                ? Center(
                    child: Text('No logged lift matches.', style: TextStyle(color: palette.muted)),
                  )
                : ListView.builder(
                    keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
                    itemCount: matches.length,
                    itemBuilder: (context, index) {
                      final item = matches[index];
                      return ListTile(
                        title: Text(item.name),
                        subtitle: Text(
                          '${item.latestCompleted ? 'Completed' : 'Not completed'}'
                          ' · ${item.sessions.length} ${item.sessions.length == 1 ? 'time' : 'times'}.',
                        ),
                        trailing: item.name == widget.selected
                            ? Icon(Icons.check, color: palette.primary)
                            : null,
                        onTap: () {
                          liftBigSelectionHaptic();
                          Navigator.of(context).pop(item.name);
                        },
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}

class _LiftStats extends StatelessWidget {
  const _LiftStats({required this.series});

  final LiftSeries series;

  @override
  Widget build(BuildContext context) {
    final sessions = series.sessions;
    final best = sessions.map((point) => point.maxWeightLbs).reduce(math.max);
    final latest = sessions.last.maxWeightLbs;
    final first = sessions.first.maxWeightLbs;
    final gain = latest - first;
    return Row(
      children: [
        _StatTile(label: 'Best', value: '${_fmt(best)} lb'),
        const SizedBox(width: 8),
        _StatTile(label: 'Latest', value: '${_fmt(latest)} lb'),
        const SizedBox(width: 8),
        _StatTile(
          label: 'Since first',
          value: sessions.length < 2 ? '—' : '${gain >= 0 ? '+' : '−'}${_fmt(gain.abs())} lb',
          highlight: gain > 0 && sessions.length >= 2,
        ),
      ],
    );
  }
}

class _StatTile extends StatelessWidget {
  const _StatTile({required this.label, required this.value, this.highlight = false});

  final String label;
  final String value;
  final bool highlight;

  @override
  Widget build(BuildContext context) {
    final palette = context.liftBig;
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 10),
        decoration: BoxDecoration(
          color: palette.cardInner,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(label, style: TextStyle(color: palette.muted, fontSize: 12, fontWeight: FontWeight.w700)),
            const SizedBox(height: 2),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(
                value,
                style: TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w900,
                  color: highlight ? palette.success : palette.foreground,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SessionRow extends StatelessWidget {
  const _SessionRow({required this.point});

  final LiftSessionPoint point;

  @override
  Widget build(BuildContext context) {
    final palette = context.liftBig;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        children: [
          Container(
            width: 8,
            height: 8,
            decoration: BoxDecoration(color: palette.primary, shape: BoxShape.circle),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              formatDisplayDate(point.dateKey),
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
          ),
          Text(
            '${_fmt(point.maxWeightLbs)} lb × ${point.maxReps}',
            style: const TextStyle(fontWeight: FontWeight.w800),
          ),
          const SizedBox(width: 10),
          Text(
            '${point.setCount} sets',
            style: TextStyle(color: palette.muted),
          ),
        ],
      ),
    );
  }
}

class _WeightChart extends StatelessWidget {
  const _WeightChart({super.key, required this.sessions});

  final List<LiftSessionPoint> sessions;

  @override
  Widget build(BuildContext context) {
    final palette = context.liftBig;
    final labels = [
      for (final point in sessions) _shortDate(point.dateKey),
    ];
    final weights = [for (final point in sessions) point.maxWeightLbs];
    final maxWeight = weights.reduce(math.max);
    final minWeight = weights.reduce(math.min);
    const leftAxis = 44.0;
    return Container(
      height: 190,
      padding: const EdgeInsets.fromLTRB(4, 12, 12, 6),
      decoration: BoxDecoration(
        color: palette.cardInner,
        borderRadius: BorderRadius.circular(14),
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final plotWidth = constraints.maxWidth - leftAxis;
          final indices = chartAxisLabelIndices(
            sessionCount: sessions.length,
            forecastCount: 0,
            pixelsPerIndex: chartPixelsPerIndex(axisWidth: plotWidth, pointCount: sessions.length),
            labelWidth: (index) => chartAxisLabelWidth(labels[index]),
          );
          return TweenAnimationBuilder<double>(
            tween: Tween(begin: 0, end: 1),
            duration: LiftBigMotion.slow,
            curve: LiftBigMotion.enter,
            builder: (context, progress, _) => CustomPaint(
              size: Size(constraints.maxWidth, constraints.maxHeight),
              painter: _ChartPainter(
                weights: weights,
                labels: labels,
                labelIndices: indices,
                minWeight: minWeight,
                maxWeight: maxWeight,
                progress: progress,
                leftAxis: leftAxis,
                line: palette.primary,
                grid: palette.border,
                text: palette.muted,
              ),
            ),
          );
        },
      ),
    );
  }
}

String _shortDate(String dateKey) {
  final date = parseDateKey(dateKey);
  return '${date.month}/${date.day}';
}

class _ChartPainter extends CustomPainter {
  _ChartPainter({
    required this.weights,
    required this.labels,
    required this.labelIndices,
    required this.minWeight,
    required this.maxWeight,
    required this.progress,
    required this.leftAxis,
    required this.line,
    required this.grid,
    required this.text,
  });

  final List<double> weights;
  final List<String> labels;
  final List<int> labelIndices;
  final double minWeight;
  final double maxWeight;
  final double progress;
  final double leftAxis;
  final Color line;
  final Color grid;
  final Color text;

  static const _bottomAxis = 20.0;

  @override
  void paint(Canvas canvas, Size size) {
    final plot = Rect.fromLTRB(leftAxis, 4, size.width, size.height - _bottomAxis);
    final range = maxWeight - minWeight;
    final low = range == 0 ? minWeight * 0.9 : minWeight - range * 0.15;
    final high = range == 0 ? maxWeight * 1.05 + 1 : maxWeight + range * 0.1;
    final span = high - low <= 0 ? 1 : high - low;

    final gridPaint = Paint()
      ..color = grid.withValues(alpha: 0.6)
      ..strokeWidth = 1;
    for (var i = 0; i <= 2; i++) {
      final y = plot.top + plot.height * i / 2;
      canvas.drawLine(Offset(plot.left, y), Offset(plot.right, y), gridPaint);
      final value = high - (high - low) * i / 2;
      _text(canvas, _fmt(value), Offset(leftAxis - 6, y), alignRight: true);
    }

    double xFor(int index) {
      if (weights.length == 1) return plot.center.dx;
      return plot.left + plot.width * (index + 0.2) / (weights.length - 1 + 0.4);
    }

    double yFor(double weight) {
      final grown = low + (weight - low) * progress;
      return plot.bottom - (grown - low) / span * plot.height;
    }

    final points = [for (var i = 0; i < weights.length; i++) Offset(xFor(i), yFor(weights[i]))];

    if (points.length > 1) {
      final path = Path()..moveTo(points.first.dx, points.first.dy);
      for (final point in points.skip(1)) {
        path.lineTo(point.dx, point.dy);
      }
      final fill = Path.from(path)
        ..lineTo(points.last.dx, plot.bottom)
        ..lineTo(points.first.dx, plot.bottom)
        ..close();
      canvas.drawPath(
        fill,
        Paint()
          ..shader = LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [line.withValues(alpha: 0.35), line.withValues(alpha: 0)],
          ).createShader(plot),
      );
      canvas.drawPath(
        path,
        Paint()
          ..color = line
          ..strokeWidth = 3
          ..style = PaintingStyle.stroke
          ..strokeJoin = StrokeJoin.round
          ..strokeCap = StrokeCap.round,
      );
    }

    final dot = Paint()..color = line;
    final hole = Paint()..color = grid;
    final best = weights.reduce(math.max);
    for (var i = 0; i < points.length; i++) {
      final isBest = weights[i] == best;
      canvas.drawCircle(points[i], isBest ? 6 : 4, dot);
      if (!isBest) canvas.drawCircle(points[i], 1.8, hole);
    }

    for (final index in labelIndices) {
      if (index >= labels.length) continue;
      _text(canvas, labels[index], Offset(xFor(index), size.height - _bottomAxis / 2), center: true);
    }
  }

  void _text(Canvas canvas, String value, Offset at, {bool alignRight = false, bool center = false}) {
    final painter = TextPainter(
      text: TextSpan(text: value, style: TextStyle(color: text, fontSize: 10, fontWeight: FontWeight.w600)),
      textDirection: TextDirection.ltr,
    )..layout();
    final dx = alignRight ? at.dx - painter.width : (center ? at.dx - painter.width / 2 : at.dx);
    painter.paint(canvas, Offset(dx, at.dy - painter.height / 2));
  }

  @override
  bool shouldRepaint(_ChartPainter old) =>
      old.progress != progress || old.weights != weights || old.line != line || old.labelIndices != labelIndices;
}

class _AchievementGrid extends StatelessWidget {
  const _AchievementGrid({required this.items, required this.onTap});

  final List<({Achievement item, bool earned})> items;
  final void Function(Achievement item, bool earned) onTap;

  @override
  Widget build(BuildContext context) {
    if (items.isEmpty) return const SizedBox.shrink();
    return LayoutBuilder(
      builder: (context, constraints) {
        const gap = 8.0;
        const tileHeight = 104.0;
        final columns = constraints.maxWidth > 420 ? 4 : 3;
        final width = (constraints.maxWidth - gap * (columns - 1)) / columns;
        return Wrap(
          spacing: gap,
          runSpacing: gap,
          children: [
            for (final entry in items)
              SizedBox(
                width: width,
                height: tileHeight,
                child: _AchievementBadge(
                  item: entry.item,
                  earned: entry.earned,
                  onTap: () => onTap(entry.item, entry.earned),
                ),
              ),
          ],
        );
      },
    );
  }
}

class _AchievementBadge extends StatelessWidget {
  const _AchievementBadge({required this.item, required this.earned, required this.onTap});

  final Achievement item;
  final bool earned;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final palette = context.liftBig;
    return Material(
      color: earned ? palette.success.withValues(alpha: 0.14) : palette.cardInner,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(color: earned ? palette.success.withValues(alpha: 0.7) : palette.border),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(8, 10, 8, 8),
          child: Column(
            children: [
              Icon(
                earned ? Icons.emoji_events : Icons.lock_outline,
                size: 26,
                color: earned ? palette.success : palette.muted,
              ),
              const SizedBox(height: 6),
              Expanded(
                child: Center(
                  child: Text(
                    item.title,
                    textAlign: TextAlign.center,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w800,
                      height: 1.2,
                      color: earned ? palette.foreground : palette.muted,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _AchievementDetail extends StatelessWidget {
  const _AchievementDetail({required this.item, required this.earned});

  final Achievement item;
  final bool earned;

  @override
  Widget build(BuildContext context) {
    final palette = context.liftBig;
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 12, 20, 28),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            earned ? Icons.emoji_events : Icons.lock_outline,
            size: 56,
            color: earned ? palette.success : palette.muted,
          ),
          const SizedBox(height: 10),
          Text(
            item.title,
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w900),
          ),
          const SizedBox(height: 6),
          Text(
            item.description,
            textAlign: TextAlign.center,
            style: TextStyle(color: palette.muted, fontSize: 16, height: 1.35),
          ),
          const SizedBox(height: 12),
          Text(
            earned ? 'Earned' : 'Not earned yet',
            style: TextStyle(
              color: earned ? palette.success : palette.muted,
              fontWeight: FontWeight.w800,
            ),
          ),
        ],
      ),
    );
  }
}
