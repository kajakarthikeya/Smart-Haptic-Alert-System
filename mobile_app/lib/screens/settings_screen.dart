import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../services/app_state_service.dart';
import '../utils/app_constants.dart';
import '../utils/app_logger.dart';
import '../widgets/custom_sound_sheet.dart';

/// Screen 5: Settings
/// Diagnostics, microphone permissions status, background service indicators,
/// confidence threshold customization, and offline model validation.
class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final appState = context.watch<AppStateService>();
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'Settings & Diagnostics',
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.all(16.0),
        children: [
          // Subsystem Diagnostics Section
          Text(
            'SYSTEM & PERMISSIONS STATUS',
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w800,
              letterSpacing: 1.0,
              color: isDark ? Colors.grey[400] : Colors.grey[600],
            ),
          ),
          const SizedBox(height: 10),
          _buildStatusTile(
            context,
            icon: Icons.mic_rounded,
            title: 'Microphone Permission',
            subtitle: appState.isMonitoring
                ? 'Active & Streaming 16kHz PCM'
                : (appState.hasMicrophonePermission
                    ? 'Granted (Ready on start)'
                    : 'Tap to request microphone permission'),
            statusText: appState.hasMicrophonePermission ? 'READY' : 'TAP TO ALLOW',
            isPositive: appState.hasMicrophonePermission,
            onTap: () => appState.requestMicrophonePermission(),
          ),
          _buildStatusTile(
            context,
            icon: Icons.run_circle_outlined,
            title: 'Background Monitoring',
            subtitle: appState.isMonitoring
                ? 'Foreground Service active (screen locked supported)'
                : 'Standby until monitoring enabled',
            statusText: appState.isMonitoring ? 'RUNNING' : 'STANDBY',
            isPositive: appState.isMonitoring,
          ),
          _buildStatusTile(
            context,
            icon: Icons.memory_rounded,
            title: 'Offline AI Engine',
            subtitle: appState.isNativeTfliteActive
                ? 'On-device YAMNet TFLite active (521 classes -> 5 alerts)'
                : (appState.modelLoadError ?? 'TFLite heuristic test fallback active'),
            statusText: appState.isNativeTfliteActive
                ? 'OFFLINE READY'
                : (appState.isOfflineAiReady ? 'FALLBACK' : 'ERROR'),
            isPositive: appState.isNativeTfliteActive || appState.isOfflineAiReady,
          ),
          _buildStatusTile(
            context,
            icon: Icons.vibration_rounded,
            title: 'Vibration Motor Diagnostics',
            subtitle: appState.vibrationLastError ??
                'Hardware: ${appState.hasVibratorHardware ? "Available" : "Unavailable"} • Tap to test',
            statusText: appState.hasVibratorHardware ? 'MOTOR OK' : 'NO MOTOR',
            isPositive: appState.hasVibratorHardware,
            onTap: () async {
              final res = await appState.triggerDiagnosticVibration();
              if (context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(content: Text('${res.success ? "OK" : "Failed"}: ${res.message}')),
                );
              }
            },
          ),
          _buildStatusTile(
            context,
            icon: Icons.terminal_rounded,
            title: 'Pipeline Diagnostic Logs',
            subtitle: '${AppLogger.recentLogs.length} structured events captured',
            statusText: 'VIEW LOGS',
            isPositive: true,
            onTap: () => _showDiagnosticLogs(context),
          ),
          _buildStatusTile(
            context,
            icon: Icons.add_alert_rounded,
            title: 'Custom Sound Alerts',
            subtitle:
                '${appState.customSoundAlerts.length} custom alert(s) • Tap to add sound & vibration',
            statusText: 'ADD SOUND',
            isPositive: true,
            onTap: () => showCustomSoundEditor(context),
          ),
          const SizedBox(height: 24),

          // AI Confidence Threshold Section
          Text(
            'AI DETECTION THRESHOLD',
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w800,
              letterSpacing: 1.0,
              color: isDark ? Colors.grey[400] : Colors.grey[600],
            ),
          ),
          const SizedBox(height: 10),
          Card(
            elevation: 1,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Expanded(
                        child: Text(
                          'Minimum Confidence Threshold',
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
                          '${(appState.confidenceThreshold * 100).toInt()}%',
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
                    'Sound detections with confidence scores below this threshold will not trigger haptic vibration.',
                    style: TextStyle(
                      fontSize: 12,
                      color: isDark ? Colors.grey[400] : Colors.grey[600],
                    ),
                  ),
                  const SizedBox(height: 10),
                  Slider(
                    value: appState.confidenceThreshold.clamp(
                      AppConstants.minConfidenceThreshold,
                      AppConstants.maxConfidenceThreshold,
                    ),
                    min: AppConstants.minConfidenceThreshold,
                    max: AppConstants.maxConfidenceThreshold,
                    divisions: 12,
                    label: '${(appState.confidenceThreshold * 100).toInt()}%',
                    onChanged: (val) => appState.setConfidenceThreshold(val),
                  ),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Flexible(
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text('30% (Sensitive)', style: TextStyle(fontSize: 11, color: Colors.grey[500])),
                        ),
                      ),
                      const SizedBox(width: 4),
                      Flexible(
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text('45% (Balanced)', style: TextStyle(fontSize: 11, color: Colors.grey[500])),
                        ),
                      ),
                      const SizedBox(width: 4),
                      Flexible(
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Text('90% (Strict)', style: TextStyle(fontSize: 11, color: Colors.grey[500])),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 24),

          // Appearance & Accessibility Section
          Text(
            'ACCESSIBILITY & APPEARANCE',
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w800,
              letterSpacing: 1.0,
              color: isDark ? Colors.grey[400] : Colors.grey[600],
            ),
          ),
          const SizedBox(height: 10),
          Card(
            elevation: 1,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
            child: Column(
              children: [
                SwitchListTile(
                  secondary: Icon(
                    appState.isDarkMode ? Icons.dark_mode_rounded : Icons.light_mode_rounded,
                  ),
                  title: const Text('High-Contrast Dark Mode', style: TextStyle(fontWeight: FontWeight.bold)),
                  subtitle: const Text('Enhanced contrast for low-vision & outdoor viewing'),
                  value: appState.isDarkMode,
                  onChanged: (val) => appState.setDarkMode(val),
                ),
              ],
            ),
          ),
          const SizedBox(height: 24),

          // Storage Management Section
          Text(
            'DATA & STORAGE',
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w800,
              letterSpacing: 1.0,
              color: isDark ? Colors.grey[400] : Colors.grey[600],
            ),
          ),
          const SizedBox(height: 10),
          Card(
            elevation: 1,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
            child: ListTile(
              leading: const Icon(Icons.delete_outline_rounded, color: Color(0xFFEF4444)),
              title: const Text(
                'Clear Detection History',
                style: TextStyle(color: Color(0xFFEF4444), fontWeight: FontWeight.bold),
              ),
              subtitle: Text(
                '${appState.detectionHistory.length} recorded events stored locally',
              ),
              trailing: const Icon(Icons.chevron_right_rounded),
              onTap: () => _confirmClearHistory(context, appState),
            ),
          ),
          const SizedBox(height: 24),

          // Architecture & About
          Card(
            elevation: 0,
            color: theme.colorScheme.primary.withValues(alpha: 0.08),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
            child: ListTile(
              leading: Icon(Icons.info_outline_rounded, color: theme.colorScheme.primary),
              title: const Text('About Smart Haptic Alert System', style: TextStyle(fontWeight: FontWeight.bold)),
              subtitle: const Text('100% On-Device • Zero Cloud • Zero External Hardware'),
              trailing: const Icon(Icons.chevron_right_rounded),
              onTap: () => _showAboutDialog(context),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildStatusTile(
    BuildContext context, {
    required IconData icon,
    required String title,
    required String subtitle,
    required String statusText,
    required bool isPositive,
    VoidCallback? onTap,
  }) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final color = isPositive ? const Color(0xFF10B981) : Colors.orange;

    return Card(
      elevation: 1,
      margin: const EdgeInsets.only(bottom: 10),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      child: ListTile(
        onTap: onTap,
        leading: Container(
          padding: const EdgeInsets.all(8),
          decoration: BoxDecoration(
            color: color.withValues(alpha: 0.15),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Icon(icon, color: color, size: 22),
        ),
        title: Text(title, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
        subtitle: Text(
          subtitle,
          style: TextStyle(fontSize: 12, color: isDark ? Colors.grey[400] : Colors.grey[600]),
        ),
        trailing: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 96),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.18),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: color, width: 1),
            ),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                statusText,
                style: TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.w800,
                  color: color,
                  letterSpacing: 0.5,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  void _confirmClearHistory(BuildContext context, AppStateService appState) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Clear All Detections?'),
        content: const Text('All historical sound detection logs will be permanently deleted.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('CANCEL'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFFEF4444),
              foregroundColor: Colors.white,
            ),
            onPressed: () {
              appState.clearHistory();
              Navigator.of(ctx).pop();
            },
            child: const Text('CLEAR'),
          ),
        ],
      ),
    );
  }

  void _showAboutDialog(BuildContext context) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Smart Haptic Alert System'),
        content: const SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'AI-Based Context-Aware Mobile Assistive System for Hearing-Impaired Individuals Using Adaptive Haptic Feedback\n',
                style: TextStyle(fontWeight: FontWeight.bold),
              ),
              Text(
                '• 100% Smartphone Hardware: Operates entirely using the built-in microphone and phone vibration motor. No external hardware or ESP32 required.\n'
                '• On-Device AI: Offline TensorFlow Lite audio classifier recognizes sirens, horns, alarms, doorbells, and dog barking without internet.\n'
                '• Context-Aware Prioritization: Adapts alert priorities across Home, Road, and Office modes.\n'
                '• Adaptive Haptic Feedback: Distinct rhythmic vibration patterns for every sound type.\n'
                '• Background Monitoring: Runs as an Android Foreground Service to protect users even when the screen is locked.',
                style: TextStyle(fontSize: 13, height: 1.4),
              ),
            ],
          ),
        ),
        actions: [
          ElevatedButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('CLOSE'),
          ),
        ],
      ),
    );
  }

  void _showDiagnosticLogs(BuildContext context) {
    final logs = AppLogger.recentLogs.reversed.toList();
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Pipeline Diagnostic Logs'),
        content: SizedBox(
          width: double.maxFinite,
          height: 320,
          child: logs.isEmpty
              ? const Center(child: Text('No diagnostic logs recorded yet.'))
              : ListView.builder(
                  itemCount: logs.length,
                  itemBuilder: (_, idx) => Padding(
                    padding: const EdgeInsets.symmetric(vertical: 2),
                    child: Text(
                      logs[idx],
                      style: const TextStyle(fontFamily: 'monospace', fontSize: 11),
                    ),
                  ),
                ),
        ),
        actions: [
          TextButton(
            onPressed: () {
              AppLogger.clear();
              Navigator.of(ctx).pop();
            },
            child: const Text('CLEAR'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('CLOSE'),
          ),
        ],
      ),
    );
  }
}
