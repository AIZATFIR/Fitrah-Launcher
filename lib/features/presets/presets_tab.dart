import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme.dart';
import '../../core/time_math.dart';
import '../../models/activity.dart';
import '../../models/preset.dart';
import '../../providers/providers.dart';
import '../../widgets/activity_icon.dart';
import 'blueprint_editor_sheet.dart';
import 'preset_form_sheet.dart';
import 'widgets/blueprint_card.dart';

class PresetsTab extends ConsumerStatefulWidget {
  const PresetsTab({super.key});

  @override
  ConsumerState<PresetsTab> createState() => _PresetsTabState();
}

class _PresetsTabState extends ConsumerState<PresetsTab> {
  int _selectedSegment = 0; // 0 = plans, 1 = tags

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        // Top Segmented Switcher
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
          child: Container(
            padding: const EdgeInsets.all(4),
            decoration: BoxDecoration(
              color: AppPalette.card,
              borderRadius: BorderRadius.circular(16),
            ),
            child: Row(
              children: [
                Expanded(
                  child: InkWell(
                    onTap: () => setState(() => _selectedSegment = 0),
                    borderRadius: BorderRadius.circular(10),
                    child: Container(
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      decoration: BoxDecoration(
                        color: _selectedSegment == 0
                            ? AppPalette.accent.withOpacity(0.18)
                            : Colors.transparent,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      alignment: Alignment.center,
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Text(
                            'Pola',
                            style: TextStyle(
                              color: _selectedSegment == 0
                                  ? AppPalette.text
                                  : AppPalette.textDim,
                              fontWeight: FontWeight.bold,
                              fontSize: 16,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                Expanded(
                  child: InkWell(
                    onTap: () => setState(() => _selectedSegment = 1),
                    borderRadius: BorderRadius.circular(10),
                    child: Container(
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      decoration: BoxDecoration(
                        color: _selectedSegment == 1
                            ? AppPalette.accent.withOpacity(0.18)
                            : Colors.transparent,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      alignment: Alignment.center,
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Text(
                            'Tag',
                            style: TextStyle(
                              color: _selectedSegment == 1
                                  ? AppPalette.text
                                  : AppPalette.textDim,
                              fontWeight: FontWeight.bold,
                              fontSize: 16,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        // Content Area
        Expanded(
          child: _selectedSegment == 0
              ? _buildBlueprintsView()
              : _buildCategoryTagsView(),
        ),
      ],
    );
  }

  Widget _buildBlueprintsView() {
    final blueprintsAsync = ref.watch(blueprintsProvider);

    return Stack(
      children: [
        blueprintsAsync.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (e, _) => Center(child: Text('Error: $e')),
          data: (list) {
            return ListView(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 96),
              children: [
                const Text(
                  'Pola bawaan',
                  style: TextStyle(
                    color: AppPalette.text,
                    fontSize: 22,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 14),
                ...list
                    .where((b) => b.author == 'Official Dev')
                    .map(
                      (b) => Padding(
                        padding: const EdgeInsets.only(bottom: 14),
                        child: BlueprintCard(
                          blueprint: b,
                          onCustomize: () =>
                              BlueprintEditorSheet.show(context, blueprint: b),
                        ),
                      ),
                    ),
                const SizedBox(height: 18),
                const Text(
                  'Punya kamu',
                  style: TextStyle(
                    color: AppPalette.text,
                    fontSize: 22,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 14),
                if (list.where((b) => b.author != 'Official Dev').isEmpty)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 12),
                    child: Text(
                      'Belum ada pola buatanmu.',
                      style: TextStyle(color: AppPalette.textDim, fontSize: 16),
                    ),
                  )
                else
                  ...list
                      .where((b) => b.author != 'Official Dev')
                      .map(
                        (b) => Padding(
                          padding: const EdgeInsets.only(bottom: 14),
                          child: BlueprintCard(
                            blueprint: b,
                            onCustomize: () => BlueprintEditorSheet.show(
                              context,
                              blueprint: b,
                            ),
                          ),
                        ),
                      ),
              ],
            );
          },
        ),
        Positioned(
          right: 16,
          bottom: 16,
          child: FloatingActionButton.extended(
            backgroundColor: AppPalette.accent,
            foregroundColor: Colors.black,
            icon: const Icon(Icons.add_rounded),
            label: const Text(
              'Buat pola',
              style: TextStyle(fontWeight: FontWeight.bold),
            ),
            onPressed: () => BlueprintEditorSheet.show(context),
          ),
        ),
      ],
    );
  }

  Widget _buildCategoryTagsView() {
    final presets = ref.watch(presetsProvider);

    return Stack(
      children: [
        presets.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (e, _) => Center(child: Text('Error: $e')),
          data: (list) {
            if (list.isEmpty) {
              return const Center(
                child: Text(
                  'Belum ada tag. Tambah lewat +.',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: AppPalette.textDim),
                ),
              );
            }
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 6),
                  child: Text(
                    'Tekan lama untuk memindahkan',
                    style: TextStyle(
                      fontSize: 11,
                      letterSpacing: 1.2,
                      color: AppPalette.textDim,
                    ),
                  ),
                ),
                Expanded(
                  child: ListView.separated(
                    padding: const EdgeInsets.fromLTRB(12, 0, 12, 96),
                    itemCount: list.length,
                    separatorBuilder: (context, index) =>
                        const SizedBox(height: 8),
                    itemBuilder: (context, i) => _PresetCard(preset: list[i]),
                  ),
                ),
              ],
            );
          },
        ),
        Positioned(
          right: 16,
          bottom: 16,
          child: FloatingActionButton.extended(
            backgroundColor: AppPalette.accent,
            foregroundColor: Colors.black,
            icon: const Icon(Icons.add),
            label: const Text('Tag'),
            onPressed: () => showPresetFormSheet(context),
          ),
        ),
      ],
    );
  }
}

class _PresetCard extends ConsumerWidget {
  const _PresetCard({required this.preset});
  final Preset preset;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final color = Color(preset.colorValue);
    final hasIcon = preset.iconKey != null && preset.iconKey!.isNotEmpty;

    return LongPressDraggable<Preset>(
      data: preset,
      delay: const Duration(milliseconds: 200),
      onDragStarted: () =>
          ref.read(tabIndexProvider.notifier).state = 1, // jump to clock
      feedback: Material(
        color: Colors.transparent,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          decoration: BoxDecoration(
            color: color.withOpacity(0.92),
            borderRadius: BorderRadius.circular(20),
            boxShadow: const [BoxShadow(blurRadius: 12, color: Colors.black54)],
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (hasIcon) ...[
                ActivityIcon(
                  iconKey: preset.iconKey,
                  size: 18,
                  color: AppPalette.accent,
                ),
                const SizedBox(width: 8),
              ],
              Text(
                preset.name,
                style: const TextStyle(
                  color: Colors.black,
                  fontWeight: FontWeight.w700,
                  fontSize: 15,
                ),
              ),
            ],
          ),
        ),
      ),
      childWhenDragging: Opacity(opacity: 0.4, child: _row(color, hasIcon)),
      child: InkWell(
        onTap: () => showPresetFormSheet(context, existing: preset),
        borderRadius: BorderRadius.circular(12),
        child: _row(color, hasIcon),
      ),
    );
  }

  Widget _row(Color color, bool hasIcon) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
    decoration: BoxDecoration(
      color: AppPalette.card,
      borderRadius: BorderRadius.circular(12),
    ),
    child: Row(
      children: [
        if (hasIcon)
          ActivityIcon(
            iconKey: preset.iconKey,
            size: 22,
            color: AppPalette.accent,
          )
        else
          Container(
            width: 18,
            height: 18,
            decoration: BoxDecoration(color: color, shape: BoxShape.circle),
          ),
        const SizedBox(width: 14),
        Expanded(
          child: Text(
            preset.name,
            style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w500),
          ),
        ),
        Container(
          width: 6,
          height: 6,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 8),
        const Icon(Icons.drag_indicator, color: AppPalette.textDim),
      ],
    ),
  );
}

/// Helper to build an Activity from a dragged Preset.
Future<Activity> activityFromPreset({
  required Preset preset,
  required DateTime date,
  required AmPmHalf half,
  required int startMinute,
  required int endMinute,
}) async {
  final now = DateTime.now();
  return Activity()
    ..presetId = preset.id
    ..title = preset.name
    ..iconKey = preset.iconKey
    ..startMinute = startMinute
    ..endMinute = endMinute
    ..ampmHalf = half
    ..date = date
    ..colorValue = preset.colorValue
    ..description = ''
    ..recurrence = 'none'
    ..createdAt = now
    ..updatedAt = now;
}
