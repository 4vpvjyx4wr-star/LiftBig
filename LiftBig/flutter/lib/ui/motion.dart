import 'package:flutter/animation.dart';

/// Shared durations and curves so every sheet, card, and list moves alike.
abstract final class LiftBigMotion {
  static const quick = Duration(milliseconds: 160);
  static const medium = Duration(milliseconds: 240);
  static const slow = Duration(milliseconds: 380);

  /// Most movement: starts fast and settles without overshoot.
  static const standard = Curves.easeOutCubic;

  /// Things entering the screen.
  static const enter = Curves.easeOutQuart;

  /// Things leaving the screen.
  static const exit = Curves.easeInCubic;
}
