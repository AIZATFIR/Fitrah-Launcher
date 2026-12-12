import 'dart:convert';
import '../../../core/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../models/habit.dart';
import '../../../providers/sadar_providers.dart';
import '../../../widgets/activity_icon.dart';
import 'allowed_apps_selector_dialog.dart';
import 'progression_editor_dialog.dart';

class HabitEditorSheet extends ConsumerStatefulWidget {
  const HabitEditorSheet({super.key, this.habit, required this.onSaved});

  final Habit? habit;
  final VoidCallback onSaved;

  @override
  ConsumerState<HabitEditorSheet> createState() => _HabitEditorSheetState();
}

class _HabitEditorSheetState extends ConsumerState<HabitEditorSheet> {
  late TextEditingController _nameCtrl;
  late TextEditingController _targetCtrl;
  late TextEditingController _hybridSetsCtrl;
  late TextEditingController _hybridSecsCtrl;
  late String _selectedIcon;
  late HabitUnit _selectedUnit;
  late String _habitType; // 'timed' | 'count' | 'progression' | 'hybrid'
  late List<String> _allowedPackages;
  late List<ProgressionStep> _progressionSteps;
  late int _selectedColor;
  String? _validationMessage;
  bool _saving = false;

  static const List<String> _popularIcons = [
    'book',
    'computer',
    'strength',
    'running',
    'language',
    'meditate',
    'writing',
    'water',
    'nutrition',
    'target',
    'bolt',
  ];

  static const List<int> _colorOptions = [
    0xFF10B981, // Emerald
    0xFF3B82F6, // Blue
    0xFFF59E0B, // Amber
    0xFFF97316, // Orange
    0xFF8B5CF6, // Purple
    0xFFEC4899, // Pink
    0xFF06B6D4, // Cyan
  ];

  @override
  void initState() {
    super.initState();
    final h = widget.habit;
    _nameCtrl = TextEditingController(text: h?.name ?? '');
    _targetCtrl = TextEditingController(text: h == null ? '' : '${h.target}');
    _hybridSetsCtrl = TextEditingController(
      text: h == null ? '' : '${h.hybridSets}',
    );
    _hybridSecsCtrl = TextEditingController(
      text: h == null ? '' : '${h.hybridDurationSeconds}',
    );
    _selectedIcon = h?.iconKey.isNotEmpty == true ? h!.iconKey : 'target';
    _selectedUnit = h?.unit ?? HabitUnit.min;
    _habitType = h?.effectiveHabitType ?? 'timed';
    _allowedPackages = List.from(h?.allowedPackages ?? []);
    _progressionSteps = List.from(
      h?.progressionSteps ?? const <ProgressionStep>[],
    );
    _selectedColor = h?.colorValue ?? _colorOptions[0];
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _targetCtrl.dispose();
    _hybridSetsCtrl.dispose();
    _hybridSecsCtrl.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_saving) return;
    final name = _nameCtrl.text.trim();
    if (name.isEmpty) {
      _message('Isi nama kebiasaan dulu.');
      return;
    }

    final parsedTarget = int.tryParse(_targetCtrl.text.trim());
    final parsedHybridSets = int.tryParse(_hybridSetsCtrl.text.trim());
    final parsedHybridSecs = int.tryParse(_hybridSecsCtrl.text.trim());
    if ((_habitType == 'timed' || _habitType == 'count') &&
        (parsedTarget == null || parsedTarget < 1 || parsedTarget > 9999)) {
      _message('Isi target antara 1 dan 9.999.');
      return;
    }
    if (_habitType == 'hybrid' &&
        (parsedHybridSets == null ||
            parsedHybridSets < 1 ||
            parsedHybridSets > 100 ||
            parsedHybridSecs == null ||
            parsedHybridSecs < 5 ||
            parsedHybridSecs > 3600)) {
      _message('Isi jumlah set (1–100) dan detik per set (5–3.600).');
      return;
    }
    if (_habitType == 'progression' && _progressionSteps.isEmpty) {
      _message('Tambahkan jadwal progresi dulu.');
      return;
    }

    final habit = widget.habit ?? Habit();
    habit.name = name;
    habit.iconKey = _selectedIcon;
    habit.target = (parsedTarget ?? habit.target).clamp(1, 9999);
    habit.unit = _selectedUnit;
    habit.habitType = _habitType;
    habit.timerEnabled = _habitType == 'timed' || _habitType == 'hybrid';
    habit.allowedPackages = _allowedPackages;
    habit.progressionPlanJson = jsonEncode(
      _progressionSteps.map((s) => s.toJson()).toList(),
    );
    habit.hybridSets = (parsedHybridSets ?? habit.hybridSets).clamp(1, 100);
    habit.hybridDurationSeconds =
        (parsedHybridSecs ?? habit.hybridDurationSeconds).clamp(5, 3600);
    habit.colorValue = _selectedColor;
    if (widget.habit == null) {
      habit.createdAt = DateTime.now();
    }

    HapticFeedback.mediumImpact();
    setState(() {
      _saving = true;
      _validationMessage = null;
    });
    try {
      await ref.read(sadarRepoProvider).upsertHabit(habit);
      widget.onSaved();
    } catch (_) {
      if (mounted) {
        setState(() {
          _saving = false;
          _validationMessage = 'Belum tersimpan. Coba lagi.';
        });
      }
    }
  }

  void _message(String text) {
    setState(() => _validationMessage = text);
  }

  Future<void> _delete() async {
    if (widget.habit == null) return;
    HapticFeedback.heavyImpact();
    await ref.read(sadarRepoProvider).deleteHabit(widget.habit!.id);
    widget.onSaved();
  }

  @override
  Widget build(BuildContext context) {
    final isEditing = widget.habit != null;

    return Container(
      padding: EdgeInsets.fromLTRB(
        24,
        20,
        24,
        MediaQuery.of(context).viewInsets.bottom + 32,
      ),
      decoration: const BoxDecoration(
        color: BookpaperPalette.card,
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Handle
            Center(
              child: Container(
                width: 36,
                height: 4,
                decoration: BoxDecoration(
                  color: BookpaperPalette.stroke,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: 16),

            // Title
            Row(
              children: [
                Text(
                  isEditing ? 'Ubah Kebiasaan' : 'Kebiasaan Bermakna Baru',
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                    color: BookpaperPalette.text,
                  ),
                ),
                const Spacer(),
                if (isEditing)
                  IconButton(
                    icon: const Icon(
                      Icons.delete_outline_rounded,
                      color: Color(0xFFEF4444),
                      size: 22,
                    ),
                    tooltip: 'Hapus Kebiasaan',
                    onPressed: _delete,
                  ),
              ],
            ),
            const SizedBox(height: 18),

            // Habit Name Input
            TextField(
              controller: _nameCtrl,
              autofocus: !isEditing,
              style: const TextStyle(fontSize: 15, color: BookpaperPalette.text),
              decoration: InputDecoration(
                labelText: 'Nama Kebiasaan',
                labelStyle: const TextStyle(color: BookpaperPalette.textDim),
                filled: true,
                fillColor: BookpaperPalette.bg,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: const BorderSide(color: BookpaperPalette.stroke),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(14),
                  borderSide: const BorderSide(color: BookpaperPalette.stroke),
                ),
              ),
            ),
            const SizedBox(height: 16),

            const Text(
              'Simbol',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.bold,
                color: BookpaperPalette.textDim,
              ),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: _popularIcons.map((icon) {
                final isSelected = _selectedIcon == icon;
                return InkWell(
                  onTap: () {
                    HapticFeedback.selectionClick();
                    setState(() => _selectedIcon = icon);
                  },
                  borderRadius: BorderRadius.circular(12),
                  child: Container(
                    width: 48,
                    height: 48,
                    decoration: BoxDecoration(
                      color: isSelected
                          ? BookpaperPalette.accent.withValues(alpha: 0.25)
                          : BookpaperPalette.bg,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: isSelected
                            ? BookpaperPalette.accent
                            : BookpaperPalette.stroke,
                        width: isSelected ? 2 : 1,
                      ),
                    ),
                    alignment: Alignment.center,
                    child: ActivityIcon(
                      iconKey: icon,
                      color: isSelected
                          ? BookpaperPalette.accent
                          : BookpaperPalette.textDim,
                    ),
                  ),
                );
              }).toList(),
            ),
            const SizedBox(height: 18),

            const SizedBox(height: 18),

            // Tipe Kebiasaan Selector
            const Text(
              'Tipe Kebiasaan',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.bold,
                color: BookpaperPalette.textDim,
              ),
            ),
            const SizedBox(height: 8),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  _buildTypeChip('timed', 'Timer'),
                  const SizedBox(width: 8),
                  _buildTypeChip('count', 'Hitungan'),
                  const SizedBox(width: 8),
                  _buildTypeChip('progression', 'Latihan bertahap'),
                  const SizedBox(width: 8),
                  _buildTypeChip('hybrid', 'Campuran'),
                ],
              ),
            ),
            const SizedBox(height: 18),

            // DYNAMIC SECTION BASED ON TYPE
            if (_habitType == 'timed') ...[
              // Timed (YPT Focus)
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _targetCtrl,
                      keyboardType: TextInputType.number,
                      style: const TextStyle(
                        fontSize: 14,
                        color: BookpaperPalette.text,
                      ),
                      decoration: InputDecoration(
                        labelText: 'Durasi Fokus (Menit)',
                        labelStyle: const TextStyle(color: BookpaperPalette.textDim),
                        filled: true,
                        fillColor: BookpaperPalette.bg,
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(14),
                          borderSide: const BorderSide(
                            color: BookpaperPalette.stroke,
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              // Whitelist button
              InkWell(
                onTap: () {
                  showDialog(
                    context: context,
                    builder: (ctx) => AllowedAppsSelectorDialog(
                      initialAllowed: _allowedPackages,
                      onSaved: (packages) {
                        setState(() => _allowedPackages = packages);
                      },
                    ),
                  );
                },
                borderRadius: BorderRadius.circular(14),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 12,
                  ),
                  decoration: BoxDecoration(
                    color: BookpaperPalette.bg,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: BookpaperPalette.stroke),
                  ),
                  child: Row(
                    children: [
                      const Icon(
                        Icons.shield_outlined,
                        size: 18,
                        color: BookpaperPalette.accent,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          _allowedPackages.isEmpty
                              ? 'Pilih Aplikasi Diizinkan (Whitelist: Belum Ada)'
                              : '${_allowedPackages.length} Aplikasi Diizinkan selama Fokus',
                          style: const TextStyle(
                            fontSize: 13,
                            color: BookpaperPalette.text,
                          ),
                        ),
                      ),
                      const Icon(
                        Icons.chevron_right_rounded,
                        size: 18,
                        color: BookpaperPalette.textDim,
                      ),
                    ],
                  ),
                ),
              ),
            ] else if (_habitType == 'count') ...[
              // Count Mode
              TextField(
                controller: _targetCtrl,
                keyboardType: TextInputType.number,
                style: const TextStyle(fontSize: 14, color: BookpaperPalette.text),
                decoration: InputDecoration(
                  labelText: 'Target Jumlah / Repetisi',
                  labelStyle: const TextStyle(color: BookpaperPalette.textDim),
                  filled: true,
                  fillColor: BookpaperPalette.bg,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                    borderSide: const BorderSide(color: BookpaperPalette.stroke),
                  ),
                ),
              ),
              const SizedBox(height: 6),
              const Text(
                'Cocok untuk target repetisi, 1 course Kalaam, atau checklist kegiatan harian.',
                style: TextStyle(fontSize: 11, color: BookpaperPalette.textDim),
              ),
            ] else if (_habitType == 'progression') ...[
              // Progression / Bodybuilding Mode
              InkWell(
                onTap: () {
                  showDialog(
                    context: context,
                    builder: (ctx) => ProgressionEditorDialog(
                      initialSteps: _progressionSteps,
                      onSaved: (steps) {
                        setState(() => _progressionSteps = steps);
                      },
                    ),
                  );
                },
                borderRadius: BorderRadius.circular(14),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 14,
                  ),
                  decoration: BoxDecoration(
                    color: BookpaperPalette.bg,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: BookpaperPalette.accent.withValues(alpha: 0.5),
                    ),
                  ),
                  child: Row(
                    children: [
                      const Icon(
                        Icons.fitness_center_rounded,
                        size: 20,
                        color: BookpaperPalette.accent,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Konfigurasi Jadwal Mingguan (${_progressionSteps.length} Hari)',
                              style: const TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w700,
                                color: BookpaperPalette.text,
                              ),
                            ),
                            const SizedBox(height: 2),
                            const Text(
                              'Target tidak berubah jika hari ini belum di-accomplish.',
                              style: TextStyle(
                                fontSize: 11,
                                color: BookpaperPalette.textDim,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const Icon(
                        Icons.edit_note_rounded,
                        size: 20,
                        color: BookpaperPalette.accent,
                      ),
                    ],
                  ),
                ),
              ),
            ] else if (_habitType == 'hybrid') ...[
              // Hybrid Mode (Set x Duration)
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _hybridSetsCtrl,
                      keyboardType: TextInputType.number,
                      style: const TextStyle(
                        fontSize: 14,
                        color: BookpaperPalette.text,
                      ),
                      decoration: InputDecoration(
                        labelText: 'Jumlah Set',
                        labelStyle: const TextStyle(color: BookpaperPalette.textDim),
                        filled: true,
                        fillColor: BookpaperPalette.bg,
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(14),
                          borderSide: const BorderSide(
                            color: BookpaperPalette.stroke,
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: TextField(
                      controller: _hybridSecsCtrl,
                      keyboardType: TextInputType.number,
                      style: const TextStyle(
                        fontSize: 14,
                        color: BookpaperPalette.text,
                      ),
                      decoration: InputDecoration(
                        labelText: 'Detik per Set',
                        labelStyle: const TextStyle(color: BookpaperPalette.textDim),
                        filled: true,
                        fillColor: BookpaperPalette.bg,
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(14),
                          borderSide: const BorderSide(
                            color: BookpaperPalette.stroke,
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
            ],
            const SizedBox(height: 16),

            // Color Accent Selection
            const Text(
              'Warna Tag',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.bold,
                color: BookpaperPalette.textDim,
              ),
            ),
            const SizedBox(height: 8),
            Row(
              children: _colorOptions.map((c) {
                final isSelected = _selectedColor == c;
                return Padding(
                  padding: const EdgeInsets.only(right: 10),
                  child: InkWell(
                    onTap: () {
                      HapticFeedback.selectionClick();
                      setState(() => _selectedColor = c);
                    },
                    borderRadius: BorderRadius.circular(16),
                    child: Container(
                      width: 32,
                      height: 32,
                      decoration: BoxDecoration(
                        color: Color(c),
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: isSelected ? BookpaperPalette.text : Colors.transparent,
                          width: 2.5,
                        ),
                        boxShadow: isSelected
                            ? [
                                BoxShadow(
                                  color: Color(c).withValues(alpha: 0.5),
                                  blurRadius: 8,
                                  spreadRadius: 1,
                                ),
                              ]
                            : null,
                      ),
                      child: isSelected
                          ? const Icon(
                              Icons.check,
                              size: 16,
                              color: BookpaperPalette.text,
                            )
                          : null,
                    ),
                  ),
                );
              }).toList(),
            ),
            const SizedBox(height: 24),

            if (_validationMessage != null) ...[
              Text(
                _validationMessage!,
                textAlign: TextAlign.center,
                style: const TextStyle(color: BookpaperPalette.danger, fontSize: 13),
              ),
              const SizedBox(height: 12),
            ],
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: BookpaperPalette.accent,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 14),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
              onPressed: _saving ? null : _save,
              child: Text(
                _saving
                    ? 'Menyimpan…'
                    : isEditing
                    ? 'Simpan Perubahan'
                    : 'Buat Kebiasaan',
                style: const TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 14,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildTypeChip(String type, String label) {
    final isSelected = _habitType == type;
    return ChoiceChip(
      label: Text(
        label,
        style: TextStyle(
          fontSize: 12,
          fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
          color: isSelected ? Colors.white : BookpaperPalette.textDim,
        ),
      ),
      selected: isSelected,
      selectedColor: BookpaperPalette.accent,
      backgroundColor: BookpaperPalette.card,
      onSelected: (val) {
        if (val) setState(() => _habitType = type);
      },
    );
  }
}
