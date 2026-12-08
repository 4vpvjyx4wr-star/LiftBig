import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../catalog/liftbig_catalog.dart';
import '../plans/workout_shuffle.dart';
import '../theme.dart';
import 'keyboard_dismiss.dart';
import 'liftbig_sheet.dart';
import 'motion.dart';
/// Opens the Plans-tab shuffle sheet that can log today's workout.
Future<void> showWorkoutShuffleSheet(
  BuildContext context, {
  required LiftBigCatalog catalog,
  required Set<String> Function() equipment,
  required Set<String> Function() focus,
  required bool Function() includeCardio,
  required bool Function() includeSports,
  required int Function() minutes,
  required TextEditingController liftSeconds,
  required TextEditingController restSeconds,
  required ShuffledWorkout? Function() shuffled,
  required String? Function() shuffleNote,
  required void Function(String equipment, bool selected) onEquipmentChanged,
  required void Function(String focus, bool selected) onFocusChanged,
  required ValueChanged<bool> onIncludeCardioChanged,
  required ValueChanged<bool> onIncludeSportsChanged,
  required ValueChanged<int> onMinutesChanged,
  required VoidCallback onShuffle,
  required Future<void> Function(CatalogWorkout workout, String? planName)
      onLogWorkout,
}) {
  return showLiftBigSheet<void>(
    context,
    builder: (context) => SizedBox(
      height: liftBigPreferredHeight(context, 0.92),
      child: StatefulBuilder(
        builder: (context, refreshSheet) {
          void refresh() => refreshSheet(() {});
          return WorkoutShuffleForm(
            catalog: catalog,
            equipment: equipment(),
            focus: focus(),
            includeCardio: includeCardio(),
            includeSports: includeSports(),
            minutes: minutes(),
            liftSeconds: liftSeconds,
            restSeconds: restSeconds,
            shuffled: shuffled(),
            shuffleNote: shuffleNote(),
            onEquipmentChanged: (type, selected) {
              onEquipmentChanged(type, selected);
              refresh();
            },
            onFocusChanged: (type, selected) {
              onFocusChanged(type, selected);
              refresh();
            },
            onIncludeCardioChanged: (value) {
              onIncludeCardioChanged(value);
              refresh();
            },
            onIncludeSportsChanged: (value) {
              onIncludeSportsChanged(value);
              refresh();
            },
            onMinutesChanged: (value) {
              onMinutesChanged(value);
              refresh();
            },
            onShuffle: () {
              onShuffle();
              refresh();
            },
            applyLabel: 'Log This Workout Today',
            onApply: shuffled() == null
                ? null
                : () async {
                    final workout = shuffled()!;
                    await onLogWorkout(
                      catalogWorkoutFromShuffle(workout),
                      null,
                    );
                    if (context.mounted) Navigator.pop(context);
                  },
          );
        },
      ),
    ),
  );
}

/// Nested shuffle for Build Your Own Plan — returns the shuffled lifts.
Future<ShuffledWorkout?> showDayShuffleSheet(
  BuildContext context, {
  required LiftBigCatalog catalog,
}) {
  final equipment = <String>{};
  final focus = <String>{};
  var includeCardio = false;
  var includeSports = false;
  var minutes = 45;
  final liftSeconds = TextEditingController(text: '60');
  final restSeconds = TextEditingController(text: '60');
  ShuffledWorkout? shuffled;
  String? note;

  return showLiftBigSheet<ShuffledWorkout>(
    context,
    builder: (context) => SizedBox(
      height: liftBigPreferredHeight(context, 0.92),
      child: StatefulBuilder(
        builder: (context, setSheet) {
          return WorkoutShuffleForm(
            catalog: catalog,
            equipment: equipment,
            focus: focus,
            includeCardio: includeCardio,
            includeSports: includeSports,
            minutes: minutes,
            liftSeconds: liftSeconds,
            restSeconds: restSeconds,
            shuffled: shuffled,
            shuffleNote: note,
            onEquipmentChanged: (type, selected) {
              setSheet(() {
                if (selected) {
                  equipment.add(type);
                } else {
                  equipment.remove(type);
                }
              });
            },
            onFocusChanged: (type, selected) {
              setSheet(() {
                if (selected) {
                  focus.add(type);
                } else {
                  focus.remove(type);
                }
              });
            },
            onIncludeCardioChanged: (value) {
              setSheet(() {
                includeCardio = value;
                if (!value) equipment.removeWhere(cardioGear.contains);
              });
            },
            onIncludeSportsChanged: (value) {
              setSheet(() {
                includeSports = value;
                if (!value) equipment.removeWhere(sportsGear.contains);
              });
            },
            onMinutesChanged: (value) => setSheet(() => minutes = value),
            onShuffle: () {
              setSheet(() {
                final workout = buildShuffledWorkout(
                  catalog.lifts,
                  ShuffleRequest(
                    equipment: equipment.toList(),
                    focus: focus.toList(),
                    includeCardio: includeCardio,
                    includeSports: includeSports,
                    targetMinutes: minutes,
                    secondsPerLift: int.tryParse(liftSeconds.text) ?? 60,
                    secondsPerRest: int.tryParse(restSeconds.text) ?? 60,
                  ),
                );
                shuffled = workout.lifts.isEmpty ? null : workout;
                note = workout.lifts.isEmpty
                    ? 'No lifts match. Pick at least one kind of equipment, or loosen the focus.'
                    : null;
              });
            },
            applyLabel: 'Add to this day',
            onApply: shuffled == null
                ? null
                : () => Navigator.pop(context, shuffled),
          );
        },
      ),
    ),
  ).whenComplete(() {
    liftSeconds.dispose();
    restSeconds.dispose();
  });
}

CatalogWorkout catalogWorkoutFromShuffle(ShuffledWorkout shuffledWorkout) {
  return CatalogWorkout(
    id: 'shuffle',
    name: 'Shuffled workout',
    folderId: null,
    notes: '',
    lifts: [
      for (final lift in shuffledWorkout.lifts)
        CatalogLift(
          name: lift.name,
          libraryId: lift.id,
          isCardio: lift.isCardio,
          isCore: lift.isCore,
          isCircuit: false,
          targetDuration: lift.isCardio ? '30' : null,
          sets: lift.isCardio
              ? const [CatalogSet(reps: '30', weight: '')]
              : const [
                  CatalogSet(reps: '8-12', weight: ''),
                  CatalogSet(reps: '8-12', weight: ''),
                  CatalogSet(reps: '8-12', weight: ''),
                ],
        ),
    ],
  );
}

/// Shared shuffle form used by Plans and Build Your Own Plan.
class WorkoutShuffleForm extends StatelessWidget {
  const WorkoutShuffleForm({
    super.key,
    required this.catalog,
    required this.equipment,
    required this.focus,
    required this.includeCardio,
    required this.includeSports,
    required this.minutes,
    required this.liftSeconds,
    required this.restSeconds,
    required this.shuffled,
    required this.shuffleNote,
    required this.onEquipmentChanged,
    required this.onFocusChanged,
    required this.onIncludeCardioChanged,
    required this.onIncludeSportsChanged,
    required this.onMinutesChanged,
    required this.onShuffle,
    required this.applyLabel,
    required this.onApply,
    this.embedded = false,
  });

  final LiftBigCatalog catalog;
  final Set<String> equipment;
  final Set<String> focus;
  final bool includeCardio;
  final bool includeSports;
  final int minutes;
  final TextEditingController liftSeconds;
  final TextEditingController restSeconds;
  final ShuffledWorkout? shuffled;
  final String? shuffleNote;
  final void Function(String equipment, bool selected) onEquipmentChanged;
  final void Function(String focus, bool selected) onFocusChanged;
  final ValueChanged<bool> onIncludeCardioChanged;
  final ValueChanged<bool> onIncludeSportsChanged;
  final ValueChanged<int> onMinutesChanged;
  final VoidCallback onShuffle;
  final String applyLabel;
  final VoidCallback? onApply;

  /// When true, skips the outer title and nests inside another scroll view.
  final bool embedded;

  @override
  Widget build(BuildContext context) {
    final colors = context.liftBig;
    final cardioTypes =
        gearPresentInCatalog(cardioGear, catalog.equipmentTypes);
    final sportsTypes =
        gearPresentInCatalog(sportsGear, catalog.equipmentTypes);

    final children = <Widget>[
      if (!embedded) ...[
        Text(
          'Workout Shuffle',
          style: TextStyle(
            fontSize: 22,
            fontWeight: FontWeight.w800,
            color: colors.foreground,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          'What you have, what you want to train, how long you have, and how long each lift and rest takes.',
          style: TextStyle(color: colors.muted, height: 1.35),
        ),
        const SizedBox(height: 14),
      ],
          _ShuffleSection(
            title: 'Equipment',
            child: _GearChips(
              types: strengthGearChoices(catalog.equipmentTypes),
              selected: equipment,
              onChanged: onEquipmentChanged,
            ),
          ),
          const SizedBox(height: 8),
          _ToggleReveal(
            title: 'Include Cardio',
            value: includeCardio,
            onChanged: onIncludeCardioChanged,
            revealed: includeCardio && cardioTypes.isNotEmpty
                ? _GearChips(
                    types: cardioTypes,
                    selected: equipment,
                    onChanged: onEquipmentChanged,
                  )
                : null,
          ),
          _ToggleReveal(
            title: 'Include Sports',
            value: includeSports,
            onChanged: onIncludeSportsChanged,
            revealed: includeSports && sportsTypes.isNotEmpty
                ? _GearChips(
                    types: sportsTypes,
                    selected: equipment,
                    onChanged: onEquipmentChanged,
                  )
                : null,
          ),
          const SizedBox(height: 8),
          _ShuffleSection(
            title: 'Focus',
            child: Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final focusKey in [
                  ...shuffleFocusPatterns,
                  ...muscleGroupLabels.keys,
                ])
                  FilterChip(
                    label: Text(
                      focusKey == 'push' ||
                              focusKey == 'pull' ||
                              focusKey == 'legs'
                          ? focusKey[0].toUpperCase() + focusKey.substring(1)
                          : muscleGroupLabels[focusKey] ?? focusKey,
                    ),
                    selected: focus.contains(focusKey),
                    onSelected: (selected) =>
                        onFocusChanged(focusKey, selected),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          _ShuffleSection(
            title: 'Time You Have',
            child: Wrap(
              spacing: 8,
              children: [
                for (final option in [30, 45, 60, 90])
                  ChoiceChip(
                    label: Text('$option min'),
                    selected: minutes == option,
                    onSelected: (_) => onMinutesChanged(option),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: TextField(
                  controller: liftSeconds,
                  keyboardType: TextInputType.number,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  decoration: const InputDecoration(
                    labelText: 'Seconds per Lift',
                    isDense: true,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: TextField(
                  controller: restSeconds,
                  keyboardType: TextInputType.number,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                  decoration: const InputDecoration(
                    labelText: 'Seconds per Rest',
                    isDense: true,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          FilledButton.icon(
            onPressed: onShuffle,
            style: FilledButton.styleFrom(
              minimumSize: const Size.fromHeight(48),
              textStyle: const TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w800,
              ),
            ),
            icon: const Icon(Icons.shuffle),
            label: const Text('Workout Shuffle'),
          ),
          if (shuffleNote != null) ...[
            const SizedBox(height: 8),
            Text(
              shuffleNote!,
              style: TextStyle(color: colors.primary, height: 1.35),
            ),
          ],
          if (shuffled != null) ...[
            const SizedBox(height: 14),
            Text(
              'About ${shuffled!.minutes} min · ${shuffled!.lifts.length} lifts',
              style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16),
            ),
            const SizedBox(height: 6),
            for (final lift in shuffled!.lifts)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: colors.cardInner,
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: colors.border),
                  ),
                  child: ListTile(
                    title: Text(
                      lift.name,
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                    subtitle: Text(
                      lift.isCardio ? '30 min' : '3 sets · 8-12',
                      style: TextStyle(color: colors.muted),
                    ),
                  ),
                ),
              ),
            const SizedBox(height: 4),
            OutlinedButton(
              onPressed: onApply,
              style: OutlinedButton.styleFrom(
                minimumSize: const Size.fromHeight(48),
                foregroundColor: colors.primary,
                side: BorderSide(color: colors.border),
                textStyle: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w800,
                ),
              ),
              child: Text(applyLabel),
            ),
          ],
    ];

    final list = ListView(
      shrinkWrap: embedded,
      physics: embedded ? const NeverScrollableScrollPhysics() : null,
      padding: embedded
          ? EdgeInsets.zero
          : const EdgeInsets.fromLTRB(16, 8, 16, 24),
      children: children,
    );

    if (embedded) return list;
    return KeyboardDismiss(fill: false, child: list);
  }
}

class _ShuffleSection extends StatelessWidget {
  const _ShuffleSection({required this.title, required this.child});

  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final colors = context.liftBig;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: colors.card,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: colors.border),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              title,
              style: TextStyle(
                fontWeight: FontWeight.w800,
                color: colors.primary,
                fontSize: 15,
              ),
            ),
            const SizedBox(height: 8),
            child,
          ],
        ),
      ),
    );
  }
}

class _ToggleReveal extends StatelessWidget {
  const _ToggleReveal({
    required this.title,
    required this.value,
    required this.onChanged,
    required this.revealed,
  });

  final String title;
  final bool value;
  final ValueChanged<bool> onChanged;
  final Widget? revealed;

  @override
  Widget build(BuildContext context) {
    final colors = context.liftBig;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: colors.card,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: colors.border),
        ),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(6, 2, 6, 6),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SwitchListTile(
                contentPadding: const EdgeInsets.symmetric(horizontal: 8),
                title: Text(
                  title,
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                value: value,
                activeThumbColor: colors.primary,
                onChanged: onChanged,
              ),
              AnimatedSize(
                duration: LiftBigMotion.quick,
                curve: LiftBigMotion.standard,
                alignment: Alignment.topCenter,
                child: revealed == null
                    ? const SizedBox(width: double.infinity)
                    : Padding(
                        padding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
                        child: revealed,
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _GearChips extends StatelessWidget {
  const _GearChips({
    required this.types,
    required this.selected,
    required this.onChanged,
  });

  final List<String> types;
  final Set<String> selected;
  final void Function(String equipment, bool selected) onChanged;

  @override
  Widget build(BuildContext context) {
    if (types.isEmpty) return const SizedBox.shrink();
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (final equipmentType in types)
          FilterChip(
            label: Text(equipmentType),
            selected: selected.contains(equipmentType),
            onSelected: (isSelected) => onChanged(equipmentType, isSelected),
          ),
      ],
    );
  }
}
