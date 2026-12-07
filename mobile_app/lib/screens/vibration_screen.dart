import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../models/custom_sound_alert.dart';
import '../models/sound_category.dart';
import '../services/app_state_service.dart';
import '../services/vibration_manager.dart';
import '../utils/vibration_patterns.dart';
import '../widgets/custom_sound_sheet.dart';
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
  bool _isDiagnosticTesting = false;
  String? _lastTestStatus;

  Future<void> _handleTestPattern(AppStateService appState, String soundId) async {
    setState(() {
      _currentlyTestingSoundId = soundId;
      _lastTestStatus = null;
    });
    final result = await appState.testVibration(soundId);
    if (!mounted) return;
    setState(() => _lastTestStatus = '${result.soundId}: ${result.message}');
    if (result.success && result.durationMs > 0) {
      await Future.delayed(Duration(milliseconds: result.durationMs.clamp(100, 3000)));
    }
    if (mounted) {
      setState(() => _currentlyTestingSoundId = null);
    }
  }

  Future<void> _handleDiagnosticMotorTest(
    AppStateService appState, {
    String mode = 'repeated',
  }) async {
    setState(() {
      _isDiagnosticTesting = true;
      _lastTestStatus = null;
    });
    final VibrationResult result;
    if (mode == 'short') {
      result = await appState.vibrationManager.testShortVibration();
    } else if (mode == 'long') {
      result = await appState.vibrationManager.testLongVibration();
    } else {
      result = await appState.triggerDiagnosticVibration();
    }
    if (!mounted) return;
    setState(() {
      _lastTestStatus = result.success
          ? 'Motor OK (${result.backendUsed}, ${result.durationMs}ms)'
          : 'Motor Test Failed: ${result.message}';
    });
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(_lastTestStatus!),
        backgroundColor: result.success ? const Color(0xFF10B981) : const Color(0xFFD32F2F),
        duration: const Duration(seconds: 2),
      ),
    );
    await Future.delayed(Duration(milliseconds: result.durationMs.clamp(300, 1500)));
    if (mounted) {
      setState(() => _isDiagnosticTesting = false);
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
                  const SizedBox(width: 8),
                  Switch(
                    value: appState.isVibrationEnabled,
                    activeThumbColor: const Color(0xFF10B981),
                    onChanged: (val) => appState.setVibrationEnabled(val),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),

          // Manual Hardware Vibration Motor Verification (Test A)
          Card(
            elevation: 1,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Expanded(
                        child: Text(
                          'Hardware Motor Verification',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        appState.hasVibratorHardware ? 'MOTOR DETECTED' : 'NO MOTOR',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w800,
                          color: appState.hasVibratorHardware ? const Color(0xFF10B981) : Colors.red,
                        ),
                      ),
                    ],
                  ),
                  if (_lastTestStatus != null) ...[
                    const SizedBox(height: 6),
                    Text(
                      _lastTestStatus!,
                      style: TextStyle(
                        fontSize: 12,
                        color: isDark ? Colors.tealAccent : Colors.teal[800],
                      ),
                    ),
                  ],
                  const SizedBox(height: 10),
                  ElevatedButton.icon(
                    onPressed: _isDiagnosticTesting
                        ? null
                        : () => _handleDiagnosticMotorTest(appState, mode: 'repeated'),
                    icon: Icon(
                      _isDiagnosticTesting ? Icons.hourglass_top_rounded : Icons.build_circle_outlined,
                    ),
                    label: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        _isDiagnosticTesting ? 'TESTING MOTOR...' : 'TEST PHONE VIBRATION MOTOR',
                      ),
                    ),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: theme.colorScheme.primary,
                      foregroundColor: Colors.white,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton(
                          style: OutlinedButton.styleFrom(
                            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 10),
                          ),
                          onPressed: _isDiagnosticTesting
                              ? null
                              : () => _handleDiagnosticMotorTest(appState, mode: 'short'),
                          child: const FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text('Short (200ms)', style: TextStyle(fontSize: 12)),
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: OutlinedButton(
                          style: OutlinedButton.styleFrom(
                            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 10),
                          ),
                          onPressed: _isDiagnosticTesting
                              ? null
                              : () => _handleDiagnosticMotorTest(appState, mode: 'long'),
                          child: const FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text('Long (1.0s)', style: TextStyle(fontSize: 12)),
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: OutlinedButton(
                          style: OutlinedButton.styleFrom(
                            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 10),
                          ),
                          onPressed: _isDiagnosticTesting
                              ? null
                              : () => _handleDiagnosticMotorTest(appState, mode: 'repeated'),
                          child: const FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text('Repeated', style: TextStyle(fontSize: 12)),
                          ),
                        ),
                      ),
                    ],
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
                      const Expanded(
                        child: Text(
                          'Vibration Pulse Duration',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
                        ),
                      ),
                      const SizedBox(width: 8),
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
                      Flexible(
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text('0.75x (Short)', style: TextStyle(fontSize: 11, color: Colors.grey[500])),
                        ),
                      ),
                      const SizedBox(width: 4),
                      Flexible(
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text('1.0x (Standard)', style: TextStyle(fontSize: 11, color: Colors.grey[500])),
                        ),
                      ),
                      const SizedBox(width: 4),
                      Flexible(
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text('1.5x (Extended)', style: TextStyle(fontSize: 11, color: Colors.grey[500])),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 24),

          // Custom User-Defined Sound Alerts Section
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Text(
                  'CUSTOM SOUND ALERTS',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 1.0,
                    color: isDark ? Colors.grey[400] : Colors.grey[600],
                  ),
                ),
              ),
              const SizedBox(width: 8),
              FilledButton.tonalIcon(
                onPressed: () => showCustomSoundEditor(context),
                icon: const Icon(Icons.add_rounded, size: 18),
                label: const Text('Add Sound', style: TextStyle(fontSize: 12)),
                style: FilledButton.styleFrom(
                  visualDensity: VisualDensity.compact,
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          if (appState.customSoundAlerts.isEmpty)
            Card(
              elevation: 0,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
                side: BorderSide(color: Colors.grey.withValues(alpha: 0.3)),
              ),
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Text(
                  'No custom sounds added yet. Tap "Add Sound" to monitor a new sound with your own vibration pattern and Low / Medium / Critical priority.',
                  style: TextStyle(
                    fontSize: 12,
                    color: isDark ? Colors.grey[400] : Colors.grey[600],
                  ),
                ),
              ),
            )
          else
            ...appState.customSoundAlerts.map(
              (custom) => _buildCustomSoundCard(context, custom, appState, isDark),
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
              crossAxisAlignment: CrossAxisAlignment.start,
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
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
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
                const SizedBox(width: 8),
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
                  Expanded(
                    child: Text(
                      'Tactile rhythm: ${pattern.visualWaveform}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontFamily: 'monospace',
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                        color: isDark ? Colors.tealAccent : Colors.teal[800],
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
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

  Widget _buildCustomSoundCard(
    BuildContext context,
    CustomSoundAlert custom,
    AppStateService appState,
    bool isDark,
  ) {
    final color = custom.priority.color;
    final waveform = CustomSoundAlert.buildVisualWaveform(custom.vibrationTimings);
    final pulses = custom.vibrationTimings.length ~/ 2;
    final isTesting = _currentlyTestingSoundId == custom.id;

    return Card(
      elevation: 2,
      margin: const EdgeInsets.only(bottom: 12),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(
          color: custom.enabled ? color.withValues(alpha: 0.45) : Colors.grey.withValues(alpha: 0.25),
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        custom.name,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'Sound: ${custom.yamnetLabel}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12,
                          color: isDark ? Colors.grey[400] : Colors.grey[600],
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                PriorityIndicator(priority: custom.priority, fontSize: 11),
              ],
            ),
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: isDark ? Colors.black38 : Colors.grey[100],
                borderRadius: BorderRadius.circular(8),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      'Rhythm: $waveform',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontFamily: 'monospace',
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                        color: isDark ? Colors.tealAccent : Colors.teal[800],
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text('$pulses pulse(s)', style: TextStyle(fontSize: 11, color: Colors.grey[500])),
                ],
              ),
            ),
            const SizedBox(height: 8),
            SizedBox(
              width: double.infinity,
              child: Wrap(
                spacing: 6,
                runSpacing: 4,
                crossAxisAlignment: WrapCrossAlignment.center,
                alignment: WrapAlignment.spaceBetween,
                children: [
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Switch(
                      value: custom.enabled,
                      onChanged: (v) => appState.toggleCustomSound(custom.id, v),
                    ),
                    Text(
                      custom.enabled ? 'Active' : 'Paused',
                      style: const TextStyle(fontSize: 12),
                    ),
                  ],
                ),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                        visualDensity: VisualDensity.compact,
                      ),
                      onPressed: (!appState.isVibrationEnabled || isTesting)
                          ? null
                          : () => _handleTestPattern(appState, custom.id),
                      icon: const Icon(Icons.vibration_rounded, size: 15),
                      label: Text(isTesting ? 'Buzzing' : 'Test', style: const TextStyle(fontSize: 12)),
                    ),
                    IconButton(
                      tooltip: 'Edit',
                      onPressed: () => showCustomSoundEditor(context, existing: custom),
                      icon: const Icon(Icons.edit_outlined, size: 20),
                    ),
                    IconButton(
                      tooltip: 'Delete',
                      onPressed: () => appState.removeCustomSound(custom.id),
                      icon: const Icon(Icons.delete_outline_rounded, size: 20, color: Color(0xFFEF4444)),
                    ),
                  ],
                ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

