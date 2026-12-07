import 'package:flutter/material.dart';
import '../models/operating_mode.dart';

/// Interactive selector that clearly highlights the currently active operating mode.
class ModeSelector extends StatelessWidget {
  final OperatingMode currentMode;
  final ValueChanged<OperatingMode> onModeSelected;

  const ModeSelector({
    super.key,
    required this.currentMode,
    required this.onModeSelected,
  });

  @override
  Widget build(BuildContext context) {
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: OperatingMode.values.map((mode) {
          final isSelected = mode == currentMode;
          return Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4.0),
              child: _buildModeCard(context, mode, isSelected),
            ),
          );
        }).toList(),
      ),
    );
  }

  Widget _buildModeCard(BuildContext context, OperatingMode mode, bool isSelected) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    final selectedBg = theme.colorScheme.primary.withValues(alpha: isDark ? 0.25 : 0.12);
    final selectedBorder = theme.colorScheme.primary;

    return InkWell(
      onTap: () => onModeSelected(mode),
      borderRadius: BorderRadius.circular(16),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 250),
        curve: Curves.easeInOut,
        padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 8),
        decoration: BoxDecoration(
          color: isSelected ? selectedBg : (isDark ? const Color(0xFF1E293B) : Colors.white),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: isSelected ? selectedBorder : (isDark ? Colors.grey[800]! : Colors.grey[300]!),
            width: isSelected ? 2.5 : 1.0,
          ),
          boxShadow: isSelected
              ? [
                  BoxShadow(
                    color: selectedBorder.withValues(alpha: 0.25),
                    blurRadius: 8,
                    offset: const Offset(0, 2),
                  ),
                ]
              : null,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              mode.icon,
              size: 26,
              color: isSelected ? selectedBorder : (isDark ? Colors.grey[400] : Colors.grey[600]),
            ),
            const SizedBox(height: 6),
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                mode.displayName.replaceAll(' Mode', ''),
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: isSelected ? FontWeight.w800 : FontWeight.w600,
                  color: isSelected ? selectedBorder : (isDark ? Colors.white : Colors.black87),
                ),
              ),
            ),
            const SizedBox(height: 4),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              decoration: BoxDecoration(
                color: isSelected
                    ? selectedBorder.withValues(alpha: 0.2)
                    : (isDark ? Colors.black26 : Colors.grey[200]),
                borderRadius: BorderRadius.circular(8),
              ),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  isSelected ? 'ACTIVE' : 'SELECT',
                  style: TextStyle(
                    fontSize: 9,
                    fontWeight: FontWeight.bold,
                    letterSpacing: 0.5,
                    color: isSelected ? selectedBorder : Colors.grey[500],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

