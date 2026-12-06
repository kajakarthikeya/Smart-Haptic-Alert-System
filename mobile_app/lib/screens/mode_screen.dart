import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../models/operating_mode.dart';
import '../models/sound_category.dart';
import '../services/app_state_service.dart';

/// Screen 2: Mode Selection
/// Enables user to switch between Home, Road, and Office context modes and view prioritization rules.
class ModeScreen extends StatelessWidget {
  const ModeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final appState = context.watch<AppStateService>();
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'Operating Modes',
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.all(16.0),
        children: [
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: theme.colorScheme.primary.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: theme.colorScheme.primary.withValues(alpha: 0.3),
              ),
            ),
            child: Row(
              children: [
                Icon(
                  Icons.psychology_rounded,
                  color: theme.colorScheme.primary,
                  size: 32,
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Context-Aware Decision Engine',
                        style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'The system adapts vibration patterns and alert urgency according to your current physical environment.',
                        style: TextStyle(
                          fontSize: 12,
                          color: isDark ? Colors.grey[300] : Colors.grey[700],
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),
          Text(
            'SELECT ACTIVE ENVIRONMENT',
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w800,
              letterSpacing: 1.0,
              color: isDark ? Colors.grey[400] : Colors.grey[600],
            ),
          ),
          const SizedBox(height: 12),
          ...OperatingMode.values.map((mode) {
            final isSelected = mode == appState.currentMode;
            return _buildModeCard(context, mode, isSelected, appState);
          }),
        ],
      ),
    );
  }

  Widget _buildModeCard(
    BuildContext context,
    OperatingMode mode,
    bool isSelected,
    AppStateService appState,
  ) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final primaryColor = theme.colorScheme.primary;

    return Card(
      elevation: isSelected ? 4 : 1,
      margin: const EdgeInsets.only(bottom: 16),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: BorderSide(
          color: isSelected ? primaryColor : (isDark ? Colors.grey[800]! : Colors.grey[300]!),
          width: isSelected ? 2.5 : 1.0,
        ),
      ),
      child: InkWell(
        onTap: () => appState.setOperatingMode(mode),
        borderRadius: BorderRadius.circular(20),
        child: Padding(
          padding: const EdgeInsets.all(18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: isSelected
                          ? primaryColor.withValues(alpha: 0.18)
                          : (isDark ? Colors.grey[800] : Colors.grey[100]),
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Icon(
                      mode.icon,
                      size: 28,
                      color: isSelected ? primaryColor : (isDark ? Colors.grey[300] : Colors.grey[700]),
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          mode.displayName,
                          style: TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.w800,
                            color: isSelected ? primaryColor : (isDark ? Colors.white : Colors.black87),
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          isSelected ? 'Currently Selected' : 'Tap to Activate',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: isSelected ? const Color(0xFF10B981) : Colors.grey[500],
                          ),
                        ),
                      ],
                    ),
                  ),
                  Container(
                    width: 24,
                    height: 24,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: isSelected ? primaryColor : Colors.grey[500]!,
                        width: 2,
                      ),
                      color: isSelected ? primaryColor : Colors.transparent,
                    ),
                    child: isSelected
                        ? const Icon(Icons.check, size: 16, color: Colors.white)
                        : null,
                  ),
                ],
              ),
              const SizedBox(height: 14),
              Text(
                mode.description,
                style: TextStyle(
                  fontSize: 13,
                  height: 1.4,
                  color: isDark ? Colors.grey[300] : Colors.grey[700],
                ),
              ),
              const SizedBox(height: 14),
              const Divider(),
              const SizedBox(height: 10),
              Text(
                'SOUND PRIORITIZATION MATRIX',
                style: TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 0.8,
                  color: isDark ? Colors.grey[400] : Colors.grey[600],
                ),
              ),
              const SizedBox(height: 8),
              _buildSoundPriorityRow(mode),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildSoundPriorityRow(OperatingMode mode) {
    List<MapEntry<String, AlertPriority>> priorities = [];

    switch (mode) {
      case OperatingMode.home:
        priorities = const [
          MapEntry('fire_alarm', AlertPriority.critical),
          MapEntry('ambulance', AlertPriority.high),
          MapEntry('doorbell', AlertPriority.medium),
          MapEntry('dog_bark', AlertPriority.low),
          MapEntry('car_horn', AlertPriority.low),
        ];
        break;
      case OperatingMode.road:
        priorities = const [
          MapEntry('ambulance', AlertPriority.critical),
          MapEntry('car_horn', AlertPriority.critical),
          MapEntry('fire_alarm', AlertPriority.high),
          MapEntry('dog_bark', AlertPriority.low),
          MapEntry('doorbell', AlertPriority.low),
        ];
        break;
      case OperatingMode.office:
        priorities = const [
          MapEntry('fire_alarm', AlertPriority.critical),
          MapEntry('ambulance', AlertPriority.high),
          MapEntry('doorbell', AlertPriority.medium),
          MapEntry('car_horn', AlertPriority.low),
          MapEntry('dog_bark', AlertPriority.low),
        ];
        break;
    }

    return Wrap(
      spacing: 8,
      runSpacing: 6,
      children: priorities.map((entry) {
        final cat = SoundCategory.get(entry.key);
        return Chip(
          padding: EdgeInsets.zero,
          visualDensity: VisualDensity.compact,
          avatar: Icon(cat.icon, size: 14, color: entry.value.color),
          label: Text(
            '${cat.label}: ${entry.value.displayName}',
            style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: entry.value.color),
          ),
          backgroundColor: entry.value.color.withValues(alpha: 0.12),
          side: BorderSide(color: entry.value.color.withValues(alpha: 0.4)),
        );
      }).toList(),
    );
  }
}

