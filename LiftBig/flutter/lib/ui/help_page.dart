import 'package:flutter/material.dart';

import '../theme.dart';
import 'section_card.dart';
import 'theme_backdrop.dart';

/// Instructional copy for Settings → How LiftBig works / FAQ.
const liftBigHelpTopics = <({String title, String body})>[
  (
    title: 'Logging a day',
    body: 'Open the LIFT tab for today, or a date on Home, then Log Workout or Open Log. Add a lift from the library or by name. Tap weight or reps to edit a set, then mark it Done. Finish the day with the Done button at the bottom.',
  ),
  (
    title: 'Plans',
    body: 'The Plans tab holds premade plans, your custom plans, and favorites. Schedule a plan onto the calendar, or assign a workout to a day from Home or the lift log.',
  ),
  (
    title: 'Paste + AI prompt',
    body: 'On Plans, tap Paste a plan and drop in text you already have. Tap the i button for an AI prompt you can copy into a chatbot. Paste the reply back, then save the plan.',
  ),
  (
    title: 'Shuffle',
    body: 'Workout Shuffle builds one session from the equipment, muscles, and time you pick. Shuffle again for a different mix, then log it or save it.',
  ),
  (
    title: 'Quiz',
    body: 'Get a recommendation asks about experience, days, goal, and equipment. LiftBig matches plans from that quiz. You can resume a quiz in progress.',
  ),
  (
    title: 'Rest timer',
    body: 'The timer button next to Done starts rest. Done starts it only when Settings has that switch on. Long-press the timer button to set that lift’s rest. Average rest lives in Settings.',
  ),
  (
    title: 'Progress',
    body: 'Progress charts working sets over time, records, Up Next goals, and achievements. Warmup sets stay in the log and do not move those numbers.',
  ),
  (
    title: 'Settings and themes',
    body: 'Settings holds units, logging switches, rest alerts, reminders, tools, and Appearance. Free themes are always available. LiftBig Pro unlocks extra themes.',
  ),
  (
    title: 'Backup',
    body: 'Export a JSON backup from Settings before a reinstall, then import that file after. Deleting the app deletes the journal on this phone.',
  ),
  (
    title: 'Offline use',
    body: 'Logging works with no service. The journal stays on this phone.',
  ),
  (
    title: 'Optional sync',
    body: 'Sync stays off until you sign in and turn it on in Settings. The journal still works offline. When sync is on, it copies days when you are signed in and online.',
  ),
];

class HelpPage extends StatelessWidget {
  const HelpPage({super.key});

  @override
  Widget build(BuildContext context) {
    final colors = context.liftBig;
    final patterned = colors.backdrop != LiftBigBackdrop.none;
    return LiftBigRouteUnderlay(
      child: Scaffold(
        backgroundColor: colors.background,
        appBar: AppBar(
          title: const Text('How LiftBig works'),
          backgroundColor: colors.background,
          surfaceTintColor: Colors.transparent,
          forceMaterialTransparency: patterned,
        ),
        body: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            Text(
              'Short answers for logging, plans, rest, Progress, Settings, backup, and sync.',
              style: TextStyle(color: colors.muted, height: 1.4),
            ),
            const SizedBox(height: 16),
            for (final topic in liftBigHelpTopics)
              LiftBigSectionCard(
                title: topic.title,
                children: [
                  Text(
                    topic.body,
                    style: TextStyle(color: colors.foreground, height: 1.4),
                  ),
                  const SizedBox(height: 6),
                ],
              ),
          ],
        ),
      ),
    );
  }
}
