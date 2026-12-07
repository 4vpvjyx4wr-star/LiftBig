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
import 'build_plan_sheet.dart';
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

  Future<void> _schedulePlan(String planTitle, List<CatalogWorkout> workouts) async {
    if (workouts.isEmpty) return;
    final startDateKey = await showPlanScheduleStartDateSheet(
      context,
      planTitle: planTitle,
      workoutCount: workouts.length,
    );
    if (!mounted || startDateKey == null) return;

    final daysWritten = await applyPlanScheduleToJournal(
      journal: widget.journal,
      startDateKey: startDateKey,
      planName: planTitle,
      workouts: workouts,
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
    showLiftBigNotice(
      context,
      '$planTitle added to $daysWritten ${daysWritten == 1 ? 'day' : 'days'} on your calendar.',
    );
    widget.onPlanScheduled?.call(startDateKey);
    await _loadCalendarPlan();
  }

  void _shuffle(LiftBigCatalog catalog) {
    final workout = buildShuffledWorkout(
      catalog.lifts,
      ShuffleRequest(
        equipment: _equipment.toList(),
        focus: _focus.toList(),
        includeCardio: _includeCardio,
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
      onIncludeCardioChanged: (value) => setState(() => _includeCardio = value),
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

class _PlansBody extends StatelessWidget {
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
  final Set<String> favoritePlanIds;
  final Future<void> Function(String planId, bool favorited) onFavoriteChanged;
  final String? calendarPlanName;

  List<PremadePlan> get _premadePlans => [
        ...catalog.plans,
        if (catalog.starterWorkouts.isNotEmpty)
          PremadePlan(
            id: 'starter-workouts',
            name: 'Starter workouts',
            purpose: 'Single sessions that are not part of a multi-day plan.',
            workouts: catalog.starterWorkouts,
          ),
      ];

  Future<void> _changeCalendarPlan(BuildContext context) async {
    final plans = plansWithFavoritesFirst([
      ..._premadePlans,
      ...customPlans.where((plan) => plan.workouts.isNotEmpty),
    ], favoritePlanIds);
    final picked = await showLiftBigSheet<PremadePlan>(
      context,
      backgroundColor: context.liftBig.background,
      builder: (context) => ListView(
        children: [
          const Padding(
            padding: EdgeInsets.fromLTRB(16, 8, 16, 4),
            child: Text(
              'Change the Calendar Plan',
              style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
            ),
          ),
          const Padding(
            padding: EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: Text('Scheduling a plan writes it onto your calendar.'),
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
    await onSchedulePlan(picked.name, picked.workouts);
  }

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
      children: [
         Center(
          child: Text(
            'PLANS',
            style: TextStyle(
              color: context.liftBig.primary,
              fontSize: 26,
              fontWeight: FontWeight.w900,
              letterSpacing: 4,
            ),
          ),
        ),
        const SizedBox(height: 16),
        _CalendarPlanHeader(
          planName: calendarPlanName,
          onChange: () => _changeCalendarPlan(context),
        ),
        const SizedBox(height: 20),
        _SearchablePlanSection(
          title: 'Premade Plans',
          catalog: catalog,
          plans: _premadePlans,
          onLog: onAddToDay,
          favoritePlanIds: favoritePlanIds,
          onFavoriteChanged: onFavoriteChanged,
        ),
        _SearchablePlanSection(
          title: 'Community Plans',
          catalog: catalog,
          plans: const [],
          onLog: onAddToDay,
          favoritePlanIds: favoritePlanIds,
          onFavoriteChanged: onFavoriteChanged,
          header: Padding(
            padding: EdgeInsets.fromLTRB(0, 0, 0, 12),
            child: Text(
              'Sharing plans with other people is not available yet. There is no upload, account, or feed.',
              style: TextStyle(color: context.liftBig.muted),
            ),
          ),
        ),
        _SearchablePlanSection(
          title: 'Custom Plans',
          catalog: catalog,
          plans: customPlans,
          onLog: onAddToDay,
          favoritePlanIds: favoritePlanIds,
          onFavoriteChanged: onFavoriteChanged,
          onEditPlan: onEditCustomPlan,
          emptyMessage: 'You have not created a plan yet.',
        ),
        const SizedBox(height: 8),
        Material(
          color: context.liftBig.card,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(20),
            side: BorderSide(color: context.liftBig.primary, width: 2),
          ),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 22, 20, 22),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Text(
                        'Not sure which plan to use? Get a recommendation.',
                        style: TextStyle(
                          color: context.liftBig.foreground,
                          fontSize: 24,
                          fontWeight: FontWeight.w800,
                          height: 1.25,
                        ),
                      ),
                    ),
                    if (showQuiz)
                      IconButton(
                        tooltip: quizCollapsed ? 'Expand quiz' : 'Collapse quiz',
                        onPressed: onToggleQuizCollapsed,
                        icon: AnimatedRotation(
                          turns: quizCollapsed ? 0 : 0.5,
                          duration: LiftBigMotion.medium,
                          curve: LiftBigMotion.standard,
                          child: Icon(Icons.expand_more, color: context.liftBig.primary),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 16),
                if (showQuiz && quizCollapsed)
                  OutlinedButton.icon(
                    onPressed: onToggleQuizCollapsed,
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size.fromHeight(52),
                      foregroundColor: context.liftBig.primary,
                      side: BorderSide(color: context.liftBig.primary),
                      textStyle: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
                    ),
                    icon: const Icon(Icons.play_arrow_rounded),
                    label: Text(
                      step >= quizStepCount
                          ? 'See your recommendations'
                          : 'Step ${step + 1} of $quizStepCount · Resume',
                    ),
                  )
                else if (!showQuiz)
                  FilledButton(
                    onPressed: onStartQuiz,
                    style: FilledButton.styleFrom(
                      minimumSize: const Size.fromHeight(56),
                      textStyle: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    child: const Text('Get a recommendation'),
                  )
                else
                  _Quiz(
                    step: step,
                    answers: answers,
                    catalog: catalog.quiz,
                    onBack: onQuizBack,
                    onChoose: onQuizChoose,
                    onRestart: onQuizRestart,
                    workoutsFor: (ids) => augmentForFocus(
                      [
                        for (final id in ids)
                          if (catalog.workoutById(id) != null)
                            catalog.workoutById(id)!,
                      ],
                      answers.focus,
                      catalog.lifts,
                    ),
                    onLog: onLogWorkout,
                    onSchedulePlan: onSchedulePlan,
                  ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),
        FilledButton.icon(
          onPressed: onOpenShuffle,
          style: FilledButton.styleFrom(
            minimumSize: const Size.fromHeight(56),
            textStyle: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
          ),
          icon: const Icon(Icons.shuffle),
          label: const Text('Workout Shuffle'),
        ),
        const SizedBox(height: 12),
        OutlinedButton.icon(
          onPressed: onBuildPlan,
          style: OutlinedButton.styleFrom(
            minimumSize: const Size.fromHeight(56),
            foregroundColor: context.liftBig.primary,
            side: BorderSide(color: context.liftBig.border),
            backgroundColor: context.liftBig.card,
            textStyle: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
          ),
          icon: const Icon(Icons.edit),
          label: const Text('Build Your Own Plan'),
        ),
        const SizedBox(height: 12),
        OutlinedButton.icon(
          onPressed: onPastePlan,
          style: OutlinedButton.styleFrom(
            minimumSize: const Size.fromHeight(56),
            foregroundColor: context.liftBig.primary,
            side: BorderSide(color: context.liftBig.border),
            backgroundColor: context.liftBig.card,
            textStyle: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
          ),
          icon: const Icon(Icons.content_paste),
          label: const Text('Paste a plan'),
        ),
      ],
    );
  }
}

class _CalendarPlanHeader extends StatelessWidget {
  const _CalendarPlanHeader({required this.planName, required this.onChange});

  final String? planName;
  final VoidCallback onChange;

  @override
  Widget build(BuildContext context) {
    final name = planName?.trim();
    final showing = name == null || name.isEmpty ? 'No plan on the calendar.' : name;
    return Material(
      color: context.liftBig.card,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(color: context.liftBig.primary, width: 1.5),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onChange,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Calendar Plan',
                style: TextStyle(
                  color: context.liftBig.muted,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                showing,
                style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Icon(Icons.edit_calendar_outlined, size: 18, color: context.liftBig.primary),
                  const SizedBox(width: 6),
                  Text(
                    'Tap to change the plan.',
                    style: TextStyle(
                      color: context.liftBig.primary,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
            ],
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
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: ExpansionTile(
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
            color: favorited ? context.liftBig.primary : context.liftBig.foreground,
          ),
        ),
        title: Row(
          children: [
            Expanded(
              child: Text(plan.name, style: const TextStyle(fontWeight: FontWeight.w700)),
            ),
            if (onEdit != null)
              IconButton(
                tooltip: 'Edit Plan',
                visualDensity: VisualDensity.compact,
                onPressed: onEdit,
                icon: Icon(Icons.edit_outlined, color: context.liftBig.primary),
              ),
          ],
        ),
        subtitle: Text(
          '${plan.workouts.length} workouts'
          '${plan.purpose.isEmpty ? '' : ' · ${plan.purpose}'}',
          style:  TextStyle(color: context.liftBig.muted),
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

    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Material(
        color: context.liftBig.card,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(color: context.liftBig.primary, width: 1.5),
        ),
        child: Theme(
          data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
          child: ExpansionTile(
            initiallyExpanded: false,
            tilePadding: const EdgeInsets.symmetric(horizontal: 16),
            childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
            iconColor: context.liftBig.primary,
            collapsedIconColor: context.liftBig.primary,
            title: Text(
              widget.title,
              style: TextStyle(
                fontSize: 22,
                fontWeight: FontWeight.w800,
                color: context.liftBig.primary,
              ),
            ),
        children: [
          TextField(
            controller: _search,
            decoration: const InputDecoration(
              hintText: 'Search plans.',
              prefixIcon: Icon(Icons.search),
            ),
            onChanged: (_) => setState(() {}),
          ),
          const SizedBox(height: 8),
          if (widget.header != null) widget.header!,
          if (filtered.isEmpty && widget.plans.isNotEmpty)
             Padding(
              padding: EdgeInsets.only(bottom: 12),
              child: Text(
                'No plans match your search.',
                style: TextStyle(color: context.liftBig.muted),
              ),
            )
          else if (filtered.isEmpty && widget.emptyMessage != null)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Text(
                widget.emptyMessage!,
                style:  TextStyle(color: context.liftBig.muted),
              ),
            )
          else
            for (final plan in filtered)
              _PlanTile(
                plan: plan,
                onLog: widget.onLog,
                favorited: widget.favoritePlanIds.contains(plan.id),
                onFavoriteChanged: widget.onFavoriteChanged,
                onEdit: widget.onEditPlan == null
                    ? null
                    : () => widget.onEditPlan!(plan),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
