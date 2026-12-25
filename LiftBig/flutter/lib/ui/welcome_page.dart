import 'package:flutter/material.dart';

import '../theme.dart';

class WelcomePage extends StatelessWidget {
  const WelcomePage({
    super.key,
    required this.onQuiz,
    required this.onShuffle,
    required this.onPaste,
    required this.onContinue,
  });

  final VoidCallback onQuiz;
  final VoidCallback onShuffle;
  final VoidCallback onPaste;
  final VoidCallback onContinue;

  @override
  Widget build(BuildContext context) {
    final colors = context.liftBig;
    return Material(
      color: colors.background,
      child: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(24, 32, 24, 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: SingleChildScrollView(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        'Start with a plan',
                        style: TextStyle(
                          color: colors.foreground,
                          fontSize: 32,
                          fontWeight: FontWeight.w800,
                          height: 1.15,
                        ),
                      ),
                      const SizedBox(height: 12),
                      Text(
                        'Pick a way to start. You can change plans later on the Plans tab.',
                        style: TextStyle(
                          color: colors.muted,
                          fontSize: 16,
                          height: 1.4,
                        ),
                      ),
                      const SizedBox(height: 20),
                      const _WelcomePath(
                        title: 'Quiz match',
                        body: 'Take the quiz and LiftBig matches one of its plans to your goal, experience, and days.',
                      ),
                      const SizedBox(height: 14),
                      const _WelcomePath(
                        title: 'Shuffle from equipment',
                        body: 'Shuffle a workout from the equipment you have, plus the muscles and time you pick.',
                      ),
                      const SizedBox(height: 14),
                      const _WelcomePath(
                        title: 'Paste an existing plan',
                        body: 'Paste a plan you already use. LiftBig reads the days and lifts into a plan you can schedule.',
                      ),
                      const SizedBox(height: 14),
                      const _WelcomePath(
                        title: 'AI prompt',
                        body: 'On the paste sheet, tap the i button to copy an AI prompt. Paste that prompt into a chatbot, then paste the reply back into LiftBig.',
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 16),
              FilledButton(
                onPressed: onQuiz,
                style: FilledButton.styleFrom(
                  minimumSize: const Size.fromHeight(52),
                  textStyle: const TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                child: const Text('Take the quiz'),
              ),
              const SizedBox(height: 10),
              OutlinedButton(
                onPressed: onShuffle,
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size.fromHeight(52),
                  foregroundColor: colors.foreground,
                  side: BorderSide(color: colors.border),
                  textStyle: const TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                child: const Text('Shuffle a workout'),
              ),
              const SizedBox(height: 10),
              OutlinedButton(
                onPressed: onPaste,
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size.fromHeight(52),
                  foregroundColor: colors.foreground,
                  side: BorderSide(color: colors.border),
                  textStyle: const TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                child: const Text('Paste a plan'),
              ),
              const SizedBox(height: 8),
              TextButton(onPressed: onContinue, child: const Text('Continue')),
            ],
          ),
        ),
      ),
    );
  }
}

class _WelcomePath extends StatelessWidget {
  const _WelcomePath({required this.title, required this.body});

  final String title;
  final String body;

  @override
  Widget build(BuildContext context) {
    final colors = context.liftBig;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          title,
          style: TextStyle(
            color: colors.foreground,
            fontSize: 17,
            fontWeight: FontWeight.w800,
            height: 1.3,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          body,
          style: TextStyle(color: colors.muted, fontSize: 15, height: 1.4),
        ),
      ],
    );
  }
}
