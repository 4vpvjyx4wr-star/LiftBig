import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'journal/journal_repository.dart';
import 'pro/pro_status.dart';
import 'reminder/daily_lift_notifications.dart';
import 'rest/rest_timer_controller.dart';
import 'startup/app_startup.dart';
import 'startup/startup_error_log.dart';
import 'startup/startup_timeouts.dart';
import 'sync/sync_controller.dart';
import 'theme.dart';
import 'ui/app_shell.dart';
import 'ui/rest_timer_scope.dart';
import 'ui/rest_timer_tile.dart';
import 'ui/startup_gate.dart';
import 'ui/theme_backdrop.dart';

final StartupErrorLog liftBigStartupErrorLog = StartupErrorLog();

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  liftBigStartupErrorLog.install();
  // Paint immediately. Firebase, SQLite, and notifications finish behind this.
  runApp(
    StartupGate(
      startup: AppStartup(errorLog: liftBigStartupErrorLog),
      errorLog: liftBigStartupErrorLog,
      onReady: (session) {
        unawaited(liftBigStartupErrorLog.clear());
        unawaited(finishStartup(session));
      },
      builder: (session) => LiftBigApp(
        journal: session.journal,
        sync: session.sync,
        restTimer: session.restTimer,
        dailyReminder: session.dailyReminder,
        initialThemeId: session.themeId,
      ),
    ),
  );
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
    WidgetsBinding.instance.addPostFrameCallback((_) {
      unawaited(_loadTheme());
    });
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
    String? id;
    try {
      id = await widget.journal.loadColorThemeId().timeout(
        startupSqliteTimeout,
      );
    } catch (_) {
      id = widget.initialThemeId;
    }
    var pro = false;
    try {
      pro = await ProStatus(
        unlockStore: JournalTesterUnlockStore(widget.journal),
      ).refresh().timeout(startupStoreKitTimeout);
    } catch (_) {
      pro = widget.initialProActive;
    }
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
