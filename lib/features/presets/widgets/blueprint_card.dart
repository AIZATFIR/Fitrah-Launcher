import 'package:flutter/material.dart';

import '../../../core/theme.dart';
import '../../../models/routine_blueprint.dart';
import '../dialogs/apply_blueprint_dialog.dart';
import '../dialogs/blueprint_detail_dialog.dart';
import 'blueprint_clock_preview.dart';

class BlueprintCard extends StatelessWidget {
  const BlueprintCard({
    super.key,
    required this.blueprint,
    required this.onCustomize,
  });

  final RoutineBlueprint blueprint;
  final VoidCallback onCustomize;

  @override
  Widget build(BuildContext context) {
    final b = blueprint;

    return Material(
      color: AppPalette.card,
      borderRadius: BorderRadius.circular(22),
      child: InkWell(
        onTap: () => BlueprintDetailDialog.show(
          context,
          blueprint: b,
          onCustomize: onCustomize,
        ),
        borderRadius: BorderRadius.circular(22),
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      b.category,
                      style: const TextStyle(
                        color: AppPalette.textDim,
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  Text(
                    '${b.blocks.length} blok',
                    style: const TextStyle(
                      color: AppPalette.textDim,
                      fontSize: 14,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Expanded(
                    child: Text(
                      b.name,
                      style: const TextStyle(
                        color: AppPalette.text,
                        fontSize: 22,
                        fontWeight: FontWeight.w600,
                      ),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  const SizedBox(width: 16),
                  BlueprintClockPreview(blocks: b.blocks, size: 76),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                b.tagline,
                style: const TextStyle(
                  color: AppPalette.textDim,
                  fontSize: 16,
                  height: 1.4,
                ),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  TextButton(
                    onPressed: onCustomize,
                    style: TextButton.styleFrom(
                      minimumSize: const Size(84, 52),
                      foregroundColor: AppPalette.textDim,
                    ),
                    child: const Text('Ubah'),
                  ),
                  const Spacer(),
                  FilledButton.icon(
                    onPressed: () => ApplyBlueprintDialog.show(context, b),
                    style: FilledButton.styleFrom(
                      minimumSize: const Size(120, 52),
                      backgroundColor: AppPalette.accent,
                      foregroundColor: Colors.black,
                    ),
                    icon: const Icon(Icons.add_rounded),
                    label: const Text('Pakai'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
