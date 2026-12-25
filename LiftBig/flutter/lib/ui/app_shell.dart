import 'package:flutter/material.dart';

import '../companion/companion_bridge.dart';
import '../companion/watch_session.dart';
import '../date_key.dart';
import '../journal/journal_repository.dart';
import '../progress/lift_progress.dart';
import '../reminder/daily_lift_notifications.dart';
import '../sync/sync_controller.dart';
import '../theme.dart';
import 'day_page.dart';
import 'home_page.dart';
import 'library_page.dart';
import 'plans_page.dart';
import 'progress_page.dart';
import 'welcome_page.dart';
import 'settings_page.dart';
import 'liftbig_sheet.dart';
import 'motion.dart';
import 'shell_tabs.dart';
import 'theme_backdrop.dart';

class AppShell extends StatefulWidget {
  const AppShell({
    super.key,
    required this.journal,
    required this.sync,
    required this.dailyReminder,
    required this.themes,
  });

  final JournalRepository journal;
  final SyncController sync;
  final DailyLiftReminderScheduler dailyReminder;
  final LiftBigThemeController themes;

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> {
  var _index = 0;
  /// Each tab reloads when it is shown. Journal-wide changes bump every tab.
  final _refreshFor = List<int>.filled(ShellTab.values.length, 0);
  var _showWelcome = false;
  var _plansIntent = PlansIntent.none;
  final _opened = <int>{0};
  String? _homeFocusDateKey;
  final _companion = CompanionBridge.shared;
  Future<void> _watchWrites = Future<void>.value();

  @override
  void initState() {
    super.initState();
    _companion.addListener(_onWatchMessage);
    widget.sync.addListener(_onAccountSync);
    _loadWelcome();
  }

  var _sawSettingsRevision = 0;

  void _onAccountSync() {
    final revision = widget.sync.settingsRevision;
    if (revision == _sawSettingsRevision || revision == 0) return;
    _sawSettingsRevision = revision;
    if (mounted) setState(_refreshAll);
  }

  void _refreshAll() {
    for (var tab = 0; tab < _refreshFor.length; tab++) {
      _refreshFor[tab]++;
    }
  }

  Future<void> _loadWelcome() async {
    final dismissed = await widget.journal.isWelcomeDismissed();
    if (dismissed) return;
    final days = await widget.journal.allDays();
    if (!mounted) return;
    if (days.any(dayHasLoggedWork)) return;
    setState(() => _showWelcome = true);
  }

  Future<void> _leaveWelcome(PlansIntent intent) async {
    await widget.journal.setWelcomeDismissed();
    if (!mounted) return;
    setState(() {
      _showWelcome = false;
      _plansIntent = intent;
      if (intent != PlansIntent.none) {
        _index = ShellTab.plans.index;
        _opened.add(ShellTab.plans.index);
        _refreshFor[ShellTab.plans.index]++;
      }
    });
  }

  void _showWelcomeAgain() {
    setState(() => _showWelcome = true);
  }

  @override
  void dispose() {
    widget.sync.removeListener(_onAccountSync);
    _companion.removeListener(_onWatchMessage);
    super.dispose();
  }

  void _onWatchMessage(String raw) {
    _watchWrites = _watchWrites.then((_) => _applyWatchMessage(raw));
  }

  Future<void> _applyWatchMessage(String raw) async {
    final unit = await widget.journal.storedWeightUnit();
    final message = parseCompanionMessage(raw, fallbackUnit: unit);
    if (message == null) return;
    if (message.isRequestLineup) {
      await _companion.republishSession();
      return;
    }
    if (message.dateKey.isNotEmpty && message.restSeconds != null) {
      await widget.journal.setChosenRestSeconds(
        message.dateKey,
        message.restSeconds!,
      );
    }
    if (message.isFinish) {
      if (message.activeKcal != null) {
        await widget.journal.setHealthEnergyKcal(
          message.dateKey,
          message.activeKcal,
        );
      }
    } else if (message.isSetRest) {
      // Chosen rest was saved above, including the watch's new duration.
    } else if (!message.isSkipRest) {
      await widget.journal.persistCompanionMessage(message);
    }
    if (mounted) setState(_refreshAll);
  }

  void _select(int index) {
    setState(() {
      _index = index;
      _opened.add(index);
      if (index == ShellTab.home.index ||
          index == ShellTab.progress.index ||
          index == ShellTab.lift.index ||
          index == ShellTab.plans.index) {
        _refreshFor[index]++;
      }
    });
  }

  void _openHomeOnDate(String dateKey) {
    setState(() {
      _homeFocusDateKey = dateKey;
      _index = ShellTab.home.index;
      _opened.add(ShellTab.home.index);
      _refreshFor[ShellTab.home.index]++;
    });
  }

  Future<void> _openSettings() async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => SettingsPage(
          sync: widget.sync,
          dailyReminder: widget.dailyReminder,
          themes: widget.themes,
          onShowWelcome: _showWelcomeAgain,
        ),
      ),
    );
    if (!mounted) return;
    setState(_refreshAll);
  }

  @override
  Widget build(BuildContext context) {
    final today = todayKey();
    return LiftBigRouteUnderlay(
      child: Stack(
        children: [
          _shell(today),
          if (_showWelcome)
            Positioned.fill(
              child: WelcomePage(
                onQuiz: () => _leaveWelcome(PlansIntent.quiz),
                onShuffle: () => _leaveWelcome(PlansIntent.shuffle),
                onPaste: () => _leaveWelcome(PlansIntent.paste),
                onContinue: () => _leaveWelcome(PlansIntent.none),
              ),
            ),
        ],
      ),
    );
  }

  Widget _shell(String today) {
    return Scaffold(
        backgroundColor: context.liftBig.background,
        body: Column(
          children: [
            _ShellHeader(
              showTagline: _index == ShellTab.home.index,
              compact: _index == ShellTab.lift.index,
              onSettings: _openSettings,
            ),
            Expanded(
              child: IndexedStack(
                index: _index,
                children: [
                  for (var tab = 0; tab < ShellTab.values.length; tab++)
                    _opened.contains(tab)
                        // Hidden tabs keep their state but stop animating.
                        ? TickerMode(
                            enabled: tab == _index,
                            child: AnimatedOpacity(
                              opacity: tab == _index ? 1 : 0,
                              duration: LiftBigMotion.quick,
                              curve: LiftBigMotion.standard,
                              child: _page(tab, today),
                            ),
                          )
                        : const SizedBox.shrink(),
                ],
              ),
            ),
            // Above the keyboard the bar only covers results, such as library search.
            if (MediaQuery.viewInsetsOf(context).bottom == 0)
              _ShellBar(index: _index, onSelect: _select),
          ],
        ),
    );
  }

  Widget _page(int tab, String today) {
    return switch (ShellTab.values[tab]) {
      ShellTab.home => HomePage(
        journal: widget.journal,
        refreshToken: _refreshFor[ShellTab.home.index],
        focusDateKey: _homeFocusDateKey,
        onOpenSettings: _openSettings,
      ),
      ShellTab.progress => ProgressPage(
        journal: widget.journal,
        refreshToken: _refreshFor[ShellTab.progress.index],
      ),
      ShellTab.lift => DayPage(
        journal: widget.journal,
        dateKey: today,
        refreshToken: _refreshFor[ShellTab.lift.index],
        embedRestBanner: false,
        underShellHeader: true,
        onOpenSettings: _openSettings,
        onWorkoutFinished: () {
          if (!mounted) return;
          _select(ShellTab.home.index);
          showLiftBigNotice(
            context,
            'Congrats on lifting big - see you tomorrow.',
          );
        },
      ),
      ShellTab.plans => PlansPage(
        journal: widget.journal,
        refreshToken: _refreshFor[ShellTab.plans.index],
        onPlanScheduled: _openHomeOnDate,
        initialIntent: _plansIntent,
        onIntentHandled: () {
          if (_plansIntent == PlansIntent.none) return;
          setState(() => _plansIntent = PlansIntent.none);
        },
      ),
      ShellTab.library => LibraryPage(journal: widget.journal),
    };
  }
}

class _ShellHeader extends StatelessWidget {
  const _ShellHeader({
    required this.showTagline,
    required this.compact,
    required this.onSettings,
  });

  final bool showTagline;
  final bool compact;
  final VoidCallback onSettings;

  @override
  Widget build(BuildContext context) {
    final top = MediaQuery.paddingOf(context).top;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: context.liftBig.background,
        border: Border(bottom: BorderSide(color: context.liftBig.border)),
      ),
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          16,
          top + (compact ? 4 : 8),
          compact ? 4 : 8,
          compact ? 2 : 8,
        ),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'LIFTBIG',
                    style: TextStyle(
                      color: context.liftBig.primary,
                      fontSize: 26,
                      fontWeight: FontWeight.w900,
                      letterSpacing: 4,
                    ),
                  ),
                  if (showTagline)
                    Text(
                      'TRAINING JOURNAL',
                      style: TextStyle(
                        color: context.liftBig.muted,
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 2,
                      ),
                    ),
                ],
              ),
            ),
            IconButton(
              tooltip: 'Settings',
              onPressed: onSettings,
              visualDensity: compact ? VisualDensity.compact : null,
              padding: compact ? const EdgeInsets.all(8) : null,
              constraints: compact
                  ? const BoxConstraints(minWidth: 40, minHeight: 40)
                  : null,
              icon: const Icon(Icons.settings_outlined),
            ),
          ],
        ),
      ),
    );
  }
}

class _ShellBar extends StatelessWidget {
  const _ShellBar({required this.index, required this.onSelect});

  final int index;
  final ValueChanged<int> onSelect;

  @override
  Widget build(BuildContext context) {
    final bottom = MediaQuery.paddingOf(context).bottom;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: context.liftBig.card,
        border: Border(top: BorderSide(color: context.liftBig.border)),
      ),
      child: Padding(
        padding: EdgeInsets.only(bottom: bottom),
        child: SizedBox(
          height: 64,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              for (final tab in ShellTab.values)
                Expanded(
                  child: tab == ShellTab.lift
                      ? _LiftButton(
                          selected: index == tab.index,
                          onTap: () {
                            liftBigSelectionHaptic();
                            onSelect(tab.index);
                          },
                        )
                      : _TabButton(
                          tab: tab,
                          selected: index == tab.index,
                          onTap: () {
                            liftBigSelectionHaptic();
                            onSelect(tab.index);
                          },
                        ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _TabButton extends StatelessWidget {
  const _TabButton({
    required this.tab,
    required this.selected,
    required this.onTap,
  });

  final ShellTab tab;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final color = selected ? context.liftBig.primary : context.liftBig.muted;
    return Semantics(
      button: true,
      selected: selected,
      label: tab.label,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.only(bottom: 6, top: 8),
          child: TweenAnimationBuilder<Color?>(
            tween: ColorTween(end: color),
            duration: LiftBigMotion.quick,
            curve: LiftBigMotion.standard,
            builder: (context, animated, _) => Column(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                AnimatedScale(
                  scale: selected ? 1.12 : 1,
                  duration: LiftBigMotion.quick,
                  curve: LiftBigMotion.standard,
                  child: Icon(_icon(tab), size: 20, color: animated),
                ),
                const SizedBox(height: 2),
                Text(
                  tab.label,
                  style: TextStyle(
                    color: animated,
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.3,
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

IconData _icon(ShellTab tab) {
  return switch (tab) {
    ShellTab.home => Icons.home,
    ShellTab.progress => Icons.show_chart,
    ShellTab.lift => Icons.fitness_center,
    ShellTab.plans => Icons.assignment,
    ShellTab.library => Icons.menu_book,
  };
}

class _LiftButton extends StatelessWidget {
  const _LiftButton({required this.selected, required this.onTap});

  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: selected,
      label: 'Open Today\'s Workout Log',
      child: InkWell(
        onTap: onTap,
        customBorder: const CircleBorder(),
        child: Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: Align(
            alignment: Alignment.bottomCenter,
            child: Transform.translate(
              offset: const Offset(0, -16),
              child: Container(
                width: 77,
                height: 77,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: context.liftBig.background,
                  border: Border.all(
                    color: context.liftBig.primary,
                    width: 2,
                  ),
                ),
                alignment: Alignment.center,
                child: Container(
                  width: 67,
                  height: 67,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: context.liftBig.primary,
                  ),
                  child: Text(
                    'LIFT',
                    style: TextStyle(
                      color: context.liftBig.foreground,
                      fontSize: 13,
                      fontWeight: FontWeight.w900,
                      letterSpacing: 1.4,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
