import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme.dart';
import '../../core/time_math.dart';
import '../../models/activity.dart';
import '../../providers/providers.dart';

class RightPanel extends ConsumerWidget {
  const RightPanel({super.key, this.onClose});
  final VoidCallback? onClose;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final activitiesAsync = ref.watch(activitiesByDateProvider);
    final activities = activitiesAsync.valueOrNull ?? const <Activity>[];

    return Container(
      decoration: const BoxDecoration(
        border: Border(left: BorderSide(color: AppPalette.stroke)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.all(16),
            decoration: const BoxDecoration(
              border: Border(bottom: BorderSide(color: AppPalette.stroke)),
              color: AppPalette.card,
            ),
            child: const Row(
              children: [
                SizedBox(width: 8),
                Icon(
                  Icons.timeline_rounded,
                  size: 18,
                  color: AppPalette.accent,
                ),
                SizedBox(width: 8),
                Text('Agenda', style: TextStyle(fontWeight: FontWeight.w600)),
              ],
            ),
          ),
          Expanded(
            child: activitiesAsync.isLoading && !activitiesAsync.hasValue
                ? const Center(child: CircularProgressIndicator())
                : activitiesAsync.hasError && !activitiesAsync.hasValue
                ? Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Text('Agenda belum dimuat'),
                        TextButton(
                          onPressed: () =>
                              ref.invalidate(activitiesByDateProvider),
                          child: const Text('Coba lagi'),
                        ),
                      ],
                    ),
                  )
                : activities.isEmpty
                ? const Center(
                    child: Text(
                      'Belum ada kegiatan terjadwal',
                      style: TextStyle(color: AppPalette.textDim),
                    ),
                  )
                : ListView.builder(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    itemCount: activities.length,
                    itemBuilder: (context, i) {
                      final activity = activities[i];
                      final start = formatMinuteOfHalf(
                        activity.startMinute,
                        activity.ampmHalf,
                        is24h: true,
                      );
                      final end = formatMinuteOfHalf(
                        activity.endMinute,
                        activity.ampmHalf,
                        is24h: true,
                      );

                      return Padding(
                        padding: const EdgeInsets.only(bottom: 12),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            SizedBox(
                              width: 60,
                              child: Text(
                                start,
                                style: const TextStyle(
                                  fontSize: 14,
                                  color: AppPalette.textDim,
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            ),
                            Container(
                              width: 2,
                              height: 40,
                              margin: const EdgeInsets.symmetric(horizontal: 8),
                              color: Color(activity.colorValue),
                            ),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    activity.title,
                                    style: const TextStyle(
                                      fontSize: 16,
                                      fontWeight: FontWeight.w500,
                                    ),
                                  ),
                                  Text(
                                    'Sampai $end',
                                    style: const TextStyle(
                                      fontSize: 14,
                                      color: AppPalette.textDim,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}
