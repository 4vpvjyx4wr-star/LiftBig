import 'package:flutter/material.dart';

import '../catalog/liftbig_catalog.dart';
import '../ids.dart';
import '../journal/journal_repository.dart';
import '../plans/custom_plans.dart';
import '../plans/workout_shuffle.dart';
import '../theme.dart';
import 'build_plan_sheet.dart';
import 'keyboard_dismiss.dart';
import 'liftbig_sheet.dart';
import 'motion.dart';
import 'plan_workout_row.dart';
import 'workout_shuffle_sheet.dart';

/// A workout session chosen for one calendar day.
class PlanAssignment {
  const PlanAssignment({required this.workout, required this.planName});

  final CatalogWorkout workout;
  final String planName;
}

/// Picks one workout from favorites, plans, shuffle, or paste.
Future<PlanAssignment?> showAssignPlanSheet(
  BuildContext context, {
  required JournalRepository journal,
}) {
  return showLiftBigSheet<PlanAssignment>(
    context,
    backgroundColor: context.liftBig.background,
    builder: (context) => AssignPlanSheet(journal: journal),
  );
}

class AssignPlanSheet extends StatefulWidget {
  const AssignPlanSheet({super.key, required this.journal});

  final JournalRepository journal;

  @override
  State<AssignPlanSheet> createState() => _AssignPlanSheetState();
}

class _AssignPlanSheetState extends State<AssignPlanSheet> {
  final _search = TextEditingController();
  LiftBigCatalog? _catalog;
  List<PremadePlan>? _plans;
  Set<String> _favoriteIds = const {};
  String? _error;
  String? _selectedPlanId;
  var _favoritesOpen = false;
  var _choosingPlan = false;
  var _shuffleOpen = false;
  var _pasteOpen = false;

  final _equipment = <String>{};
  final _focus = <String>{};
  var _includeCardio = false;
  var _includeSports = false;
  var _minutes = 45;
  final _liftSeconds = TextEditingController(text: '60');
  final _restSeconds = TextEditingController(text: '60');
  ShuffledWorkout? _shuffled;
  String? _shuffleNote;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _search.dispose();
    _liftSeconds.dispose();
    _restSeconds.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final catalog = await LiftBigCatalog.load();
      final custom = await loadCustomPlans(
        journal: widget.journal,
        catalog: catalog,
      );
      final favorites = await widget.journal.favoritePlanIds();
      final rest = await widget.journal.storedAverageRestSeconds();
      final lift = await widget.journal.storedAverageLiftSeconds();
      if (!mounted) return;
      setState(() {
        _catalog = catalog;
        _favoriteIds = favorites;
        _restSeconds.text = '$rest';
        _liftSeconds.text = '$lift';
        _plans = [
          ...catalog.plans,
          if (catalog.starterWorkouts.isNotEmpty)
            PremadePlan(
              id: 'starter-workouts',
              name: 'Starter workouts',
              purpose: 'Single sessions',
              workouts: catalog.starterWorkouts,
            ),
          ...custom.where((plan) => plan.workouts.isNotEmpty),
        ];
        _error = null;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() => _error = '$error');
    }
  }

  List<PremadePlan> _visible(String query) {
    final plans = _plans ?? const <PremadePlan>[];
    final q = query.trim().toLowerCase();
    if (q.isEmpty) {
      return plansWithFavoritesFirst(
        plans.where((plan) => plan.workouts.isNotEmpty).toList(),
        _favoriteIds,
      );
    }
    final out = <PremadePlan>[];
    for (final plan in plans) {
      final workouts = plan.workouts.where((workout) {
        if (workout.name.toLowerCase().contains(q)) return true;
        if (plan.name.toLowerCase().contains(q)) return true;
        return workout.lifts.any(
          (lift) => lift.name.toLowerCase().contains(q),
        );
      }).toList();
      if (workouts.isEmpty) continue;
      out.add(
        PremadePlan(
          id: plan.id,
          name: plan.name,
          purpose: plan.purpose,
          workouts: workouts,
        ),
      );
    }
    return plansWithFavoritesFirst(out, _favoriteIds);
  }

  List<PremadePlan> _favoritesOnly(List<PremadePlan> plans) {
    return [
      for (final plan in plans)
        if (_favoriteIds.contains(plan.id)) plan,
    ];
  }

  PremadePlan? _selected(List<PremadePlan> plans) {
    for (final plan in plans) {
      if (plan.id == _selectedPlanId) return plan;
    }
    return null;
  }

  void _selectPlan(PremadePlan plan) {
    setState(() {
      _selectedPlanId = plan.id;
      _favoritesOpen = false;
      _choosingPlan = false;
      _shuffleOpen = false;
      _pasteOpen = false;
    });
  }

  void _runShuffle() {
    final catalog = _catalog;
    if (catalog == null) return;
    final workout = buildShuffledWorkout(
      catalog.lifts,
      ShuffleRequest(
        equipment: _equipment.toList(),
        focus: _focus.toList(),
        includeCardio: _includeCardio,
        includeSports: _includeSports,
        targetMinutes: _minutes,
        secondsPerLift: int.tryParse(_liftSeconds.text) ?? 60,
        secondsPerRest: int.tryParse(_restSeconds.text) ?? 60,
      ),
    );
    setState(() {
      _shuffled = workout.lifts.isEmpty ? null : workout;
      _shuffleNote = workout.lifts.isEmpty
          ? 'No lifts match. Pick at least one kind of equipment, or loosen the focus.'
          : null;
    });
  }

  Future<void> _openPaste() async {
    final catalog = _catalog;
    if (catalog == null) return;
    final workout = await showPasteWorkoutForDaySheet(
      context,
      catalog: catalog,
      journal: widget.journal,
    );
    if (workout == null || !mounted) return;

    final planName = workout.name.trim().isEmpty ? 'Pasted plan' : workout.name.trim();
    final existing = await widget.journal.templatesJson();
    final payload = appendBuiltPlanToTemplatesJson(
      existing: existing,
      planName: planName,
      workouts: [builtWorkoutFromCatalog(workout)],
      createId: newId,
    );
    var assignedName = planName;
    if (payload != null) {
      await widget.journal.saveTemplatesJson(payload);
      assignedName = planName;
    }
    if (!mounted) return;
    Navigator.pop(
      context,
      PlanAssignment(workout: workout, planName: assignedName),
    );
  }

  @override
  Widget build(BuildContext context) {
    return KeyboardDismiss(
      fill: false,
      child: SizedBox(
        height: liftBigPreferredHeight(context, 0.9),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Padding(
              padding: EdgeInsets.fromLTRB(16, 4, 16, 4),
              child: Text(
                'Assign a Plan',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: Text(
                'Add a workout to this day from favorites, a plan, shuffle, or paste.',
                style: TextStyle(color: context.liftBig.muted, fontSize: 13),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: TextField(
                controller: _search,
                onChanged: (_) => setState(() {}),
                decoration: const InputDecoration(
                  hintText: 'Search plans or exercises.',
                  isDense: true,
                  prefixIcon: Icon(Icons.search, size: 20),
                ),
              ),
            ),
            Expanded(child: _body()),
          ],
        ),
      ),
    );
  }

  Widget _body() {
    if (_error != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text('Could not load plans.'),
              const SizedBox(height: 12),
              FilledButton(onPressed: _load, child: const Text('Try Again')),
            ],
          ),
        ),
      );
    }
    final plans = _plans;
    final catalog = _catalog;
    if (plans == null || catalog == null) {
      return const Center(child: CircularProgressIndicator());
    }
    final visible = _visible(_search.text);
    final favorites = _favoritesOnly(visible);
    final selected = _selected(visible);

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
      children: [
        _sectionBox(
          title: 'Favorite Plans',
          subtitle: favorites.isEmpty
              ? 'Star plans on the Plans tab to see them here.'
              : '${favorites.length} favorites',
          open: _favoritesOpen,
          onToggle: () => setState(() {
            _favoritesOpen = !_favoritesOpen;
            if (_favoritesOpen) {
              _choosingPlan = false;
              _shuffleOpen = false;
              _pasteOpen = false;
            }
          }),
          child: favorites.isEmpty
              ? Padding(
                  padding: const EdgeInsets.fromLTRB(14, 0, 14, 12),
                  child: Text(
                    'No favorite plans yet.',
                    style: TextStyle(color: context.liftBig.muted),
                  ),
                )
              : Column(
                  children: [
                    for (final plan in favorites)
                      ListTile(
                        dense: true,
                        leading: Icon(
                          Icons.star,
                          color: context.liftBig.primary,
                          size: 18,
                        ),
                        title: Text(plan.name),
                        subtitle: Text(
                          '${plan.workouts.length} ${plan.workouts.length == 1 ? 'workout' : 'workouts'}',
                        ),
                        trailing: plan.id == selected?.id
                            ? Icon(Icons.check, color: context.liftBig.primary)
                            : null,
                        onTap: () => _selectPlan(plan),
                      ),
                  ],
                ),
        ),
        const SizedBox(height: 10),
        _sectionBox(
          title: 'Choose a Plan',
          subtitle: selected?.name ?? 'Browse premade and custom plans',
          open: _choosingPlan,
          onToggle: () => setState(() {
            _choosingPlan = !_choosingPlan;
            if (_choosingPlan) {
              _favoritesOpen = false;
              _shuffleOpen = false;
              _pasteOpen = false;
            }
          }),
          child: visible.isEmpty
              ? Padding(
                  padding: const EdgeInsets.fromLTRB(14, 0, 14, 12),
                  child: Text(
                    'No matching plans.',
                    style: TextStyle(color: context.liftBig.muted),
                  ),
                )
              : Column(
                  children: [
                    for (final plan in visible)
                      ListTile(
                        dense: true,
                        leading: _favoriteIds.contains(plan.id)
                            ? Icon(
                                Icons.star,
                                color: context.liftBig.primary,
                                size: 18,
                              )
                            : const SizedBox(width: 18),
                        title: Text(plan.name),
                        subtitle: Text(
                          '${plan.workouts.length} ${plan.workouts.length == 1 ? 'workout' : 'workouts'}',
                        ),
                        trailing: plan.id == selected?.id
                            ? Icon(Icons.check, color: context.liftBig.primary)
                            : null,
                        onTap: () => _selectPlan(plan),
                      ),
                  ],
                ),
        ),
        if (selected != null && !_favoritesOpen && !_choosingPlan) ...[
          const SizedBox(height: 12),
          Text(
            'Adding from ${selected.name}.',
            style: TextStyle(
              color: context.liftBig.primary,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 8),
          for (var i = 0; i < selected.workouts.length; i++)
            _workoutRow(selected, selected.workouts[i], i),
        ],
        const SizedBox(height: 10),
        _sectionBox(
          title: 'Workout Shuffle',
          subtitle: 'Build a session for this day from your gear and focus',
          open: _shuffleOpen,
          onToggle: () => setState(() {
            _shuffleOpen = !_shuffleOpen;
            if (_shuffleOpen) {
              _favoritesOpen = false;
              _choosingPlan = false;
              _pasteOpen = false;
            }
          }),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
            child: WorkoutShuffleForm(
              embedded: true,
              catalog: catalog,
              equipment: _equipment,
              focus: _focus,
              includeCardio: _includeCardio,
              includeSports: _includeSports,
              minutes: _minutes,
              liftSeconds: _liftSeconds,
              restSeconds: _restSeconds,
              shuffled: _shuffled,
              shuffleNote: _shuffleNote,
              onEquipmentChanged: (type, selected) => setState(() {
                if (selected) {
                  _equipment.add(type);
                } else {
                  _equipment.remove(type);
                }
              }),
              onFocusChanged: (type, selected) => setState(() {
                if (selected) {
                  _focus.add(type);
                } else {
                  _focus.remove(type);
                }
              }),
              onIncludeCardioChanged: (value) => setState(() {
                _includeCardio = value;
                if (!value) _equipment.removeWhere(cardioGear.contains);
              }),
              onIncludeSportsChanged: (value) => setState(() {
                _includeSports = value;
                if (!value) _equipment.removeWhere(sportsGear.contains);
              }),
              onMinutesChanged: (value) => setState(() => _minutes = value),
              onShuffle: _runShuffle,
              applyLabel: 'Add to this day',
              onApply: _shuffled == null
                  ? null
                  : () {
                      Navigator.pop(
                        context,
                        PlanAssignment(
                          workout: catalogWorkoutFromShuffle(_shuffled!),
                          planName: 'Shuffled workout',
                        ),
                      );
                    },
            ),
          ),
        ),
        const SizedBox(height: 10),
        _sectionBox(
          title: 'Paste a Plan',
          subtitle: 'Paste a workout, or use the AI prompt builder',
          open: _pasteOpen,
          onToggle: () async {
            if (_pasteOpen) {
              setState(() => _pasteOpen = false);
              return;
            }
            setState(() {
              _pasteOpen = true;
              _favoritesOpen = false;
              _choosingPlan = false;
              _shuffleOpen = false;
            });
            await _openPaste();
            if (mounted) setState(() => _pasteOpen = false);
          },
          child: const SizedBox(width: double.infinity),
        ),
      ],
    );
  }

  Widget _sectionBox({
    required String title,
    required String subtitle,
    required bool open,
    required VoidCallback onToggle,
    required Widget child,
  }) {
    final colors = context.liftBig;
    return Material(
      color: colors.card,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: colors.border),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          InkWell(
            onTap: onToggle,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(14, 12, 12, 12),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          title,
                          style: const TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          subtitle,
                          style: TextStyle(
                            color: colors.muted,
                            fontSize: 12,
                            height: 1.35,
                          ),
                        ),
                      ],
                    ),
                  ),
                  AnimatedRotation(
                    turns: open ? 0.5 : 0,
                    duration: LiftBigMotion.quick,
                    child: Icon(Icons.expand_more, color: colors.primary),
                  ),
                ],
              ),
            ),
          ),
          AnimatedSize(
            duration: LiftBigMotion.quick,
            curve: LiftBigMotion.standard,
            alignment: Alignment.topCenter,
            child: open ? child : const SizedBox(width: double.infinity),
          ),
        ],
      ),
    );
  }

  Widget _workoutRow(PremadePlan plan, CatalogWorkout workout, int index) {
    return PlanWorkoutRow(
      key: ValueKey('${plan.id}:${workout.id}:$index'),
      workout: workout,
      trailing: IconButton(
        tooltip: 'Add to This Day',
        onPressed: () {
          Navigator.pop(
            context,
            PlanAssignment(workout: workout, planName: plan.name),
          );
        },
        icon: Icon(Icons.add, color: context.liftBig.primary),
      ),
    );
  }
}
