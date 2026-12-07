import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../services/app_state_service.dart';
import '../widgets/mode_selector.dart';
import '../widgets/monitoring_button.dart';
import '../widgets/sound_detection_card.dart';

/// Screen 1: Home Dashboard
/// Displays project branding, monitoring controls, active operating mode, and last detected sound.
class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final appState = context.watch<AppStateService>();
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    return Scaffold(
      appBar: AppBar(
        title: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(6),
              decoration: BoxDecoration(
                color: theme.colorScheme.primary.withValues(alpha: 0.15),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(
                Icons.vibration_rounded,
                color: theme.colorScheme.primary,
                size: 24,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text(
                    'Smart Haptic Alert',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
                  ),
                  Text(
                    'Offline Assistive AI',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w500,
                      color: isDark ? Colors.grey[400] : Colors.grey[600],
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        actions: [
          Center(
            child: Container(
              margin: const EdgeInsets.only(right: 12),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(
                color: appState.isMonitoring
                    ? const Color(0xFF10B981).withValues(alpha: 0.18)
                    : Colors.grey.withValues(alpha: 0.18),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  color: appState.isMonitoring ? const Color(0xFF10B981) : Colors.grey,
                  width: 1.2,
                ),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 8,
                    height: 8,
                    decoration: BoxDecoration(
                      color: appState.isMonitoring ? const Color(0xFF10B981) : Colors.grey,
                      shape: BoxShape.circle,
                    ),
                  ),
                  const SizedBox(width: 6),
                  Text(
                    appState.isMonitoring ? 'LISTENING' : 'IDLE',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w800,
                      color: appState.isMonitoring ? const Color(0xFF10B981) : Colors.grey,
                      letterSpacing: 0.6,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Status Announcement Banner
            _buildStatusBanner(context, appState),
            if (appState.statusMessage != null) ...[
              const SizedBox(height: 12),
              _buildErrorBanner(context, appState.statusMessage!),
            ],
            const SizedBox(height: 20),

            // Monitoring Start/Stop Action
            Center(
              child: MonitoringButton(
                isMonitoring: appState.isMonitoring,
                onPressed: () => appState.toggleMonitoring(),
              ),
            ),
            if (appState.isMonitoring) _buildAudioLevelMeter(context, appState),
            const SizedBox(height: 24),

            // Operating Mode Selection Section
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Text(
                    'OPERATING MODE',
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
                Flexible(
                  child: Text(
                    appState.currentMode.displayName,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                      color: theme.colorScheme.primary,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            ModeSelector(
              currentMode: appState.currentMode,
              onModeSelected: (mode) => appState.setOperatingMode(mode),
            ),
            const SizedBox(height: 24),

            // Last Detected Sound Card
            Text(
              'CURRENT SOUND STATUS',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w800,
                letterSpacing: 1.0,
                color: isDark ? Colors.grey[400] : Colors.grey[600],
              ),
            ),
            const SizedBox(height: 10),
            SoundDetectionCard(
              detection: appState.lastDetection,
              onTestVibration: appState.lastDetection != null
                  ? () => appState.testVibration(appState.lastDetection!.soundId)
                  : null,
            ),
            const SizedBox(height: 20),

            // System Statistics summary
            _buildSummaryRow(context, appState),
          ],
        ),
      ),
    );
  }

  Widget _buildStatusBanner(BuildContext context, AppStateService appState) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final isMonitoring = appState.isMonitoring;

    final bgColor = isMonitoring
        ? const Color(0xFF10B981).withValues(alpha: 0.12)
        : (isDark ? const Color(0xFF1E293B) : const Color(0xFFF1F5F9));
    final borderColor = isMonitoring
        ? const Color(0xFF10B981).withValues(alpha: 0.5)
        : (isDark ? Colors.grey[800]! : Colors.grey[300]!);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: borderColor, width: 1.5),
      ),
      child: Row(
        children: [
          Icon(
            isMonitoring ? Icons.graphic_eq_rounded : Icons.mic_off_rounded,
            color: isMonitoring ? const Color(0xFF10B981) : Colors.grey[500],
            size: 28,
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  isMonitoring
                      ? 'Continuous Sound Monitoring Active'
                      : 'Environmental Monitoring Paused',
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  isMonitoring
                      ? 'Listening for sirens, horns, alarms in ${appState.currentMode.displayName}.'
                      : 'Tap button below to start real-time microphone detection.',
                  style: TextStyle(
                    fontSize: 12,
                    color: isDark ? Colors.grey[400] : Colors.grey[600],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSummaryRow(BuildContext context, AppStateService appState) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final total = appState.detectionHistory.length;
    final hapticActive = appState.isVibrationEnabled;

    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: Container(
              padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 10),
              decoration: BoxDecoration(
                color: isDark ? const Color(0xFF1E293B) : Colors.white,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                  color: isDark ? Colors.grey[800]! : Colors.grey[300]!,
                ),
              ),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    '$total',
                    style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    'Detections Recorded',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 11, color: isDark ? Colors.grey[400] : Colors.grey[600]),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Container(
              padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 10),
              decoration: BoxDecoration(
                color: isDark ? const Color(0xFF1E293B) : Colors.white,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                  color: isDark ? Colors.grey[800]! : Colors.grey[300]!,
                ),
              ),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    hapticActive ? 'ON' : 'OFF',
                    style: TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w800,
                      color: hapticActive ? const Color(0xFF10B981) : Colors.grey,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    'Haptic Motor Status',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontSize: 11, color: isDark ? Colors.grey[400] : Colors.grey[600]),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildAudioLevelMeter(BuildContext context, AppStateService appState) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    // Scale RMS [0.0 - 0.15] to progress [0.05 - 1.0]
    final progress = (appState.currentRms * 12.0).clamp(0.05, 1.0);
    final isActive = appState.isAudioActive;

    return Container(
      margin: const EdgeInsets.only(top: 14),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF1E293B) : Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: isActive ? const Color(0xFF10B981) : (isDark ? Colors.grey[800]! : Colors.grey[300]!),
          width: 1.2,
        ),
      ),
      child: Row(
        children: [
          Icon(
            isActive ? Icons.mic : Icons.mic_none,
            size: 20,
            color: isActive ? const Color(0xFF10B981) : Colors.grey,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Expanded(
                      child: Text(
                        isActive ? 'Microphone Active (Receiving Audio)' : 'Microphone Listening...',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: isActive ? const Color(0xFF10B981) : (isDark ? Colors.grey[400] : Colors.grey[600]),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      '${(progress * 100).toInt()}%',
                      style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                ClipRRect(
                  borderRadius: BorderRadius.circular(6),
                  child: LinearProgressIndicator(
                    value: progress,
                    minHeight: 6,
                    backgroundColor: isDark ? Colors.grey[800] : Colors.grey[200],
                    valueColor: AlwaysStoppedAnimation<Color>(
                      isActive ? const Color(0xFF10B981) : theme.colorScheme.primary,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildErrorBanner(BuildContext context, String message) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFFD32F2F).withValues(alpha: 0.15),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFD32F2F), width: 1.2),
      ),
      child: Row(
        children: [
          const Icon(Icons.error_outline_rounded, color: Color(0xFFD32F2F), size: 22),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              message,
              style: const TextStyle(
                color: Color(0xFFD32F2F),
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

