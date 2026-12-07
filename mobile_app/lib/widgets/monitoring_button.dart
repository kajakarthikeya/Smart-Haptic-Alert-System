import 'package:flutter/material.dart';

/// Energy-efficient, high-contrast accessible button for starting and stopping
/// environmental sound monitoring without draining smartphone battery.
class MonitoringButton extends StatelessWidget {
  final bool isMonitoring;
  final VoidCallback onPressed;

  const MonitoringButton({
    super.key,
    required this.isMonitoring,
    required this.onPressed,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    const activeColor = Color(0xFF10B981); // Emerald Green
    const stopColor = Color(0xFFEF4444);   // Crimson Red
    final idleColor = theme.colorScheme.primary;

    return AnimatedContainer(
      duration: const Duration(milliseconds: 300),
      curve: Curves.easeInOut,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(32),
        boxShadow: [
          BoxShadow(
            color: (isMonitoring ? activeColor : idleColor).withValues(alpha: 0.35),
            blurRadius: isMonitoring ? 18 : 8,
            spreadRadius: isMonitoring ? 3 : 1,
          ),
        ],
      ),
      child: ElevatedButton(
        onPressed: onPressed,
        style: ElevatedButton.styleFrom(
          backgroundColor: isMonitoring ? stopColor : idleColor,
          foregroundColor: Colors.white,
          padding: EdgeInsets.symmetric(
            horizontal: MediaQuery.sizeOf(context).width < 360 ? 22 : 32,
            vertical: 18,
          ),
          elevation: 0,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(32),
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              isMonitoring ? Icons.stop_circle_rounded : Icons.mic_rounded,
              size: 26,
            ),
            const SizedBox(width: 10),
            Flexible(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  isMonitoring ? 'STOP MONITORING' : 'START MONITORING',
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 1.0,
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
