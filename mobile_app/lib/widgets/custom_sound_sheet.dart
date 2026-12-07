import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../models/custom_sound_alert.dart';
import '../models/sound_category.dart';
import '../services/app_state_service.dart';

/// Shows a responsive modal bottom sheet to add or edit a custom sound alert,
/// allowing the user to pick a target sound, customize its vibration pattern,
/// and choose its criticality level (`Low`, `Medium`, or `Critical`).
Future<void> showCustomSoundEditor(
  BuildContext context, {
  CustomSoundAlert? existing,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
    ),
    builder: (_) => _CustomSoundEditorSheet(existing: existing),
  );
}

class _CustomSoundEditorSheet extends StatefulWidget {
  final CustomSoundAlert? existing;

  const _CustomSoundEditorSheet({this.existing});

  @override
  State<_CustomSoundEditorSheet> createState() => _CustomSoundEditorSheetState();
}

class _CustomSoundEditorSheetState extends State<_CustomSoundEditorSheet> {
  static const List<AlertPriority> _selectableLevels = [
    AlertPriority.low,
    AlertPriority.medium,
    AlertPriority.critical,
  ];

  late final TextEditingController _nameController;
  late final TextEditingController _searchController;

  late int _yamnetIndex;
  late String _yamnetLabel;
  late AlertPriority _priority;
  late String _vibrationPresetId;
  late List<int> _timings;

  int _customPulseCount = 3;
  int _customPulseMs = 300;
  int _customPauseMs = 150;
  String _searchQuery = '';
  bool _isTesting = false;
  String? _errorText;

  @override
  void initState() {
    super.initState();
    final existing = widget.existing;
    if (existing != null) {
      _nameController = TextEditingController(text: existing.name);
      _yamnetIndex = existing.yamnetIndex;
      _yamnetLabel = existing.yamnetLabel;
      _priority = existing.priority == AlertPriority.high
          ? AlertPriority.critical
          : existing.priority;
      _vibrationPresetId = existing.vibrationPresetId;
      _timings = List<int>.from(existing.vibrationTimings);
      if (existing.vibrationPresetId == 'custom') {
        _customPulseCount = (existing.vibrationTimings.length ~/ 2).clamp(1, 6);
        _customPulseMs = existing.vibrationTimings.length > 1
            ? existing.vibrationTimings[1].clamp(150, 800)
            : 300;
        _customPauseMs = existing.vibrationTimings.length > 2
            ? existing.vibrationTimings[2].clamp(100, 400)
            : 150;
      }
    } else {
      final firstPreset = CustomSoundAlert.quickPresets.first;
      _nameController = TextEditingController(text: firstPreset.displayName);
      _yamnetIndex = firstPreset.yamnetIndex;
      _yamnetLabel = firstPreset.yamnetLabel;
      _priority = firstPreset.suggestedPriority;
      final defaultVib = CustomSoundAlert.vibrationPresets.first;
      _vibrationPresetId = defaultVib.id;
      _timings = List<int>.from(defaultVib.timings);
    }
    _searchController = TextEditingController();
  }

  @override
  void dispose() {
    _nameController.dispose();
    _searchController.dispose();
    super.dispose();
  }

  void _selectPresetSound(CustomSoundPreset preset) {
    setState(() {
      _yamnetIndex = preset.yamnetIndex;
      _yamnetLabel = preset.yamnetLabel;
      _nameController.text = preset.displayName;
      _priority = preset.suggestedPriority;
      _errorText = null;
    });
  }

  void _selectYamnetClass(int idx, String label) {
    setState(() {
      _yamnetIndex = idx;
      _yamnetLabel = label;
      _nameController.text = label;
      _searchController.clear();
      _searchQuery = '';
      _errorText = null;
    });
  }

  void _selectVibrationPreset(VibrationPresetOption option) {
    setState(() {
      _vibrationPresetId = option.id;
      _timings = List<int>.from(option.timings);
    });
  }

  void _rebuildCustomTimings() {
    setState(() {
      _vibrationPresetId = 'custom';
      _timings = CustomSoundAlert.buildCustomTimings(
        pulseCount: _customPulseCount,
        pulseMs: _customPulseMs,
        pauseMs: _customPauseMs,
      );
    });
  }

  List<int> _currentIntensities() {
    final amp = _priority == AlertPriority.critical
        ? 255
        : (_priority == AlertPriority.medium ? 215 : 185);
    return List<int>.generate(_timings.length, (i) => i.isEven ? 0 : amp);
  }

  Future<void> _testCurrentVibration(AppStateService appState) async {
    setState(() => _isTesting = true);
    final label = _nameController.text.trim().isEmpty
        ? _yamnetLabel
        : _nameController.text.trim();
    final res = await appState.testCustomVibrationPattern(
      label: label,
      timings: _timings,
      intensities: _currentIntensities(),
      priority: _priority,
    );
    if (!mounted) return;
    await Future.delayed(Duration(milliseconds: res.durationMs.clamp(200, 2200)));
    if (mounted) {
      setState(() => _isTesting = false);
    }
  }

  Future<void> _save(AppStateService appState) async {
    final trimmedName = _nameController.text.trim();
    if (trimmedName.isEmpty) {
      setState(() => _errorText = 'Please enter a name for this sound alert.');
      return;
    }

    final existing = widget.existing;
    final alert = CustomSoundAlert(
      id: existing?.id ?? 'custom_${DateTime.now().millisecondsSinceEpoch}',
      name: trimmedName,
      yamnetIndex: _yamnetIndex,
      yamnetLabel: _yamnetLabel,
      vibrationPresetId: _vibrationPresetId,
      vibrationTimings: List<int>.from(_timings),
      priority: _priority,
      enabled: existing?.enabled ?? true,
    );

    if (existing == null) {
      await appState.addCustomSound(alert);
    } else {
      await appState.updateCustomSound(alert);
    }

    if (mounted) {
      Navigator.of(context).pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final appState = context.watch<AppStateService>();
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;

    final allLabels = appState.yamnetClassLabels;
    final filteredClasses = <MapEntry<int, String>>[];
    if (_searchQuery.isNotEmpty) {
      final q = _searchQuery.toLowerCase();
      for (int i = 0; i < allLabels.length; i++) {
        if (allLabels[i].toLowerCase().contains(q)) {
          filteredClasses.add(MapEntry(i, allLabels[i]));
          if (filteredClasses.length >= 25) break;
        }
      }
    }

    return Padding(
      padding: EdgeInsets.fromLTRB(16, 12, 16, 16 + bottomInset),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: Colors.grey[500],
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: Text(
                    widget.existing == null ? 'Add Custom Sound Alert' : 'Edit Custom Sound Alert',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800),
                  ),
                ),
                IconButton(
                  onPressed: () => Navigator.of(context).pop(),
                  icon: const Icon(Icons.close_rounded),
                ),
              ],
            ),
            const SizedBox(height: 8),

            // 1. Sound Name
            TextField(
              controller: _nameController,
              decoration: InputDecoration(
                labelText: 'Alert Name',
                hintText: 'e.g., Baby Crying, Door Knock, Kettle',
                errorText: _errorText,
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                isDense: true,
              ),
            ),
            const SizedBox(height: 14),

            // 2. Target Sound Selection (Quick Presets + 521 YAMNet Search)
            Text(
              'SELECT SOUND TO DETECT',
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w800,
                letterSpacing: 0.8,
                color: isDark ? Colors.grey[400] : Colors.grey[600],
              ),
            ),
            const SizedBox(height: 6),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
              decoration: BoxDecoration(
                color: theme.colorScheme.primary.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: theme.colorScheme.primary.withValues(alpha: 0.35)),
              ),
              child: Text(
                'Active Sound Model Target: $_yamnetLabel (Class #$_yamnetIndex)',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: theme.colorScheme.primary,
                ),
              ),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: CustomSoundAlert.quickPresets.map((preset) {
                final selected = _yamnetIndex == preset.yamnetIndex;
                return ChoiceChip(
                  visualDensity: VisualDensity.compact,
                  materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  label: Text(preset.displayName, style: const TextStyle(fontSize: 11)),
                  selected: selected,
                  onSelected: (_) => _selectPresetSound(preset),
                );
              }).toList(),
            ),
            if (allLabels.isNotEmpty) ...[
              const SizedBox(height: 10),
              TextField(
                controller: _searchController,
                decoration: InputDecoration(
                  prefixIcon: const Icon(Icons.search_rounded, size: 18),
                  hintText: 'Search all ${allLabels.length} AI sounds (e.g. Kettle, Glass, Cry)...',
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                  isDense: true,
                ),
                onChanged: (val) => setState(() => _searchQuery = val.trim()),
              ),
              if (filteredClasses.isNotEmpty)
                Container(
                  margin: const EdgeInsets.only(top: 6),
                  constraints: const BoxConstraints(maxHeight: 150),
                  decoration: BoxDecoration(
                    border: Border.all(color: Colors.grey.withValues(alpha: 0.3)),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: ListView.builder(
                    shrinkWrap: true,
                    itemCount: filteredClasses.length,
                    itemBuilder: (ctx, i) {
                      final entry = filteredClasses[i];
                      return ListTile(
                        dense: true,
                        title: Text(entry.value, style: const TextStyle(fontSize: 13)),
                        trailing: Text('#${entry.key}', style: const TextStyle(fontSize: 11)),
                        onTap: () => _selectYamnetClass(entry.key, entry.value),
                      );
                    },
                  ),
                ),
            ],
            const SizedBox(height: 16),

            // 3. Critical Level (Low / Medium / Critical)
            Text(
              'CRITICAL LEVEL',
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w800,
                letterSpacing: 0.8,
                color: isDark ? Colors.grey[400] : Colors.grey[600],
              ),
            ),
            const SizedBox(height: 8),
            Row(
              children: _selectableLevels.map((level) {
                final isSelected = _priority == level;
                final color = level.color;
                return Expanded(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 3),
                    child: InkWell(
                      borderRadius: BorderRadius.circular(12),
                      onTap: () => setState(() => _priority = level),
                      child: Container(
                        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 6),
                        decoration: BoxDecoration(
                          color: isSelected
                              ? color.withValues(alpha: 0.18)
                              : (isDark ? Colors.white10 : Colors.grey[100]),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: isSelected ? color : Colors.grey.withValues(alpha: 0.3),
                            width: isSelected ? 2 : 1,
                          ),
                        ),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(level.icon, size: 18, color: color),
                            const SizedBox(height: 4),
                            FittedBox(
                              fit: BoxFit.scaleDown,
                              child: Text(
                                level.displayName,
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.bold,
                                  color: isSelected ? color : null,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                );
              }).toList(),
            ),
            const SizedBox(height: 16),

            // 4. Vibration Pattern Selection & Customizer
            Text(
              'VIBRATION PATTERN',
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w800,
                letterSpacing: 0.8,
                color: isDark ? Colors.grey[400] : Colors.grey[600],
              ),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                ...CustomSoundAlert.vibrationPresets.map((opt) {
                  return ChoiceChip(
                    visualDensity: VisualDensity.compact,
                    materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    label: Text(opt.name, style: const TextStyle(fontSize: 11)),
                    selected: _vibrationPresetId == opt.id,
                    onSelected: (_) => _selectVibrationPreset(opt),
                  );
                }),
                ChoiceChip(
                  visualDensity: VisualDensity.compact,
                  materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  label: const Text('Custom Pulses', style: TextStyle(fontSize: 11)),
                  selected: _vibrationPresetId == 'custom',
                  onSelected: (_) => _rebuildCustomTimings(),
                ),
              ],
            ),
            if (_vibrationPresetId == 'custom') ...[
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: isDark ? Colors.white10 : Colors.grey[100],
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Column(
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text('Pulses', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
                        Text('$_customPulseCount pulse(s)', style: const TextStyle(fontSize: 12)),
                      ],
                    ),
                    Slider(
                      value: _customPulseCount.toDouble(),
                      min: 1,
                      max: 6,
                      divisions: 5,
                      onChanged: (v) {
                        _customPulseCount = v.round();
                        _rebuildCustomTimings();
                      },
                    ),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text('Vibration Length', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
                        Text('${_customPulseMs}ms', style: const TextStyle(fontSize: 12)),
                      ],
                    ),
                    Slider(
                      value: _customPulseMs.toDouble(),
                      min: 150,
                      max: 800,
                      divisions: 13,
                      onChanged: (v) {
                        _customPulseMs = (v / 50).round() * 50;
                        _rebuildCustomTimings();
                      },
                    ),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text('Pause Gap', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
                        Text('${_customPauseMs}ms', style: const TextStyle(fontSize: 12)),
                      ],
                    ),
                    Slider(
                      value: _customPauseMs.toDouble(),
                      min: 100,
                      max: 400,
                      divisions: 6,
                      onChanged: (v) {
                        _customPauseMs = (v / 50).round() * 50;
                        _rebuildCustomTimings();
                      },
                    ),
                  ],
                ),
              ),
            ],
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: isDark ? Colors.black38 : Colors.grey[100],
                borderRadius: BorderRadius.circular(10),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      'Rhythm: ${CustomSoundAlert.buildVisualWaveform(_timings)}',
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
                  TextButton.icon(
                    onPressed: _isTesting ? null : () => _testCurrentVibration(appState),
                    icon: const Icon(Icons.vibration_rounded, size: 16),
                    label: Text(_isTesting ? 'Vibrating...' : 'Test'),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),

            // 5. Save Button
            ElevatedButton.icon(
              onPressed: () => _save(appState),
              icon: const Icon(Icons.check_circle_outline_rounded),
              label: Text(widget.existing == null ? 'SAVE CUSTOM SOUND' : 'UPDATE CUSTOM SOUND'),
              style: ElevatedButton.styleFrom(
                backgroundColor: theme.colorScheme.primary,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 14),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
