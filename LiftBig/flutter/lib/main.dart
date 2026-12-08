import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'companion/companion_bridge.dart';
import 'data/app_database.dart';
import 'journal/journal_repository.dart';
import 'pro/pro_status.dart';
import 'reminder/daily_lift_notifications.dart';
import 'rest/rest_notifications.dart';
import 'rest/rest_timer_controller.dart';
import 'sync/firebase_bootstrap.dart';
import 'sync/sync_controller.dart';
import 'theme.dart';
import 'ui/app_shell.dart';
import 'ui/theme_backdrop.dart';
import 'ui/rest_timer_scope.dart';
import 'ui/rest_timer_tile.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final journal = JournalRepository(AppDatabase.defaults());
  final notifications = FlutterRestNotificationScheduler();
  final restTimer = RestTimerController(
    journal: journal,
    notifications: notifications,
  );
  // First frame needs Firebase, a restored rest timer, and the local theme so
  // the default palette never flashes before the user's saved choice.
  final (firebaseReady, _, themeId, proActive) = await (
    initializeFirebaseIfReady(),
    notifications.initialize().then((_) => restTimer.load()),
    journal.loadColorThemeId(),
    ProStatus(
      unlockStore: JournalTesterUnlockStore(journal),
    ).refresh(),
  ).wait;
  final sync = SyncController(journal: journal, firebaseReady: firebaseReady);
  final dailyReminder = FlutterDailyLiftReminderScheduler(
    restScheduler: notifications,
  );
  runApp(
    LiftBigApp(
      journal: journal,
      sync: sync,
      restTimer: restTimer,
      dailyReminder: dailyReminder,
      initialThemeId: themeId,
      initialProActive: proActive,
    ),
  );
  unawaited(_finishStartup(journal, sync, dailyReminder));
}

/// Work the first frame does not need. Sync notifies its listeners when loaded.
Future<void> _finishStartup(
  JournalRepository journal,
  SyncController sync,
  DailyLiftReminderScheduler dailyReminder,
) async {
  await Future.wait([
    sync.load(),
    journal.loadWatchCompanionSettings().then(CompanionBridge.shared.setWatchCompanions),
    journal.loadDailyLiftReminderSettings().then(dailyReminder.applySettings),
  ]);
}

class LiftBigApp extends StatefulWidget {
  const LiftBigApp({
    super.key,
    required this.journal,
    required this.sync,
    required this.restTimer,
    required this.dailyReminder,
    this.initialThemeId,
    this.initialProActive = false,
  });

  final JournalRepository journal;
  final SyncController sync;
  final RestTimerController restTimer;
  final DailyLiftReminderScheduler dailyReminder;
  final String? initialThemeId;
  final bool initialProActive;

  @override
  State<LiftBigApp> createState() => _LiftBigAppState();
}

class _LiftBigAppState extends State<LiftBigApp>
    with SingleTickerProviderStateMixin {
  late final LiftBigThemeController _themes;
  late final AnimationController _backdropMotion;
  final _navigatorKey = GlobalKey<NavigatorState>();

  @override
  void initState() {
    super.initState();
    _backdropMotion = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 24),
    );
    _themes = LiftBigThemeController(
      initialId: widget.initialThemeId,
      proActive: widget.initialProActive,
    );
    _themes.addListener(_onTheme);
    widget.sync.addListener(_onAccountSync);
    _syncBackdropMotion();
  }

  var _sawSettingsRevision = 0;

  void _onAccountSync() {
    final revision = widget.sync.settingsRevision;
    if (revision == _sawSettingsRevision || revision == 0) return;
    _sawSettingsRevision = revision;
    _loadTheme();
  }

  void _onTheme() {
    _syncBackdropMotion();
    if (mounted) setState(() {});
  }

  /// Keeps the same clock running. Stopping holds the phase, and repeating
  /// continues from that value instead of jumping back to the start.
  void _syncBackdropMotion() {
    final animated = LiftBigBackdrop.animates(_themes.palette.backdrop);
    if (animated) {
      if (!_backdropMotion.isAnimating) _backdropMotion.repeat();
    } else if (_backdropMotion.isAnimating) {
      _backdropMotion.stop();
    }
  }

  Future<void> _loadTheme() async {
    final id = await widget.journal.loadColorThemeId();
    final pro = await ProStatus(
      unlockStore: JournalTesterUnlockStore(widget.journal),
    ).refresh();
    if (!mounted) return;
    _themes.applyStored(id, proActive: pro);
  }

  @override
  void dispose() {
    widget.sync.removeListener(_onAccountSync);
    _themes.removeListener(_onTheme);
    _themes.dispose();
    _backdropMotion.dispose();
    widget.restTimer.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return RestTimerScope(
      controller: widget.restTimer,
      child: MaterialApp(
        navigatorKey: _navigatorKey,
        title: 'LiftBig',
        debugShowCheckedModeBanner: false,
        theme: buildLiftBigTheme(_themes.palette),
        scrollBehavior: const LiftBigScrollBehavior(),
        builder: (context, child) {
          final colors =
              Theme.of(context).extension<LiftBigPalette>() ??
              liftBigThemePresets.first;
          final base = colors.canvas;
          return AnnotatedRegion<SystemUiOverlayStyle>(
            value: SystemUiOverlayStyle(
              statusBarColor: base,
              statusBarBrightness: Brightness.dark,
              statusBarIconBrightness: Brightness.light,
              systemNavigationBarColor: base,
              systemNavigationBarIconBrightness: Brightness.light,
            ),
            child: ColoredBox(
              color: base,
              child: Stack(
                children: [
                  if (colors.backdrop != LiftBigBackdrop.none)
                    Positioned.fill(
                      key: const ValueKey('liftbig-backdrop'),
                      child: RepaintBoundary(
                        child: LiftBigThemeBackdrop(
                          palette: colors,
                          motion: LiftBigBackdrop.animates(colors.backdrop)
                              ? _backdropMotion
                              : null,
                        ),
                      ),
                    ),
                  KeyedSubtree(
                    key: const ValueKey('liftbig-navigator'),
                    child: child ?? const SizedBox.shrink(),
                  ),
                  RestTimerOverlay(
                    key: const ValueKey('liftbig-rest-overlay'),
                    journal: widget.journal,
                    controller: widget.restTimer,
                    navigatorKey: _navigatorKey,
                  ),
                ],
              ),
            ),
          );
        },
        home: AppShell(
          journal: widget.journal,
          sync: widget.sync,
          dailyReminder: widget.dailyReminder,
          themes: _themes,
        ),
      ),
    );
  }
}

/// Clamps scroll at content edges and disables overscroll glow/stretch app-wide.
final class LiftBigScrollBehavior extends MaterialScrollBehavior {
  const LiftBigScrollBehavior();

  @override
  ScrollPhysics getScrollPhysics(BuildContext context) {
    return const ClampingScrollPhysics();
  }

  @override
  Widget buildOverscrollIndicator(
    BuildContext context,
    Widget child,
    ScrollableDetails details,
  ) {
    return child;
  }
}
