import 'package:flutter/material.dart';

import '../theme.dart';

/// Titled card shared by Settings and Progress.
class LiftBigSectionCard extends StatelessWidget {
  const LiftBigSectionCard({
    super.key,
    required this.title,
    required this.children,
    this.trailing,
    this.dense = false,
  });

  final String title;
  final List<Widget> children;
  final Widget? trailing;
  final bool dense;

  @override
  Widget build(BuildContext context) {
    final palette = context.liftBig;
    return Padding(
      padding: EdgeInsets.only(bottom: dense ? 0 : 16),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: palette.card,
          borderRadius: BorderRadius.circular(dense ? 14 : 16),
          border: Border.all(color: palette.border),
        ),
        child: Material(
          type: MaterialType.transparency,
          child: Padding(
            padding: EdgeInsets.fromLTRB(
              16,
              dense ? 10 : 14,
              16,
              dense ? 8 : 10,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        title,
                        style: TextStyle(
                          fontSize: dense ? 18 : 24,
                          fontWeight: FontWeight.w800,
                          color: palette.primary,
                        ),
                      ),
                    ),
                    ?trailing,
                  ],
                ),
                SizedBox(height: dense ? 4 : 6),
                ...children,
              ],
            ),
          ),
        ),
      ),
    );
  }
}
