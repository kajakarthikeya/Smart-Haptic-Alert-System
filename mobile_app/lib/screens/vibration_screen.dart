import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../models/sound_category.dart';
import '../services/app_state_service.dart';
import '../utils/vibration_patterns.dart';
import '../widgets/priority_indicator.dart';

/// Screen 4: Vibration Settings
/// Allows users to enable/disable vibration feedback, test customized vibration patterns,
/// and adjust pulse duration multiplier.
class VibrationScreen extends StatefulWidget {
  const VibrationScreen({super.key});

  @override
  State<VibrationScreen> createState() => _VibrationScreenState();
}

class _VibrationScreenState extends State<VibrationScreen> {
  String? _currentlyTestingSoundId;

  Future<void> _handleTestPattern(AppStateService appState, String soundId) async {
    setState(() => _currentlyTestingSoundId = soundId);
    await appState.testVibration(soundId);
    if (mounted) {
      setState(() => _currentlyTestingSoundId = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final appState = context.watch<AppStateService>();
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'Vibration Settings',
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.all(16.0),
        children: [
          // Master Vibration Toggle Card
          Card(
            elevation: 2,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: appState.isVibrationEnabled
                          ? const Color(0xFF10B981).withValues(alpha: 0.18)
                          : Colors.grey.withValues(alpha: 0.18),
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Icon(
                      appState.isVibrationEnabled
                          ? Icons.vibration_rounded
                          : Icons.do_not_disturb_on_rounded,
                      color: appState.isVibrationEnabled
                          ? const Color(0xFF10B981)
                          : Colors.grey,
                      size: 28,
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Haptic Alerts',
                          style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          appState.isVibrationEnabled
                              ? 'Built-in phone vibration motor active'
                              : 'Vibration feedback disabled',
                          style: TextStyle(
                            fontSize: 12,
                            color: isDark ? Colors.grey[400] : Colors.grey[600],
                          ),
                        ),
                      ],
                    ),
                  ),
                  Switch(
                    value: appState.isVibrationEnabled,
                    activeThumbColor: const Color(0xFF10B981),
                    onChanged: (val) => appState.setVibrationEnabled(val),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),

          // Duration Multiplier Slider Card
          Card(
            elevation: 1,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
            child: Padding(
              padding: const EdgeInsets.all(18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text(
                        'Vibration Pulse Duration',
                        style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                        decoration: BoxDecoration(
                          color: theme.colorScheme.primary.withValues(alpha: 0.15),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Text(
                          '${appState.durationMultiplier.toStringAsFixed(2)}x',
                          style: TextStyle(
                            fontWeight: FontWeight.bold,
                            color: theme.colorScheme.primary,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Scale the length of tactile vibration pulses to suit your sensitivity.',
                    style: TextStyle(
                      fontSize: 12,
                      color: isDark ? Colors.grey[400] : Colors.grey[600],
                    ),
                  ),
                  const SizedBox(height: 12),
                  Slider(
                    value: appState.durationMultiplier,
                    min: 0.75,
                    max: 1.5,
                    divisions: 3,
                    label: '${appState.durationMultiplier.toStringAsFixed(2)}x',
                    onChanged: appState.isVibrationEnabled
                        ? (val) => appState.setDurationMultiplier(val)
                        : null,
                  ),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text('0.75x (Short)', style: TextStyle(fontSize: 11, color: Colors.grey[500])),
                      Text('1.0x (Standard)', style: TextStyle(fontSize: 11, color: Colors.grey[500])),
                      Text('1.5x (Extended)', style: TextStyle(fontSize: 11, color: Colors.grey[500])),
                    ],
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 24),

          // Vibration Patterns Catalog & Test Triggers
          Text(
            'DISTINCT HAPTIC PATTERNS (TEST ON DEVICE)',
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w800,
              letterSpacing: 1.0,
              color: isDark ? Colors.grey[400] : Colors.grey[600],
            ),
          ),
          const SizedBox(height: 12),
          ...VibrationPatterns.allPatterns.values.map((pattern) {
            final category = SoundCategory.get(pattern.soundId);
            final isTesting = _currentlyTestingSoundId == pattern.soundId;
            return _buildPatternCard(context, pattern, category, isTesting, appState, isDark);
          }),
        ],
      ),
    );
  }

  Widget _buildPatternCard(
    BuildContext context,
    VibrationPatternData pattern,
    SoundCategory category,
    bool isTesting,
    AppStateService appState,
    bool isDark,
  ) {
    final color = category.defaultPriority.color;

    return Card(
      elevation: 2,
      margin: const EdgeInsets.only(bottom: 14),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(
          color: isTesting ? color : (isDark ? Colors.grey[800]! : Colors.grey[300]!),
          width: isTesting ? 2.0 : 1.0,
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: color.withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(category.icon, color: color, size: 24),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        pattern.soundName,
                        style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        pattern.description,
                        style: TextStyle(
                          fontSize: 12,
                          color: isDark ? Colors.grey[400] : Colors.grey[600],
                        ),
                      ),
                    ],
                  ),
                ),
                PriorityIndicator(
                  priority: category.defaultPriority,
                  fontSize: 11,
                ),
              ],
            ),
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: isDark ? Colors.black38 : Colors.grey[100],
                borderRadius: BorderRadius.circular(8),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    'Tactile rhythm: ${pattern.visualWaveform}',
                    style: TextStyle(
                      fontFamily: 'monospace',
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                      color: isDark ? Colors.tealAccent : Colors.teal[800],
                    ),
                  ),
                  Text(
                    '${pattern.timings.length ~/ 2} pulse(s)',
                    style: TextStyle(fontSize: 11, color: Colors.grey[500]),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                onPressed: (!appState.isVibrationEnabled || isTesting)
                    ? null
                    : () => _handleTestPattern(appState, pattern.soundId),
                icon: Icon(
                  isTesting ? Icons.hourglass_top_rounded : Icons.play_arrow_rounded,
                  size: 20,
                ),
                label: Text(isTesting ? 'VIBRATING PHONE...' : 'TEST VIBRATION PATTERN'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: color,
                  foregroundColor: Colors.white,
                  disabledBackgroundColor: Colors.grey.withValues(alpha: 0.2),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

