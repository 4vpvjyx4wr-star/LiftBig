import 'package:flutter/material.dart';

import '../catalog/custom_library.dart';
import '../catalog/liftbig_catalog.dart';
import '../plans/workout_shuffle.dart';

/// Stable keys users can pick for custom lifts.
const libraryIconKeys = <String>[
  'bodyweight',
  'yoga',
  'cardio',
  'dumbbell',
  'barbell',
  'machine',
  'cable',
  'sport',
  'squat',
  'hinge',
  'horizontal_press',
  'vertical_press',
  'horizontal_pull',
  'vertical_pull',
  'carry',
  'core',
  'custom',
];

String libraryIconLabel(String key) {
  return switch (key) {
    'bodyweight' => 'Bodyweight',
    'yoga' => 'Yoga / stretch',
    'cardio' => 'Cardio',
    'dumbbell' => 'Dumbbell',
    'barbell' => 'Barbell',
    'machine' => 'Machine',
    'cable' => 'Cable',
    'sport' => 'Sport',
    'squat' => 'Squat',
    'hinge' => 'Hinge',
    'horizontal_press' => 'Horizontal press',
    'vertical_press' => 'Vertical press',
    'horizontal_pull' => 'Horizontal pull',
    'vertical_pull' => 'Vertical pull',
    'carry' => 'Carry',
    'core' => 'Core',
    'custom' => 'Custom',
    _ => 'Custom',
  };
}

/// Material fallback. Barbell and cable use custom painters via [LiftTypeGlyph].
IconData libraryIconData(String? key) {
  return switch (key) {
    'bodyweight' => Icons.accessibility_new,
    'yoga' => Icons.self_improvement,
    'cardio' => Icons.favorite,
    'dumbbell' => Icons.fitness_center,
    'barbell' => Icons.fitness_center,
    'machine' => Icons.settings,
    'cable' => Icons.settings_input_component_outlined,
    'sport' => Icons.emoji_events,
    'squat' => Icons.accessibility_new,
    'hinge' => Icons.accessibility_new,
    'horizontal_press' => Icons.fitness_center,
    'vertical_press' => Icons.fitness_center,
    'horizontal_pull' => Icons.fitness_center,
    'vertical_pull' => Icons.accessibility_new,
    'carry' => Icons.work_outline,
    'core' => Icons.center_focus_strong,
    'custom' => Icons.edit_note,
    _ => Icons.fitness_center,
  };
}

bool usesCustomLiftGlyph(String? key) =>
    key == 'barbell' || key == 'cable';

/// Resolves the icon key for a library lift.
String liftTypeIconKey(LibraryLift lift) {
  final chosen = lift.iconKey?.trim();
  if (chosen != null && chosen.isNotEmpty) return chosen;

  final tags = {for (final tag in lift.tags) tag.toLowerCase()};
  if (tags.contains('yoga') ||
      tags.contains('mobility') ||
      tags.contains('stretch') ||
      tags.contains('flexibility')) {
    return 'yoga';
  }

  final cardioKey = _cardioEquipmentKey(lift);
  if (cardioKey != null) return cardioKey;
  if (lift.isCardio || tags.contains('cardio') || tags.contains('conditioning')) {
    return 'cardio';
  }

  if (liftLooksLikeSport(lift) || tags.contains('sport')) {
    return 'sport';
  }

  switch (lift.equipment.toLowerCase()) {
    case 'bodyweight':
      return 'bodyweight';
    case 'dumbbell':
    case 'dumbbells':
    case 'kettlebell':
      return 'dumbbell';
    case 'barbell':
    case 'ez bar':
    case 'trap bar':
      return 'barbell';
    case 'machine':
    case 'smith machine':
      return 'machine';
    case 'cable':
    case 'cables':
      return 'cable';
    case 'ab wheel':
    case 'abwheel':
      return 'core';
    case 'mat':
    case 'foam roller':
      return 'yoga';
    case 'treadmill':
    case 'bike':
    case 'rower':
    case 'elliptical':
    case 'stair climber':
    case 'stationary bike':
    case 'jump rope':
    case 'pool':
      return 'cardio';
    default:
      if (isCustomLibraryId(lift.id)) return 'custom';
      final equipment = lift.equipment.toLowerCase();
      if (equipment.contains('dumbbell') || equipment.contains('kettlebell')) {
        return 'dumbbell';
      }
      if (equipment.contains('barbell')) return 'barbell';
      if (equipment.contains('cable')) return 'cable';
      if (equipment.contains('machine')) return 'machine';
      if (equipment.contains('ab wheel')) return 'core';
  }

  final pattern = inferMovementPattern(lift);
  if (pattern != null) return pattern;
  return 'dumbbell';
}

IconData liftTypeIcon(LibraryLift lift) {
  final key = liftTypeIconKey(lift);
  final special = _specialEquipmentIcon(lift);
  if (special != null) return special;
  if (key == 'cardio') {
    return _cardioEquipmentIcon(lift) ?? libraryIconData(key);
  }
  return libraryIconData(key);
}

/// Renders a Material icon or a custom barbell / cable glyph.
class LiftTypeGlyph extends StatelessWidget {
  const LiftTypeGlyph({
    super.key,
    required this.iconKey,
    this.size = 20,
    this.color,
    this.materialOverride,
  });

  factory LiftTypeGlyph.forLift(
    LibraryLift lift, {
    Key? key,
    double size = 20,
    Color? color,
  }) {
    final iconKey = liftTypeIconKey(lift);
    return LiftTypeGlyph(
      key: key,
      iconKey: iconKey,
      size: size,
      color: color,
      materialOverride: _specialEquipmentIcon(lift) ??
          (iconKey == 'cardio' ? _cardioEquipmentIcon(lift) : null),
    );
  }

  final String iconKey;
  final double size;
  final Color? color;
  final IconData? materialOverride;

  @override
  Widget build(BuildContext context) {
    final paintColor = color ?? IconTheme.of(context).color ?? Colors.white;
    if (iconKey == 'barbell') {
      return SizedBox(
        width: size,
        height: size,
        child: CustomPaint(
          painter: _BarbellPainter(paintColor),
        ),
      );
    }
    if (iconKey == 'cable') {
      return SizedBox(
        width: size,
        height: size,
        child: CustomPaint(
          painter: _CablePulleyPainter(paintColor),
        ),
      );
    }
    return Icon(
      materialOverride ?? libraryIconData(iconKey),
      size: size,
      color: color,
    );
  }
}

/// True when this is real bike/cycling cardio — not "bicycle crunch".
bool _isBikeCardio(LibraryLift lift) {
  final equipment = lift.equipment.toLowerCase();
  if (equipment.contains('bike') ||
      equipment.contains('cycle') ||
      equipment == 'spin bike') {
    return true;
  }
  final name = lift.name.toLowerCase();
  if (name.contains('bicycle')) return false;
  if (name.contains('cycling') || name.contains('spin')) return true;
  return RegExp(r'\bbike\b').hasMatch(name);
}

String? _cardioEquipmentKey(LibraryLift lift) {
  final equipment = lift.equipment.toLowerCase();
  final name = lift.name.toLowerCase();
  if (_isBikeCardio(lift)) return 'cardio';
  if (equipment.contains('pool') ||
      name.contains('pool') ||
      name.contains('swim')) {
    return 'cardio';
  }
  if (equipment.contains('rower') ||
      name.contains('rower') ||
      (name.contains('rowing') && !name.contains('barbell'))) {
    return 'cardio';
  }
  if (equipment.contains('treadmill') ||
      equipment.contains('elliptical') ||
      equipment.contains('stair') ||
      equipment.contains('jump rope') ||
      name.contains('treadmill') ||
      name.contains('elliptical') ||
      name.contains('stair') ||
      name.contains('jump rope')) {
    return 'cardio';
  }
  // Running/walking cardio only when tagged as cardio — avoid "farmer's walk".
  if (lift.isCardio &&
      (name.contains('run') ||
          name.contains('jog') ||
          name.contains('walk') ||
          equipment.contains('bodyweight'))) {
    return 'cardio';
  }
  return null;
}

IconData? _specialEquipmentIcon(LibraryLift lift) {
  final equipment = lift.equipment.toLowerCase();
  final name = lift.name.toLowerCase();
  if (equipment.contains('ab wheel') || name.contains('ab wheel')) {
    return Icons.trip_origin;
  }
  return null;
}

IconData? _cardioEquipmentIcon(LibraryLift lift) {
  final equipment = lift.equipment.toLowerCase();
  final name = lift.name.toLowerCase();
  if (_isBikeCardio(lift)) return Icons.directions_bike;
  if (equipment.contains('rower') || name.contains('rower') || name.contains('rowing')) {
    return Icons.rowing;
  }
  if (equipment.contains('pool') || name.contains('pool') || name.contains('swim')) {
    return Icons.pool;
  }
  if (name.contains('run') ||
      name.contains('jog') ||
      name.contains('treadmill') ||
      name.contains('walk') ||
      equipment.contains('treadmill') ||
      equipment.contains('elliptical') ||
      equipment.contains('stair') ||
      name.contains('elliptical') ||
      name.contains('stair') ||
      name.contains('jump rope')) {
    return Icons.directions_run;
  }
  if (_cardioEquipmentKey(lift) != null || lift.isCardio) {
    return Icons.favorite;
  }
  return null;
}

/// Best-effort movement pattern from the lift name, tags, and muscle groups.
String? inferMovementPattern(LibraryLift lift) {
  final name = lift.name.toLowerCase();
  final tags = {for (final tag in lift.tags) tag.toLowerCase()};
  final muscles = {
    for (final group in lift.muscleGroups) group.toLowerCase(),
  };

  if (_matchesAny(name, const [
        'farmer',
        'carry',
        'suitcase carry',
        'yoke',
        'waiters walk',
        "waiter's walk",
      ]) ||
      tags.contains('carry')) {
    return 'carry';
  }

  if (_matchesAny(name, const [
        'pull-up',
        'pull up',
        'chin-up',
        'chin up',
        'pulldown',
        'pull-down',
        'lat pulldown',
        'lat pull',
      ]) ||
      (tags.contains('pull') &&
          (name.contains('down') || name.contains('up')))) {
    return 'vertical_pull';
  }

  if (_matchesAny(name, const [
        'row',
        'face pull',
        'rear delt',
        'seated cable row',
      ])) {
    return 'horizontal_pull';
  }

  if (_matchesAny(name, const [
        'overhead press',
        'shoulder press',
        'military press',
        'push press',
        'ohp',
        'arnold press',
        'landmine press',
      ]) ||
      (tags.contains('push') && muscles.contains('shoulders'))) {
    return 'vertical_press';
  }

  if (_matchesAny(name, const [
        'bench',
        'push-up',
        'push up',
        'pushup',
        'chest press',
        'floor press',
        'dip',
      ])) {
    return 'horizontal_press';
  }

  if (_matchesAny(name, const [
        'deadlift',
        'rdl',
        'romanian',
        'good morning',
        'hip hinge',
        'kettlebell swing',
        'swing',
        'hip thrust',
        'back extension',
        'hyperextension',
      ])) {
    return 'hinge';
  }

  if (_matchesAny(name, const [
        'squat',
        'lunge',
        'split squat',
        'step-up',
        'step up',
        'leg press',
        'hack squat',
      ])) {
    return 'squat';
  }

  if (muscles.contains('core') ||
      lift.isCore ||
      _matchesAny(name, const [
        'plank',
        'crunch',
        'sit-up',
        'sit up',
        'ab wheel',
        'dead bug',
        'pallof',
        'russian twist',
      ])) {
    return 'core';
  }

  if (tags.contains('push') &&
      (muscles.contains('chest') || muscles.contains('triceps'))) {
    return 'horizontal_press';
  }
  if (tags.contains('pull') &&
      (muscles.contains('back') || muscles.contains('lats'))) {
    return 'horizontal_pull';
  }
  if (tags.contains('legs') &&
      (muscles.contains('quads') || muscles.contains('glutes'))) {
    return 'squat';
  }

  return null;
}

bool _matchesAny(String haystack, List<String> needles) {
  for (final needle in needles) {
    if (haystack.contains(needle)) return true;
  }
  return false;
}

class _BarbellPainter extends CustomPainter {
  _BarbellPainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final stroke = Paint()
      ..color = color
      ..strokeWidth = size.width * 0.07
      ..strokeCap = StrokeCap.round
      ..style = PaintingStyle.stroke;
    final fill = Paint()
      ..color = color
      ..style = PaintingStyle.fill;

    final cy = size.height * 0.5;
    canvas.drawLine(
      Offset(size.width * 0.05, cy),
      Offset(size.width * 0.95, cy),
      stroke,
    );

    void plate(double cx, double widthFactor, double heightFactor) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromCenter(
            center: Offset(cx, cy),
            width: size.width * widthFactor,
            height: size.height * heightFactor,
          ),
          Radius.circular(size.width * 0.02),
        ),
        fill,
      );
    }

    // Largest plates toward the center; smaller plates on the outer ends.
    plate(size.width * 0.30, 0.11, 0.72);
    plate(size.width * 0.19, 0.08, 0.48);
    plate(size.width * 0.70, 0.11, 0.72);
    plate(size.width * 0.81, 0.08, 0.48);
  }

  @override
  bool shouldRepaint(covariant _BarbellPainter oldDelegate) =>
      oldDelegate.color != color;
}

class _CablePulleyPainter extends CustomPainter {
  _CablePulleyPainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final stroke = Paint()
      ..color = color
      ..strokeWidth = size.width * 0.075
      ..strokeCap = StrokeCap.round
      ..style = PaintingStyle.stroke;
    final fill = Paint()
      ..color = color
      ..style = PaintingStyle.fill;

    // Pulley sits low (flipped vs prior top-heavy layout) with cable rising
    // over the wheel and a hanging handle below — reads as a cable stack.
    final pulley = Offset(size.width * 0.5, size.height * 0.42);
    final radius = size.width * 0.22;
    canvas.drawCircle(pulley, radius, stroke);
    canvas.drawCircle(pulley, radius * 0.62, stroke);
    canvas.drawCircle(pulley, radius * 0.22, fill);

    // Cable over the top of the pulley, then down both sides.
    final top = Offset(pulley.dx, pulley.dy - radius);
    canvas.drawLine(
      Offset(size.width * 0.18, size.height * 0.12),
      top,
      stroke,
    );
    canvas.drawLine(
      top,
      Offset(size.width * 0.5, size.height * 0.78),
      stroke,
    );

    // Handle / attachment
    canvas.drawLine(
      Offset(size.width * 0.30, size.height * 0.78),
      Offset(size.width * 0.70, size.height * 0.78),
      stroke,
    );
    canvas.drawLine(
      Offset(size.width * 0.30, size.height * 0.78),
      Offset(size.width * 0.30, size.height * 0.88),
      stroke,
    );
    canvas.drawLine(
      Offset(size.width * 0.70, size.height * 0.78),
      Offset(size.width * 0.70, size.height * 0.88),
      stroke,
    );
  }

  @override
  bool shouldRepaint(covariant _CablePulleyPainter oldDelegate) =>
      oldDelegate.color != color;
}
