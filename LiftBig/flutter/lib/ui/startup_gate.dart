import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../startup/app_startup.dart';
import '../startup/startup_error_log.dart';
import '../theme.dart';
import 'startup_status_page.dart';

typedef StartupSessionBuilder = Widget Function(StartupSession session);

/// Paints a branded loading screen, then finishes bootstrap behind it.
class StartupGate extends StatefulWidget {
  const StartupGate({
    super.key,
    required this.startup,
    required this.errorLog,
    required this.builder,
    this.onReady,
  });

  final AppStartup startup;
  final StartupErrorLog errorLog;
  final StartupSessionBuilder builder;
  final void Function(StartupSession session)? onReady;

  @override
  State<StartupGate> createState() => _StartupGateState();
}

class _StartupGateState extends State<StartupGate> {
  StartupSession? _session;
  Object? _error;
  String? _lastStartError;
  var _booting = false;

  @override
  void initState() {
    super.initState();
    unawaited(_boot());
  }

  Future<void> _boot() async {
    if (_booting) return;
    _booting = true;
    final previous = _session;
    _session = null;
    if (previous != null) {
      await previous.dispose();
    }
    if (mounted) {
      setState(() {
        _error = null;
      });
    }
    try {
      _lastStartError = await widget.errorLog.readLastStartError();
      final session = await widget.startup.run();
      if (!mounted) {
        await session.dispose();
        return;
      }
      setState(() {
        _session = session;
        _error = null;
      });
      widget.onReady?.call(session);
    } catch (error, stack) {
      await widget.errorLog.record(error, stack);
      _lastStartError ??= await widget.errorLog.readLastStartError();
      if (!mounted) return;
      setState(() {
        _error = error;
      });
    } finally {
      _booting = false;
    }
  }

  @override
  void dispose() {
    // The running app owns the journal after a successful start.
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final session = _session;
    if (session != null) return widget.builder(session);

    return MaterialApp(
      title: 'LiftBig',
      debugShowCheckedModeBanner: false,
      theme: buildLiftBigTheme(),
      home: AnnotatedRegion<SystemUiOverlayStyle>(
        value: const SystemUiOverlayStyle(
          statusBarColor: LiftBigColors.background,
          statusBarBrightness: Brightness.dark,
          statusBarIconBrightness: Brightness.light,
          systemNavigationBarColor: LiftBigColors.background,
          systemNavigationBarIconBrightness: Brightness.light,
        ),
        child: _error == null
            ? const StartupLoadingPage()
            : StartupErrorPage(
                message: _failureMessage(_error!),
                lastStartError: _lastStartError,
                onRetry: () {
                  unawaited(_boot());
                },
              ),
      ),
    );
  }

  String _failureMessage(Object error) {
    if (error is JournalOpenException) {
      return 'The journal could not be opened. Your data was not deleted.';
    }
    return 'LiftBig could not finish starting. Your data was not deleted.';
  }
}
