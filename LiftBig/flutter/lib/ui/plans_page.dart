import 'package:flutter/material.dart';
import '../catalog/liftbig_catalog.dart';
import '../date_key.dart';
import '../journal/journal_repository.dart';
import '../journal/set_prescription.dart';
import '../model/journal_day.dart';
import '../plans/custom_plans.dart';
import '../plans/pasted_plan.dart';
import '../plans/plan_quiz.dart';
import '../plans/plan_schedule.dart';
import '../plans/workout_shuffle.dart';
import '../theme.dart';
import 'catalog_load_state.dart';
import 'keyboard_dismiss.dart';
import 'liftbig_sheet.dart';
import 'motion.dart';
import 'plan_schedule_sheet.dart';
import 'plan_workout_row.dart';
import 'active_plan_editor_sheet.dart';
import 'build_plan_sheet.dart';
import 'section_card.dart';
import 'workout_shuffle_sheet.dart';

enum PlansIntent { none, quiz, shuffle, paste }

class PlansPage extends StatefulWidget {
  const PlansPage({
    super.key,
    required this.journal,
    this.onPlanScheduled,
    this.refreshToken = 0,
    this.initialIntent = PlansIntent.none,
    this.onIntentHandled,
  });

  final JournalRepository journal;
  final ValueChanged<String>? onPlanScheduled;
  final int refreshToken;
  final PlansIntent initialIntent;
  final VoidCallback? onIntentHandled;

  @override
  State<PlansPage> createState() => _PlansPageState();
}

class _QuizChoice {
  const _QuizChoice(this.value, this.title, this.detail);
  final Object value;
  final String title;
  final String detail;
}

class _PlansPageState extends State<PlansPage> {
  var _step = 0;
  var _answers = const QuizAnswers();
  var _showQuiz = false;
  var _quizCollapsed = false;
  var _appliedIntent = false;

  final _equipment = <String>{};
  final _focus = <String>{};
  var _includeCardio = false;
  var _includeSports = false;
  var _minutes = 45;
  final _liftSeconds = TextEditingController(text: '60');
  final _restSeconds = TextEditingController(text: '60');
  ShuffledWorkout? _shuffled;
  String? _shuffleNote;
  Future<List<PremadePlan>>? _customPlansFuture;
  final _favoritePlanIds = <String>{};
  String? _calendarPlanName;

  @override
  void initState() {
    super.initState();
    _loadShuffleDefaults();
    _loadFavorites();
    _loadCalendarPlan();
  }

  @override
  void didUpdateWidget(PlansPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.refreshToken != widget.refreshToken) _loadCalendarPlan();
    if (widget.initialIntent != PlansIntent.none &&
        widget.initialIntent != oldWidget.initialIntent) {
      _appliedIntent = false;
    }
  }

  Future<void> _loadFavorites() async {
    final ids = await widget.journal.favoritePlanIds();
    if (!mounted) return;
    setState(() {
      _favoritePlanIds
        ..clear()
        ..addAll(ids);
    });
  }

  Future<void> _setFavorite(String planId, bool favorited) async {
    final id = planId.trim();
    if (id.isEmpty) return;
    setState(() {
      if (favorited) {
        _favoritePlanIds.add(id);
      } else {
        _favoritePlanIds.remove(id);
      }
    });
    await widget.journal.saveFavoritePlanIds(_favoritePlanIds);
  }

  Future<void> _loadCalendarPlan() async {
    final slots = await widget.journal.calendarPlanSlots();
    if (!mounted) return;
    setState(() => _calendarPlanName = calendarPlanName(slots, todayKey()));
  }

  Future<void> _loadShuffleDefaults() async {
    final rest = await widget.journal.storedAverageRestSeconds();
    final lift = await widget.journal.storedAverageLiftSeconds();
    if (!mounted) return;
    setState(() {
      _restSeconds.text = '$rest';
      _liftSeconds.text = '$lift';
    });
  }

  @override
  void dispose() {
    _liftSeconds.dispose();
    _restSeconds.dispose();
    super.dispose();
  }

  Future<void> _addWorkoutToChosenDay(
    CatalogWorkout workout,
    String? planName,
  ) async {
    final picked = await showDatePicker(
      context: context,
      initialDate: DateTime.now(),
      firstDate: DateTime(2020),
      lastDate: DateTime(2100),
    );
    if (picked == null || !mounted) return;
    await _logWorkout(workout, planName, dateKey: toDateKey(picked));
  }

  Future<void> _logWorkout(
    CatalogWorkout workout,
    String? planName, {
    String? dateKey,
  }) async {
    final dayKey = dateKey ?? todayKey();
    final existing = await widget.journal.getDay(dayKey);
    if (!mounted) return;
    if (existing != null && existing.exercises.isNotEmpty) {
      final replace = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text('Add to ${formatDisplayDate(dayKey)}?'),
          content: Text(
            '${formatDisplayDate(dayKey)} already has lifts. This adds the workout onto that day.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Add'),
            ),
          ],
        ),
      );
      if (replace != true || !mounted) return;
    }
    await widget.journal.updateDayHeader(
      dayKey,
      workoutName: workout.name,
      setWorkoutName: true,
      planName: planName,
      setPlanName: planName != null && planName.isNotEmpty,
    );
    final prescribeWarmup = await widget.journal.prescribeWarmupEnabled();
    final groupIds = freshSupersetIds(workout.lifts);
    for (final lift in workout.lifts) {
      final logged = loggedPlanFromLift(lift);
      final hold = lift.holdSeconds;
      final duration = hold != null && hold > 0 ? '$hold' : null;
      await widget.journal.addExercise(
        dateKey: dayKey,
        name: lift.name,
        notes: lift.notes,
        libraryId: lift.libraryId,
        isCardio: lift.isCardio,
        isCore: lift.isCore,
        isCircuit: lift.isCircuit,
        prescribeWarmup: prescribeWarmup,
        targetReps: duration == null ? logged.targetReps : null,
        targetWeight: logged.targetWeight,
        targetTimeSeconds: duration,
        supersetGroupId: groupIds[lift.supersetGroupId],
        supersetLabel: lift.supersetLabel,
        supersetOrder: lift.supersetOrder,
        targetRestSeconds: lift.targetRestSeconds,
        sets: [
          for (var i = 0; i < logged.sets.length; i++)
            JournalSet(
              id: '',
              sortOrder: i,
              reps: logged.sets[i].reps,
              weight: logged.sets[i].weight,
              isDrop: logged.sets[i].isDrop,
              durationSeconds: duration,
            ),
        ],
      );
    }
    if (!mounted) return;
    showLiftBigNotice(
      context,
      '${workout.name} added to ${formatDisplayDate(dayKey)}.',
    );
  }

  Future<void> _schedulePlan(
    String planTitle,
    List<CatalogWorkout> workouts, {
    String? planId,
  }) async {
    if (workouts.isEmpty) return;
    final schedule = await showPlanScheduleStartDateSheet(
      context,
      planTitle: planTitle,
      workoutCount: workouts.length,
    );
    if (!mounted || schedule == null) return;

    final daysWritten = await applyPlanScheduleToJournal(
      journal: widget.journal,
      startDateKey: schedule.startDateKey,
      endDateKey: schedule.endDateKey,
      planName: planTitle,
      workouts: workouts,
      preferredLiftWeekdays: schedule.preferredLiftWeekdays,
      preferredRestWeekdays: schedule.preferredRestWeekdays,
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
    if (!mounted || daysWritten == null) return;
    if (daysWritten == 0) {
      showLiftBigNotice(context, 'Nothing was scheduled.');
      return;
    }
    await widget.journal.saveActivePlanSchedule(
      ActivePlanSchedule(
        planName: planTitle,
        planId: planId,
        startDateKey: schedule.startDateKey,
        endDateKey: schedule.endDateKey,
        preferredLiftWeekdays: schedule.preferredLiftWeekdays,
        preferredRestWeekdays: schedule.preferredRestWeekdays,
      ),
    );
    showLiftBigNotice(
      context,
      '$planTitle added to $daysWritten ${daysWritten == 1 ? 'day' : 'days'} on your calendar.',
    );
    widget.onPlanScheduled?.call(schedule.startDateKey);
    await _loadCalendarPlan();
  }

  Future<void> _openActivePlanEditor(
    LiftBigCatalog catalog,
    List<PremadePlan> customPlans,
  ) async {
    final name = _calendarPlanName?.trim();
    if (name == null || name.isEmpty) {
      await _pickAndScheduleFromPage(catalog, customPlans);
      return;
    }
    final stored = await widget.journal.loadActivePlanSchedule();
    PremadePlan? plan;
    final planId = stored?.planId?.trim();
    if (planId != null && planId.isNotEmpty) {
      for (final candidate in [...customPlans, ...catalog.plans]) {
        if (candidate.id == planId && candidate.workouts.isNotEmpty) {
          plan = candidate;
          break;
        }
      }
    }
    if (plan == null) {
      for (final candidate in [...customPlans, ...catalog.plans]) {
        if (candidate.name == name && candidate.workouts.isNotEmpty) {
          plan = candidate;
          break;
        }
      }
    }
    if (plan == null) {
      final days = await widget.journal.allDays();
      plan = premadePlanFromJournalDays(
        planName: name,
        days: days,
        planId: planId,
      );
    }
    if (plan == null) {
      showLiftBigNotice(
        context,
        'This plan is on your calendar, but its workouts are not saved. Change plan to schedule one you can edit.',
      );
      return;
    }
    final saved = await showActivePlanEditorSheet(
      context,
      journal: widget.journal,
      catalog: catalog,
      plan: plan,
      customPlans: customPlans,
      initialSchedule: stored?.planName == plan.name
          ? stored
          : ActivePlanSchedule(planName: plan.name, planId: plan.id),
    );
    if (!mounted || saved != true) return;
    setState(() {
      _customPlansFuture = loadCustomPlans(
        journal: widget.journal,
        catalog: catalog,
      );
    });
    await _loadCalendarPlan();
  }

  Future<void> _pickAndScheduleFromPage(
    LiftBigCatalog catalog,
    List<PremadePlan> customPlans,
  ) async {
    final plans = plansWithFavoritesFirst([
      ...catalog.plans,
      ...customPlans.where((plan) => plan.workouts.isNotEmpty),
    ], _favoritePlanIds);
    final picked = await showLiftBigSheet<PremadePlan>(
      context,
      backgroundColor: context.liftBig.background,
      builder: (context) => ListView(
        children: [
          const Padding(
            padding: EdgeInsets.fromLTRB(16, 8, 16, 4),
            child: Text(
              'Choose a Current Plan',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
            ),
          ),
          for (final plan in plans)
            ListTile(
              title: Text(plan.name),
              subtitle: Text('${plan.workouts.length} workouts.'),
              onTap: () => Navigator.of(context).pop(plan),
            ),
        ],
      ),
    );
    if (picked == null) return;
    await _schedulePlan(picked.name, picked.workouts, planId: picked.id);
  }

  void _shuffle(LiftBigCatalog catalog) {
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

  Future<void> _openBuildPlanSheet(LiftBigCatalog catalog) async {
    final saved = await showBuildPlanSheet(
      context,
      catalog: catalog,
      journal: widget.journal,
    );
    if (!mounted || saved != true) return;
    setState(() {
      _customPlansFuture = loadCustomPlans(
        journal: widget.journal,
        catalog: catalog,
      );
    });
    showLiftBigNotice(context, 'Plan saved under Custom Plans.');
  }

  Future<void> _editCustomPlan(LiftBigCatalog catalog, PremadePlan plan) async {
    if (plan.workouts.isEmpty || plan.id.startsWith('journal:')) {
      showLiftBigNotice(
        context,
        'This name is on your calendar, and the workouts were not saved as a plan.',
      );
      return;
    }
    final saved = await showBuildPlanSheet(
      context,
      catalog: catalog,
      journal: widget.journal,
      initial: customPlanAsParsed(plan, catalog.lifts),
      replacePlanId: plan.id,
    );
    if (!mounted || saved != true) return;
    setState(() {
      _customPlansFuture = loadCustomPlans(
        journal: widget.journal,
        catalog: catalog,
      );
    });
    showLiftBigNotice(context, 'Plan updated.');
  }

  void _applyIntent(LiftBigCatalog catalog) {
    if (_appliedIntent || widget.initialIntent == PlansIntent.none) return;
    _appliedIntent = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      switch (widget.initialIntent) {
        case PlansIntent.quiz:
          setState(() {
            _showQuiz = true;
            _step = 0;
            _answers = const QuizAnswers();
          });
        case PlansIntent.shuffle:
          _openShuffleSheet(catalog);
        case PlansIntent.paste:
          _openPastePlanSheet(catalog);
        case PlansIntent.none:
          break;
      }
      widget.onIntentHandled?.call();
    });
  }

  Future<void> _openPastePlanSheet(LiftBigCatalog catalog) async {
    final saved = await showPastePlanSheet(
      context,
      catalog: catalog,
      journal: widget.journal,
    );
    if (!mounted || saved != true) return;
    setState(() {
      _customPlansFuture = loadCustomPlans(
        journal: widget.journal,
        catalog: catalog,
      );
    });
    showLiftBigNotice(context, 'Plan saved under Custom Plans.');
  }

  void _openShuffleSheet(LiftBigCatalog catalog) {
    showWorkoutShuffleSheet(
      context,
      catalog: catalog,
      equipment: () => _equipment,
      focus: () => _focus,
      includeCardio: () => _includeCardio,
      includeSports: () => _includeSports,
      minutes: () => _minutes,
      liftSeconds: _liftSeconds,
      restSeconds: _restSeconds,
      shuffled: () => _shuffled,
      shuffleNote: () => _shuffleNote,
      onEquipmentChanged: (equipment, selected) => setState(() {
        if (selected) {
          _equipment.add(equipment);
        } else {
          _equipment.remove(equipment);
        }
      }),
      onFocusChanged: (focus, selected) => setState(() {
        if (selected) {
          _focus.add(focus);
        } else {
          _focus.remove(focus);
        }
      }),
      onIncludeCardioChanged: (value) => setState(() {
        _includeCardio = value;
        if (!value) {
          _equipment.removeWhere(cardioGear.contains);
        }
      }),
      onIncludeSportsChanged: (value) => setState(() {
        _includeSports = value;
        if (!value) {
          _equipment.removeWhere(sportsGear.contains);
        }
      }),
      onMinutesChanged: (value) => setState(() => _minutes = value),
      onShuffle: () => _shuffle(catalog),
      onLogWorkout: _logWorkout,
    );
  }

  @override
  Widget build(BuildContext context) {
    return KeyboardDismiss(
      child: CatalogLoadScope(
      builder: (context, catalog) {
        _applyIntent(catalog);
        _customPlansFuture ??= loadCustomPlans(
          journal: widget.journal,
          catalog: catalog,
        );
        return FutureBuilder<List<PremadePlan>>(
          future: _customPlansFuture,
          builder: (context, snapshot) {
            final customPlans = snapshot.data ?? const <PremadePlan>[];
            return _PlansBody(
              catalog: catalog,
              customPlans: customPlans,
              step: _step,
              answers: _answers,
              showQuiz: _showQuiz,
              quizCollapsed: _quizCollapsed,
              onToggleQuizCollapsed: () => setState(() => _quizCollapsed = !_quizCollapsed),
              onStartQuiz: () => setState(() {
                _showQuiz = true;
                _quizCollapsed = false;
                _step = 0;
                _answers = const QuizAnswers();
              }),
              onQuizBack: () {
                if (_step == 0) {
                  setState(() => _showQuiz = false);
                } else {
                  setState(() => _step -= 1);
                }
              },
              onQuizChoose: (answers, done) {
                setState(() {
                  _answers = answers;
                  if (done) {
                    _step = quizStepCount;
                  } else {
                    _step += 1;
                  }
                });
              },
              onQuizRestart: () => setState(() {
                _step = 0;
                _answers = const QuizAnswers();
              }),
              onLogWorkout: _logWorkout,
              onAddToDay: _addWorkoutToChosenDay,
              onSchedulePlan: _schedulePlan,
              onOpenShuffle: () => _openShuffleSheet(catalog),
              onBuildPlan: () => _openBuildPlanSheet(catalog),
              onPastePlan: () => _openPastePlanSheet(catalog),
              onEditCustomPlan: (plan) => _editCustomPlan(catalog, plan),
              onOpenActivePlan: () => _openActivePlanEditor(catalog, customPlans),
              favoritePlanIds: _favoritePlanIds,
              onFavoriteChanged: _setFavorite,
              calendarPlanName: _calendarPlanName,
            );
          },
        );
      },
      ),
    );
  }
}

enum _PlanCategory { premade, favorites, community, custom }

class _PlansBody extends StatefulWidget {
  const _PlansBody({
    required this.catalog,
    required this.customPlans,
    required this.step,
    required this.answers,
    required this.showQuiz,
    required this.quizCollapsed,
    required this.onToggleQuizCollapsed,
    required this.onStartQuiz,
    required this.onQuizBack,
    required this.onQuizChoose,
    required this.onQuizRestart,
    required this.onLogWorkout,
    required this.onAddToDay,
    required this.onSchedulePlan,
    required this.onOpenShuffle,
    required this.onBuildPlan,
    required this.onPastePlan,
    required this.onEditCustomPlan,
    required this.onOpenActivePlan,
    required this.favoritePlanIds,
    required this.onFavoriteChanged,
    required this.calendarPlanName,
  });

  final LiftBigCatalog catalog;
  final List<PremadePlan> customPlans;
  final int step;
  final QuizAnswers answers;
  final bool showQuiz;
  final bool quizCollapsed;
  final VoidCallback onToggleQuizCollapsed;
  final VoidCallback onStartQuiz;
  final VoidCallback onQuizBack;
  final void Function(QuizAnswers answers, bool done) onQuizChoose;
  final VoidCallback onQuizRestart;
  final Future<void> Function(CatalogWorkout workout, String? planName) onLogWorkout;
  final Future<void> Function(CatalogWorkout workout, String? planName) onAddToDay;
  final Future<void> Function(String planTitle, List<CatalogWorkout> workouts)
      onSchedulePlan;
  final VoidCallback onOpenShuffle;
  final VoidCallback onBuildPlan;
  final VoidCallback onPastePlan;
  final ValueChanged<PremadePlan> onEditCustomPlan;
  final VoidCallback onOpenActivePlan;
  final Set<String> favoritePlanIds;
  final Future<void> Function(String planId, bool favorited) onFavoriteChanged;
  final String? calendarPlanName;

  @override
  State<_PlansBody> createState() => _PlansBodyState();
}

class _PlansBodyState extends State<_PlansBody> {
  _PlanCategory? _selected;

  List<PremadePlan> get _premadePlans => [
        ...widget.catalog.plans,
        if (widget.catalog.starterWorkouts.isNotEmpty)
          PremadePlan(
            id: 'starter-workouts',
            name: 'Starter workouts',
            purpose: 'Single sessions that are not part of a multi-day plan.',
            workouts: widget.catalog.starterWorkouts,
          ),
      ];

  List<PremadePlan> get _favoritePlans {
    final byId = <String, PremadePlan>{
      for (final plan in [..._premadePlans, ...widget.customPlans]) plan.id: plan,
    };
    return [
      for (final id in widget.favoritePlanIds)
        if (byId[id] case final plan?) plan,
    ];
  }

  Future<void> _openCurrentPlanSheet(BuildContext context) async {
    final action = await showLiftBigSheet<_CurrentPlanAction>(
      context,
      backgroundColor: context.liftBig.background,
      builder: (context) {
        final colors = context.liftBig;
        return ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
          children: [
            const Text(
              'Current Plan',
              style: TextStyle(fontSize: 22, fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 4),
            Text(
              widget.calendarPlanName?.trim().isNotEmpty == true
                  ? widget.calendarPlanName!
                  : 'No current plan.',
              style: TextStyle(
                color: colors.muted,
                fontWeight: FontWeight.w600,
                height: 1.35,
              ),
            ),
            const SizedBox(height: 16),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: Icon(Icons.view_week_outlined, color: colors.primary),
              title: const Text(
                'View & edit schedule',
                style: TextStyle(fontWeight: FontWeight.w700),
              ),
              subtitle: Text(
                'See days and lifts, add rest days, and set lift/rest weekdays.',
                style: TextStyle(color: colors.muted),
              ),
              onTap: () => Navigator.of(context).pop(
                const _CurrentPlanAction.editSchedule(),
              ),
            ),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: Icon(Icons.swap_horiz_rounded, color: colors.primary),
              title: const Text(
                'Change plan',
                style: TextStyle(fontWeight: FontWeight.w700),
              ),
              subtitle: Text(
                'Schedule a different plan onto your calendar.',
                style: TextStyle(color: colors.muted),
              ),
              onTap: () => Navigator.of(context).pop(
                const _CurrentPlanAction.change(),
              ),
            ),
          ],
        );
      },
    );
    if (action == null) return;
    if (action.openSchedule) {
      widget.onOpenActivePlan();
      return;
    }
    if (!context.mounted) return;
    await _pickAndSchedulePlan(context);
  }

  Future<void> _pickAndSchedulePlan(BuildContext context) async {
    final plans = plansWithFavoritesFirst([
      ..._premadePlans,
      ...widget.customPlans.where((plan) => plan.workouts.isNotEmpty),
    ], widget.favoritePlanIds);
    final picked = await showLiftBigSheet<PremadePlan>(
      context,
      backgroundColor: context.liftBig.background,
      builder: (context) => ListView(
        children: [
          const Padding(
            padding: EdgeInsets.fromLTRB(16, 8, 16, 4),
            child: Text(
              'Change Current Plan',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: Text(
              'Scheduling a plan writes it onto your calendar.',
              style: TextStyle(color: context.liftBig.muted, height: 1.35),
            ),
          ),
          for (final plan in plans)
            ListTile(
              title: Text(plan.name),
              subtitle: Text('${plan.workouts.length} workouts.'),
              onTap: () => Navigator.of(context).pop(plan),
            ),
        ],
      ),
    );
    if (picked == null) return;
    await widget.onSchedulePlan(picked.name, picked.workouts);
  }

  void _selectCategory(_PlanCategory category) {
    setState(() {
      _selected = _selected == category ? null : category;
    });
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.liftBig;
    final selected = _selected;
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
      children: [
        _CurrentPlanHeader(
          planName: widget.calendarPlanName,
          onTap: () => _openCurrentPlanSheet(context),
        ),
        const SizedBox(height: 6),
        Column(
          children: [
            Row(
              children: [
                Expanded(
                  child: _PlanCategoryTile(
                    title: 'Premade',
                    count: _premadePlans.length,
                    icon: Icons.auto_stories_outlined,
                    selected: selected == _PlanCategory.premade,
                    onTap: () => _selectCategory(_PlanCategory.premade),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _PlanCategoryTile(
                    title: 'Favorites',
                    count: _favoritePlans.length,
                    icon: Icons.star_outline,
                    selected: selected == _PlanCategory.favorites,
                    onTap: () => _selectCategory(_PlanCategory.favorites),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: _PlanCategoryTile(
                    title: 'Community',
                    count: 0,
                    icon: Icons.groups_outlined,
                    selected: selected == _PlanCategory.community,
                    onTap: () => _selectCategory(_PlanCategory.community),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _PlanCategoryTile(
                    title: 'Custom',
                    count: widget.customPlans.length,
                    icon: Icons.edit_note_outlined,
                    selected: selected == _PlanCategory.custom,
                    onTap: () => _selectCategory(_PlanCategory.custom),
                  ),
                ),
              ],
            ),
          ],
        ),
        if (selected != null) ...[
          const SizedBox(height: 8),
          _SearchablePlanSection(
            title: switch (selected) {
              _PlanCategory.premade => 'Premade Plans',
              _PlanCategory.favorites => 'Favorited Plans',
              _PlanCategory.community => 'Community Plans',
              _PlanCategory.custom => 'Custom Plans',
            },
            catalog: widget.catalog,
            plans: switch (selected) {
              _PlanCategory.premade => _premadePlans,
              _PlanCategory.favorites => _favoritePlans,
              _PlanCategory.community => const [],
              _PlanCategory.custom => widget.customPlans,
            },
            onLog: widget.onAddToDay,
            favoritePlanIds: widget.favoritePlanIds,
            onFavoriteChanged: widget.onFavoriteChanged,
            initiallyExpanded: true,
            showCreateButton: selected == _PlanCategory.custom ||
                selected == _PlanCategory.favorites,
            onCreatePlan: widget.onBuildPlan,
            onEditPlan: selected == _PlanCategory.custom ||
                    selected == _PlanCategory.favorites
                ? widget.onEditCustomPlan
                : null,
            canEditPlan: (plan) =>
                widget.customPlans.any((custom) => custom.id == plan.id),
            header: selected == _PlanCategory.community
                ? Padding(
                    padding: const EdgeInsets.fromLTRB(0, 0, 0, 12),
                    child: Text(
                      'Sharing plans with other people is not available yet. There is no upload, account, or feed.',
                      style: TextStyle(color: colors.muted, height: 1.35),
                    ),
                  )
                : null,
            emptyMessage: switch (selected) {
              _PlanCategory.favorites => 'Star a plan to see it here.',
              _PlanCategory.custom => 'You have not created a plan yet.',
              _PlanCategory.community => null,
              _PlanCategory.premade => null,
            },
          ),
        ],
        const SizedBox(height: 10),
        if (!widget.showQuiz)
          FilledButton(
            onPressed: widget.onStartQuiz,
            style: FilledButton.styleFrom(
              minimumSize: const Size.fromHeight(48),
              textStyle: const TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w800,
              ),
            ),
            child: const Text('Get a recommendation'),
          )
        else
          LiftBigSectionCard(
            dense: true,
            title: 'Recommendation quiz',
            trailing: IconButton(
              tooltip: widget.quizCollapsed ? 'Expand quiz' : 'Collapse quiz',
              onPressed: widget.onToggleQuizCollapsed,
              icon: AnimatedRotation(
                turns: widget.quizCollapsed ? 0 : 0.5,
                duration: LiftBigMotion.medium,
                curve: LiftBigMotion.standard,
                child: Icon(Icons.expand_more, color: colors.primary),
              ),
            ),
            children: [
              if (widget.quizCollapsed)
                OutlinedButton.icon(
                  onPressed: widget.onToggleQuizCollapsed,
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size.fromHeight(48),
                    foregroundColor: colors.primary,
                    side: BorderSide(color: colors.border),
                    textStyle: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  icon: const Icon(Icons.play_arrow_rounded),
                  label: Text(
                    widget.step >= quizStepCount
                        ? 'See your recommendations'
                        : 'Step ${widget.step + 1} of $quizStepCount · Resume',
                  ),
                )
              else
                _Quiz(
                  step: widget.step,
                  answers: widget.answers,
                  catalog: widget.catalog.quiz,
                  onBack: widget.onQuizBack,
                  onChoose: widget.onQuizChoose,
                  onRestart: widget.onQuizRestart,
                  workoutsFor: (ids) => augmentForFocus(
                    [
                      for (final id in ids)
                        if (widget.catalog.workoutById(id) != null)
                          widget.catalog.workoutById(id)!,
                    ],
                    widget.answers.focus,
                    widget.catalog.lifts,
                  ),
                  onLog: widget.onLogWorkout,
                  onSchedulePlan: widget.onSchedulePlan,
                ),
            ],
          ),
        const SizedBox(height: 10),
        FilledButton.icon(
          onPressed: widget.onOpenShuffle,
          style: FilledButton.styleFrom(
            minimumSize: const Size.fromHeight(48),
            textStyle: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
          ),
          icon: const Icon(Icons.shuffle),
          label: const Text('Workout Shuffle'),
        ),
        const SizedBox(height: 10),
        OutlinedButton.icon(
          onPressed: widget.onBuildPlan,
          style: OutlinedButton.styleFrom(
            minimumSize: const Size.fromHeight(48),
            foregroundColor: colors.primary,
            side: BorderSide(color: colors.border),
            backgroundColor: colors.card,
            textStyle: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
          ),
          icon: const Icon(Icons.edit),
          label: const Text('Build Your Own Plan'),
        ),
        const SizedBox(height: 10),
        OutlinedButton.icon(
          onPressed: widget.onPastePlan,
          style: OutlinedButton.styleFrom(
            minimumSize: const Size.fromHeight(48),
            foregroundColor: colors.primary,
            side: BorderSide(color: colors.border),
            backgroundColor: colors.card,
            textStyle: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
          ),
          icon: const Icon(Icons.content_paste),
          label: const Text('Paste a plan'),
        ),
      ],
    );
  }
}

class _PlanCategoryTile extends StatelessWidget {
  const _PlanCategoryTile({
    required this.title,
    required this.count,
    required this.icon,
    required this.selected,
    required this.onTap,
  });

  final String title;
  final int count;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.liftBig;
    return Material(
      color: selected ? colors.primary.withValues(alpha: 0.16) : colors.card,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: Ink(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: selected ? colors.primary : colors.border,
              width: selected ? 1.5 : 1,
            ),
          ),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
            child: Row(
              children: [
                Icon(icon, color: colors.primary, size: 20),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(
                        title,
                        style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      Text(
                        '$count',
                        style: TextStyle(
                          color: colors.muted,
                          fontWeight: FontWeight.w600,
                          fontSize: 11,
                        ),
                      ),
                    ],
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

class _CurrentPlanAction {
  const _CurrentPlanAction.change() : openSchedule = false;
  const _CurrentPlanAction.editSchedule() : openSchedule = true;

  final bool openSchedule;
}

class _CurrentPlanHeader extends StatelessWidget {
  const _CurrentPlanHeader({required this.planName, required this.onTap});

  final String? planName;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.liftBig;
    final name = planName?.trim();
    final showing =
        name == null || name.isEmpty ? 'No current plan.' : name;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: onTap,
        child: Ink(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: colors.primary.withValues(alpha: 0.5)),
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                colors.primary.withValues(alpha: 0.22),
                colors.card,
              ],
            ),
          ),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Current Plan',
                  style: TextStyle(
                    color: colors.muted,
                    fontWeight: FontWeight.w700,
                    fontSize: 11,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  showing,
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w900,
                    height: 1.1,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'Tap to view, schedule, or change',
                  style: TextStyle(
                    color: colors.primary,
                    fontWeight: FontWeight.w700,
                    fontSize: 12,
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

class _PlanTile extends StatelessWidget {
  const _PlanTile({
    required this.plan,
    required this.onLog,
    required this.favorited,
    required this.onFavoriteChanged,
    this.onEdit,
  });

  final PremadePlan plan;
  final Future<void> Function(CatalogWorkout workout, String? planName) onLog;
  final bool favorited;
  final Future<void> Function(String planId, bool favorited) onFavoriteChanged;
  final VoidCallback? onEdit;

  @override
  Widget build(BuildContext context) {
    final colors = context.liftBig;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: colors.cardInner,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: colors.border),
        ),
        child: Theme(
          data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
          child: ExpansionTile(
            tilePadding: const EdgeInsets.symmetric(horizontal: 8),
            childrenPadding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
            leading: IconButton(
              tooltip: favorited ? 'Remove Favorite' : 'Favorite Plan',
              visualDensity: VisualDensity.compact,
              padding: EdgeInsets.zero,
              constraints: const BoxConstraints(minWidth: 40, minHeight: 40),
              onPressed: () {
                onFavoriteChanged(plan.id, !favorited);
              },
              icon: Icon(
                favorited ? Icons.star : Icons.star_border,
                color: favorited ? colors.primary : colors.foreground,
              ),
            ),
            title: Row(
              children: [
                Expanded(
                  child: Text(
                    plan.name,
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                ),
                if (onEdit != null)
                  IconButton(
                    tooltip: 'Edit Plan',
                    visualDensity: VisualDensity.compact,
                    onPressed: onEdit,
                    icon: Icon(Icons.edit_outlined, color: colors.primary),
                  ),
              ],
            ),
            subtitle: Text(
              '${plan.workouts.length} workouts'
              '${plan.purpose.isEmpty ? '' : ' · ${plan.purpose}'}',
              style: TextStyle(color: colors.muted, height: 1.35),
            ),
            children: [
              for (var i = 0; i < plan.workouts.length; i++)
                PlanWorkoutRow(
                  key: ValueKey('${plan.workouts[i].id}:$i'),
                  workout: plan.workouts[i],
                  trailing: IconButton(
                    tooltip: 'Add to a day',
                    onPressed: () => onLog(plan.workouts[i], plan.name),
                    icon: const Icon(Icons.add),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Quiz extends StatelessWidget {
  const _Quiz({
    required this.step,
    required this.answers,
    required this.catalog,
    required this.onBack,
    required this.onChoose,
    required this.onRestart,
    required this.workoutsFor,
    required this.onLog,
    required this.onSchedulePlan,
  });

  final int step;
  final QuizAnswers answers;
  final List<QuizEntry> catalog;
  final VoidCallback onBack;
  final void Function(QuizAnswers answers, bool done) onChoose;
  final VoidCallback onRestart;
  final List<CatalogWorkout> Function(List<String> ids) workoutsFor;
  final Future<void> Function(CatalogWorkout workout, String? planName) onLog;
  final Future<void> Function(String planTitle, List<CatalogWorkout> workouts)
      onSchedulePlan;

  @override
  Widget build(BuildContext context) {
    final results = step >= quizStepCount;
    final matches = results ? recommendPlans(catalog, answers) : const <PlanMatch>[];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            OutlinedButton.icon(
              onPressed: onBack,
              style: OutlinedButton.styleFrom(
                foregroundColor: context.liftBig.foreground,
                side: BorderSide(color: context.liftBig.border, width: 1.5),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              ),
              icon: const Icon(Icons.arrow_back, size: 18),
              label: const Text('Back', style: TextStyle(fontWeight: FontWeight.w800)),
            ),
            const Spacer(),
            Text(
              results ? 'Your Recommendations' : 'Step ${step + 1} of $quizStepCount',
              style: TextStyle(
                color: context.liftBig.muted,
                fontSize: 16,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
        if (!results) ...[
          const SizedBox(height: 4),
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: TweenAnimationBuilder<double>(
              tween: Tween(end: (step + 1) / quizStepCount),
              duration: LiftBigMotion.medium,
              curve: LiftBigMotion.standard,
              builder: (context, value, _) => LinearProgressIndicator(
                value: value,
                minHeight: 6,
                color: context.liftBig.primary,
                backgroundColor: context.liftBig.cardInner,
              ),
            ),
          ),
          const SizedBox(height: 14),
          Text(
            _titles[step],
            style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w800, height: 1.2),
          ),
          const SizedBox(height: 8),
          Text(
            _helpers[step],
            style: TextStyle(color: context.liftBig.muted, fontSize: 16, height: 1.35),
          ),
          const SizedBox(height: 14),
          if (step == _focusStep)
            _FocusPicker(
              selected: answers.focus,
              onDone: (focus) => onChoose(answers.copyWith(focus: focus), false),
            )
          else
          for (final choice in _choices[step])
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: OutlinedButton(
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size.fromHeight(76),
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                  alignment: Alignment.centerLeft,
                ),
                onPressed: () => onChoose(
                  _apply(answers, step, choice.value),
                  step == quizStepCount - 1,
                ),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        choice.title,
                        style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        choice.detail,
                        style: TextStyle(
                          color: context.liftBig.muted,
                          fontSize: 15,
                          height: 1.3,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
        ] else ...[
          Text(
            quizHeadline(answers),
            style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700, height: 1.3),
          ),
          const SizedBox(height: 16),
          for (final match in matches) ...[
            _QuizResultCard(
              match: match,
              answers: answers,
              workouts: workoutsFor(match.entry.workoutIds),
              onLog: onLog,
              onSchedulePlan: onSchedulePlan,
            ),
            const SizedBox(height: 16),
          ],
          OutlinedButton(onPressed: onRestart, child: const Text('Start Over')),
        ],
      ],
    );
  }
}

QuizAnswers _apply(QuizAnswers answers, int step, Object value) {
  return switch (step) {
    0 => answers.copyWith(experience: value as String),
    1 => answers.copyWith(goal: value as String),
    2 => answers.copyWith(daysPerWeek: value as int),
    3 => answers.copyWith(duration: value as String),
    4 => answers.copyWith(equipment: value as String),
    _ => answers.copyWith(style: value as String),
  };
}

const quizStepCount = 7;
const _focusStep = 5;

const _titles = [
  'How experienced are you?',
  "What's your main goal?",
  'How many days can you train?',
  'How long are your sessions?',
  'What equipment do you have?',
  'Anything to emphasize?',
  'What kind of workouts do you like?',
];

const _helpers = [
  'This keeps the plan from being too hard or too easy.',
  'We use this to pick the kind of work in the plan.',
  'We look for a plan close to the days you can show up.',
  'We look for sessions that fit the time you have.',
  'We only suggest plans you can actually do with this setup.',
  'Pick any that matter to you. We add a few extra exercises for them.',
  'Pick what sounds good. Not sure is fine.',
];

const _choices = <List<_QuizChoice>>[
  [
    _QuizChoice('beginner', 'Beginner', 'New to lifting, or coming back after a long break.'),
    _QuizChoice('intermediate', 'Intermediate', 'You train most weeks and know the basic lifts.'),
    _QuizChoice('experienced', 'Experienced', 'You have trained for years and want a harder plan.'),
    _QuizChoice('liftaholic', 'Liftaholic', 'You train most days and want a lot of work.'),
  ],
  [
    _QuizChoice('strength', 'Get Stronger', 'Add weight to the big lifts.'),
    _QuizChoice('size', 'Build Muscle', 'Grow the muscles you can see.'),
    _QuizChoice('weightLoss', 'Lose Weight', 'Burn more while keeping the muscle you have.'),
    _QuizChoice('powerlifting', 'Powerlifting', 'Peak your squat, bench, and deadlift.'),
    _QuizChoice('liftBig', 'Just Train Hard', 'A lot of work for your whole body.'),
  ],
  [
    _QuizChoice(2, '2 Days', 'Two workouts a week. Good when life is full.'),
    _QuizChoice(3, '3 Days', 'Three workouts. A solid start for most people.'),
    _QuizChoice(4, '4 Days', 'Four workouts. Room to split upper and lower body.'),
    _QuizChoice(5, '5 Days', 'Five workouts. You can train most weekdays.'),
    _QuizChoice(6, '6 Days', 'Six workouts. You recover well and like the gym.'),
    _QuizChoice(7, '7 Days', 'Every day. Only if you already train this much.'),
  ],
  [
    _QuizChoice('quick', 'About 30 minutes', 'In and out. Short sessions.'),
    _QuizChoice('standard', 'About an hour', 'A normal gym visit.'),
    _QuizChoice('long', 'More than an hour', 'Extra exercises after the main lifts.'),
  ],
  [
    _QuizChoice(
      'apartmentGym',
      'Apartment Gym',
      'A small building gym with dumbbells, cables, and a few machines, and usually no squat rack or heavy barbells.',
    ),
    _QuizChoice(
      'commercialGym',
      'Commercial Gym',
      'A large gym with barbells, dumbbells, cables, and machines, including big-box and club gyms.',
    ),
    _QuizChoice('homeGym', 'Home Gym', 'You have a barbell and a rack at home.'),
    _QuizChoice('dumbbellsOnly', 'Dumbbells Only', 'You train with dumbbells and no barbell.'),
    _QuizChoice('minimalEquipment', 'Minimal Equipment', 'Bodyweight, and maybe a band.'),
  ],
  // The focus step uses _FocusPicker instead of single choices.
  [],
  [
    _QuizChoice('balanced', 'Not sure — pick for me', 'We will choose a balanced mix.'),
    _QuizChoice('balanced', 'Balanced', 'A mix of big lifts and smaller exercises.'),
    _QuizChoice('compound', 'Big Lifts', 'Mostly squat, bench, deadlift, and similar lifts.'),
    _QuizChoice('bodybuilding', 'Bodybuilding', 'More exercises for each muscle.'),
    _QuizChoice('minimalist', 'Keep It Simple', 'Fewer exercises, done well.'),
    _QuizChoice('supersets', 'Fast Pace', 'Pair exercises and keep moving.'),
    _QuizChoice('machines', 'Machines', 'Guided machines that are easier on your joints.'),
    _QuizChoice('aesthetic', 'Look and Proportions', 'Extra work for shoulders, back, and how you look.'),
    _QuizChoice('athletic', 'Athletic', 'Power, conditioning, and movement.'),
  ],
];

class _FocusPicker extends StatefulWidget {
  const _FocusPicker({required this.selected, required this.onDone});

  final Set<String> selected;
  final ValueChanged<Set<String>> onDone;

  @override
  State<_FocusPicker> createState() => _FocusPickerState();
}

class _FocusPickerState extends State<_FocusPicker> {
  late final Set<String> _picked = {...widget.selected};

  @override
  Widget build(BuildContext context) {
    final palette = context.liftBig;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final entry in quizFocusLabels.entries)
              FilterChip(
                label: Text(entry.value),
                selected: _picked.contains(entry.key),
                showCheckmark: true,
                labelStyle: TextStyle(
                  fontWeight: FontWeight.w800,
                  color: _picked.contains(entry.key) ? palette.onPrimary : palette.foreground,
                ),
                checkmarkColor: palette.onPrimary,
                selectedColor: palette.primary,
                backgroundColor: palette.cardInner,
                side: BorderSide(
                  color: _picked.contains(entry.key) ? palette.primary : palette.border,
                ),
                onSelected: (on) {
                  liftBigSelectionHaptic();
                  setState(() => on ? _picked.add(entry.key) : _picked.remove(entry.key));
                },
              ),
          ],
        ),
        const SizedBox(height: 18),
        FilledButton(
          onPressed: _picked.isEmpty ? null : () => widget.onDone({..._picked}),
          style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
          child: Text(
            _picked.isEmpty ? 'Pick one or more' : 'Continue with ${_picked.length}',
            style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
          ),
        ),
        const SizedBox(height: 8),
        TextButton(
          onPressed: () => widget.onDone(const {}),
          child: const Text('No preference', style: TextStyle(fontWeight: FontWeight.w700)),
        ),
      ],
    );
  }
}

class _QuizResultCard extends StatelessWidget {
  const _QuizResultCard({
    required this.match,
    required this.answers,
    required this.workouts,
    required this.onLog,
    required this.onSchedulePlan,
  });

  final PlanMatch match;
  final QuizAnswers answers;
  final List<CatalogWorkout> workouts;
  final Future<void> Function(CatalogWorkout workout, String? planName) onLog;
  final Future<void> Function(String planTitle, List<CatalogWorkout> workouts) onSchedulePlan;

  @override
  Widget build(BuildContext context) {
    final entry = match.entry;
    final bullets = [
      quizDaysBullet(entry.days),
      quizSessionBullet(entry.estimatedMinutes),
      quizEquipmentBullet(entry.equipment),
      quizAudienceBullet(entry),
    ];
    return Material(
      color: context.liftBig.card,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: context.liftBig.border),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              match.badge,
              style: TextStyle(
                color: context.liftBig.primary,
                fontSize: 20,
                fontWeight: FontWeight.w900,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              entry.title,
              style: const TextStyle(fontSize: 28, fontWeight: FontWeight.w800, height: 1.15),
            ),
            const SizedBox(height: 8),
            Text(
              quizFitSentence(entry, answers),
              style: const TextStyle(fontSize: 16, height: 1.35),
            ),
            const SizedBox(height: 12),
            for (final bullet in bullets)
              Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: Text('• $bullet', style: const TextStyle(fontSize: 16, height: 1.3)),
              ),
            if (workouts.isNotEmpty) ...[
              Theme(
                data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
                child: ExpansionTile(
                  tilePadding: EdgeInsets.zero,
                  childrenPadding: EdgeInsets.zero,
                  title: const Text(
                    'See the workouts',
                    style: TextStyle(fontWeight: FontWeight.w800),
                  ),
                  children: [
                    for (final workout in workouts) ...[
                      Align(
                        alignment: Alignment.centerLeft,
                        child: Text(
                          workout.name,
                          style: const TextStyle(fontWeight: FontWeight.w800),
                        ),
                      ),
                      const SizedBox(height: 4),
                      for (final lift in workout.lifts)
                        Align(
                          alignment: Alignment.centerLeft,
                          child: lift.notes == quizAddedNote
                              ? Text.rich(
                                  TextSpan(
                                    text: lift.name,
                                    children: [
                                      TextSpan(
                                        text: '  · $quizAddedNote',
                                        style: TextStyle(
                                          color: context.liftBig.primary,
                                          fontWeight: FontWeight.w700,
                                          fontSize: 13,
                                        ),
                                      ),
                                    ],
                                  ),
                                  style: TextStyle(color: context.liftBig.foreground),
                                )
                              : Text(
                                  lift.name,
                                  style: TextStyle(color: context.liftBig.muted),
                                ),
                        ),
                      Align(
                        alignment: Alignment.centerLeft,
                        child: TextButton(
                          onPressed: () => onLog(workout, entry.title),
                          child: const Text('Log This Workout Today'),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              FilledButton(
                onPressed: () => onSchedulePlan(entry.title, workouts),
                style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(48)),
                child: const Text('Add to Calendar'),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _SearchablePlanSection extends StatefulWidget {
  const _SearchablePlanSection({
    required this.title,
    required this.catalog,
    required this.plans,
    required this.onLog,
    required this.favoritePlanIds,
    required this.onFavoriteChanged,
    this.header,
    this.emptyMessage,
    this.onEditPlan,
    this.canEditPlan,
    this.initiallyExpanded = false,
    this.showCreateButton = false,
    this.onCreatePlan,
  });

  final String title;
  final LiftBigCatalog catalog;
  final List<PremadePlan> plans;
  final Future<void> Function(CatalogWorkout workout, String? planName) onLog;
  final Set<String> favoritePlanIds;
  final Future<void> Function(String planId, bool favorited) onFavoriteChanged;
  final Widget? header;
  final String? emptyMessage;
  final ValueChanged<PremadePlan>? onEditPlan;
  final bool Function(PremadePlan plan)? canEditPlan;
  final bool initiallyExpanded;
  final bool showCreateButton;
  final VoidCallback? onCreatePlan;

  @override
  State<_SearchablePlanSection> createState() => _SearchablePlanSectionState();
}

class _SearchablePlanSectionState extends State<_SearchablePlanSection> {
  final _search = TextEditingController();

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final query = _search.text;
    final filtered = plansWithFavoritesFirst([
      for (final plan in widget.plans)
        if (planMatchesSearch(plan, widget.catalog, query)) plan,
    ], widget.favoritePlanIds);

    final colors = context.liftBig;
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: colors.card,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: colors.border),
        ),
        child: Theme(
          data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
          child: ExpansionTile(
            initiallyExpanded: widget.initiallyExpanded,
            maintainState: true,
            tilePadding: const EdgeInsets.fromLTRB(16, 4, 12, 4),
            childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
            iconColor: colors.primary,
            collapsedIconColor: colors.primary,
            title: Row(
              children: [
                Expanded(
                  child: Text(
                    widget.title,
                    style: TextStyle(
                      fontSize: 24,
                      fontWeight: FontWeight.w800,
                      color: colors.primary,
                    ),
                  ),
                ),
                if (widget.showCreateButton && widget.onCreatePlan != null)
                  IconButton(
                    tooltip: 'Create plan',
                    onPressed: widget.onCreatePlan,
                    icon: Icon(Icons.add_circle_outline, color: colors.primary),
                  ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: colors.primary.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    '${widget.plans.length}',
                    style: TextStyle(
                      color: colors.primary,
                      fontWeight: FontWeight.w800,
                      fontSize: 13,
                    ),
                  ),
                ),
              ],
            ),
            children: [
              TextField(
                controller: _search,
                decoration: InputDecoration(
                  hintText: 'Search plans.',
                  prefixIcon: const Icon(Icons.search),
                  isDense: true,
                  suffixIcon: query.trim().isEmpty
                      ? null
                      : IconButton(
                          tooltip: 'Clear',
                          onPressed: () {
                            _search.clear();
                            setState(() {});
                          },
                          icon: const Icon(Icons.clear),
                        ),
                ),
                onChanged: (_) => setState(() {}),
              ),
              const SizedBox(height: 8),
              if (widget.header != null) widget.header!,
              if (filtered.isEmpty && widget.plans.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: Text(
                    'No plans match your search.',
                    style: TextStyle(color: colors.muted, height: 1.35),
                  ),
                )
              else if (filtered.isEmpty && widget.emptyMessage != null)
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: Text(
                    widget.emptyMessage!,
                    style: TextStyle(color: colors.muted, height: 1.35),
                  ),
                )
              else
                for (final plan in filtered)
                  _PlanTile(
                    plan: plan,
                    onLog: widget.onLog,
                    favorited: widget.favoritePlanIds.contains(plan.id),
                    onFavoriteChanged: widget.onFavoriteChanged,
                    onEdit: widget.onEditPlan != null &&
                            (widget.canEditPlan?.call(plan) ?? true)
                        ? () => widget.onEditPlan!(plan)
                        : null,
                  ),
            ],
          ),
        ),
      ),
    );
  }
}
