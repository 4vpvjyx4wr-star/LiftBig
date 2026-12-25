import 'package:flutter/material.dart';

import '../startup/startup_error_log.dart';
import '../theme.dart';

class StartupLoadingPage extends StatelessWidget {
  const StartupLoadingPage({super.key});

  @override
  Widget build(BuildContext context) {
    return const Scaffold(
      key: Key('startup-loading'),
      backgroundColor: LiftBigColors.background,
      body: SafeArea(
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              _StartupBrand(),
              SizedBox(height: 28),
              SizedBox(
                width: 28,
                height: 28,
                child: CircularProgressIndicator(
                  strokeWidth: 2.5,
                  color: LiftBigColors.primary,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class StartupErrorPage extends StatelessWidget {
  const StartupErrorPage({
    super.key,
    required this.message,
    required this.onRetry,
    this.lastStartError,
  });

  final String message;
  final String? lastStartError;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final last = lastStartError?.trim();
    return Scaffold(
      key: const Key('startup-error'),
      backgroundColor: LiftBigColors.background,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 32, 24, 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const _StartupBrand(),
              const SizedBox(height: 28),
              Text(
                'Couldn\'t start LiftBig',
                style: TextStyle(
                  color: context.liftBig.foreground,
                  fontSize: 22,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 12),
              Text(
                message,
                style: TextStyle(
                  color: context.liftBig.muted,
                  fontSize: 16,
                  height: 1.35,
                ),
              ),
              if (last != null && last.isNotEmpty) ...[
                const SizedBox(height: 20),
                Text(
                  'Last start failed',
                  key: const Key('startup-last-start-label'),
                  style: TextStyle(
                    color: context.liftBig.foreground,
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 8),
                Expanded(
                  child: SingleChildScrollView(
                    child: Text(
                      clipStartupErrorForDisplay(last),
                      key: const Key('startup-last-start-error'),
                      style: TextStyle(
                        color: context.liftBig.muted,
                        fontSize: 13,
                        height: 1.35,
                      ),
                    ),
                  ),
                ),
              ] else
                const Spacer(),
              const SizedBox(height: 16),
              SizedBox(
                height: 48,
                child: FilledButton(
                  key: const Key('startup-retry'),
                  onPressed: onRetry,
                  child: const Text('Retry'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _StartupBrand extends StatelessWidget {
  const _StartupBrand();

  @override
  Widget build(BuildContext context) {
    return const Column(
      children: [
        Text(
          'LIFTBIG',
          style: TextStyle(
            color: LiftBigColors.primary,
            fontSize: 26,
            fontWeight: FontWeight.w900,
            letterSpacing: 4,
          ),
        ),
        SizedBox(height: 6),
        Text(
          'TRAINING JOURNAL',
          style: TextStyle(
            color: LiftBigColors.muted,
            fontSize: 11,
            fontWeight: FontWeight.w700,
            letterSpacing: 2,
          ),
        ),
      ],
    );
  }
}
