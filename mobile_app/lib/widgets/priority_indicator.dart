import 'package:flutter/material.dart';
import '../models/sound_category.dart';

/// Reusable high-contrast priority badge indicator for hearing-impaired accessibility.
class PriorityIndicator extends StatelessWidget {
  final AlertPriority priority;
  final bool showIcon;
  final double fontSize;

  const PriorityIndicator({
    super.key,
    required this.priority,
    this.showIcon = true,
    this.fontSize = 12.0,
  });

  @override
  Widget build(BuildContext context) {
    final color = priority.color;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.18),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: color,
          width: 1.5,
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (showIcon) ...[
            Icon(
              priority.icon,
              size: fontSize + 2,
              color: color,
            ),
            const SizedBox(width: 5),
          ],
          Text(
            priority.displayName.toUpperCase(),
            style: TextStyle(
              color: color,
              fontWeight: FontWeight.bold,
              fontSize: fontSize,
              letterSpacing: 0.6,
            ),
          ),
        ],
      ),
    );
  }
}

