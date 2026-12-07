import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import '../models/sound_category.dart';
import '../models/sound_detection.dart';
import '../services/app_state_service.dart';
import '../widgets/priority_indicator.dart';

/// Screen 3: Sound Detection History
/// Displays persistent log of detected sounds, AI confidence scores, priorities, and operating contexts.
class HistoryScreen extends StatefulWidget {
  const HistoryScreen({super.key});

  @override
  State<HistoryScreen> createState() => _HistoryScreenState();
}

class _HistoryScreenState extends State<HistoryScreen> {
  AlertPriority? _selectedPriorityFilter;

  @override
  Widget build(BuildContext context) {
    final appState = context.watch<AppStateService>();
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    final allHistory = appState.detectionHistory;
    final filteredHistory = _selectedPriorityFilter == null
        ? allHistory
        : allHistory.where((d) => d.priority == _selectedPriorityFilter).toList();

    return Scaffold(
      appBar: AppBar(
        title: const Text(
          'Detection History',
          style: TextStyle(fontWeight: FontWeight.bold),
        ),
        actions: [
          if (allHistory.isNotEmpty)
            IconButton(
              icon: const Icon(Icons.delete_sweep_rounded),
              tooltip: 'Clear History',
              onPressed: () => _showClearConfirmationDialog(context, appState),
            ),
        ],
      ),
      body: Column(
        children: [
          // Filter Chips
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: Row(
              children: [
                FilterChip(
                  label: const Text('All Alerts'),
                  selected: _selectedPriorityFilter == null,
                  onSelected: (_) {
                    setState(() => _selectedPriorityFilter = null);
                  },
                ),
                const SizedBox(width: 8),
                ...AlertPriority.values.where((p) => p != AlertPriority.info).map((priority) {
                  final isSelected = _selectedPriorityFilter == priority;
                  return Padding(
                    padding: const EdgeInsets.only(right: 8.0),
                    child: FilterChip(
                      label: Text(priority.displayName),
                      selected: isSelected,
                      selectedColor: priority.color.withValues(alpha: 0.2),
                      side: BorderSide(
                        color: isSelected ? priority.color : Colors.grey.withValues(alpha: 0.3),
                      ),
                      onSelected: (_) {
                        setState(() {
                          _selectedPriorityFilter = isSelected ? null : priority;
                        });
                      },
                    ),
                  );
                }),
              ],
            ),
          ),
          const Divider(height: 1),

          // Detection List or Empty State
          Expanded(
            child: filteredHistory.isEmpty
                ? _buildEmptyState(context, isDark, allHistory.isEmpty)
                : ListView.builder(
                    padding: const EdgeInsets.all(16),
                    itemCount: filteredHistory.length,
                    itemBuilder: (context, index) {
                      final item = filteredHistory[index];
                      return _buildHistoryItem(context, item, isDark);
                    },
                  ),
          ),
        ],
      ),
    );
  }

  Widget _buildEmptyState(BuildContext context, bool isDark, bool noRecordsAtAll) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32.0),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              Icons.history_rounded,
              size: 64,
              color: Colors.grey[500],
            ),
            const SizedBox(height: 16),
            Text(
              noRecordsAtAll ? 'No Detections Logged' : 'No Matches Found',
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 8),
            Text(
              noRecordsAtAll
                  ? 'Sounds detected by the microphone while monitoring is active will appear here.'
                  : 'Try selecting another priority filter.',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: isDark ? Colors.grey[400] : Colors.grey[600],
                fontSize: 13,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildHistoryItem(BuildContext context, SoundDetection item, bool isDark) {
    final category = SoundCategory.get(item.soundId);
    final timeStr = DateFormat('MMM d, h:mm:ss a').format(item.timestamp);

    return Card(
      elevation: 1,
      margin: const EdgeInsets.only(bottom: 12),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(
          color: item.priority.color.withValues(alpha: 0.25),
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
                    color: item.priority.color.withValues(alpha: 0.15),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(category.icon, color: item.priority.color, size: 24),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        item.soundLabel,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        timeStr,
                        style: TextStyle(fontSize: 12, color: Colors.grey[500]),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                PriorityIndicator(priority: item.priority, fontSize: 11),
              ],
            ),
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              child: Wrap(
                alignment: WrapAlignment.spaceBetween,
                spacing: 12,
                runSpacing: 4,
                children: [
                  Text.rich(
                    TextSpan(
                      children: [
                        TextSpan(
                          text: 'Mode: ',
                          style: TextStyle(fontSize: 12, color: isDark ? Colors.grey[400] : Colors.grey[600]),
                        ),
                        TextSpan(
                          text: item.modeAtDetection.displayName,
                          style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold),
                        ),
                      ],
                    ),
                  ),
                  Text.rich(
                    TextSpan(
                      children: [
                        TextSpan(
                          text: 'AI Confidence: ',
                          style: TextStyle(fontSize: 12, color: isDark ? Colors.grey[400] : Colors.grey[600]),
                        ),
                        TextSpan(
                          text: '${(item.confidence * 100).toStringAsFixed(1)}%',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.bold,
                            color: item.priority.color,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _showClearConfirmationDialog(BuildContext context, AppStateService appState) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Clear Detection History?'),
        content: const Text(
          'This will remove all recorded environmental sound alerts from local storage. This action cannot be undone.',
        ),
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
            child: const Text('CLEAR ALL'),
          ),
        ],
      ),
    );
  }
}

