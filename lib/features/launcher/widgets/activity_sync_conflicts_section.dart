import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../data/repositories/activity_sync_repository.dart';
import '../../../data/repositories/sync_outbox_repository.dart';
import '../../../domain/sync_operation.dart';
import '../../../models/activity.dart';
import '../../../providers/providers.dart';
import '../../../services/firebase_sync_service.dart';

class ActivitySyncConflictsSection extends ConsumerStatefulWidget {
  const ActivitySyncConflictsSection({super.key, required this.ownerUid});
  final String ownerUid;

  @override
  ConsumerState<ActivitySyncConflictsSection> createState() =>
      _ActivitySyncConflictsSectionState();
}

class _ActivitySyncConflictsSectionState
    extends ConsumerState<ActivitySyncConflictsSection> {
  late Future<({List<SyncOperation> conflicts, List<Activity> activities})>
  _snapshot;
  String? _busy;

  @override
  void initState() {
    super.initState();
    _snapshot = _load();
  }

  @override
  void didUpdateWidget(covariant ActivitySyncConflictsSection oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.ownerUid != widget.ownerUid) _refresh();
  }

  Future<({List<SyncOperation> conflicts, List<Activity> activities})>
  _load() async {
    final service = ref.read(firebaseSyncServiceProvider);
    if (!service.isAuthenticated ||
        service.currentUser?.uid != widget.ownerUid ||
        !await service.hasActivitySyncConsent) {
      return (
        conflicts: const <SyncOperation>[],
        activities: const <Activity>[],
      );
    }
    final store = ref.read(focusStoreProvider);
    if (store == null || !store.isDurable) {
      throw StateError('Activity storage unavailable.');
    }
    final outbox = SyncOutboxRepository();
    final conflicts = (await outbox.conflictsFor(
      store,
      widget.ownerUid,
    )).where((operation) => operation.entityType == 'activity').toList();
    return (conflicts: conflicts, activities: await store.activitys.all());
  }

  void _refresh() => setState(() => _snapshot = _load());

  Future<void> _resolve(
    SyncOperation operation, {
    required bool keepLocal,
  }) async {
    setState(() => _busy = '${operation.entityKey}:${operation.operationId}');
    try {
      final syncService = ref.read(firebaseSyncServiceProvider);
      await ActivitySyncRepository(
        ref.read(focusStoreProvider)!,
      ).resolveConflict(
        operation,
        ownerUid: widget.ownerUid,
        keepLocal: keepLocal,
        isStillAuthorized: () async =>
            syncService.isAuthenticated &&
            syncService.currentUser?.uid == widget.ownerUid &&
            await syncService.hasActivitySyncConsent &&
            syncService.currentUser?.uid == widget.ownerUid,
      );
      if (mounted) _refresh();
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Perubahan jadwal belum bisa diselesaikan.'),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = null);
    }
  }

  String _localSummary(Activity? activity) => activity == null
      ? 'Jadwal sudah dihapus di perangkat ini'
      : '${activity.title} · ${activity.date.year}-${activity.date.month.toString().padLeft(2, '0')}-${activity.date.day.toString().padLeft(2, '0')} · ${activity.startMinute}-${activity.endMinute}';

  String _remoteSummary(SyncOperation operation) => operation.tombstone
      ? 'Jadwal dihapus di perangkat lain'
      : '${operation.payload['title']} · ${operation.payload['date']} · ${operation.payload['startMinute']}-${operation.payload['endMinute']}';

  @override
  Widget build(BuildContext context) => FutureBuilder(
    future: _snapshot,
    builder: (context, snapshot) {
      final data = snapshot.data;
      if (data == null || data.conflicts.isEmpty) {
        return const SizedBox.shrink();
      }
      final byEntity = <String, List<SyncOperation>>{};
      for (final operation in data.conflicts) {
        byEntity.putIfAbsent(operation.entityKey, () => []).add(operation);
      }
      final colors = Theme.of(context).colorScheme;
      return Card(
        color: colors.surfaceContainerLow,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Jadwal perlu dipilih',
                style: TextStyle(fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 6),
              const Text(
                'Kedua versi tersimpan di perangkat ini. Pilih versi yang ingin dipakai.',
              ),
              for (final entry in byEntity.entries)
                Card(
                  color: colors.surfaceContainerHigh,
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Di perangkat ini: ${_localSummary(data.activities.where((a) => a.syncId == entry.key).firstOrNull)}',
                        ),
                        for (final operation in entry.value)
                          Padding(
                            padding: const EdgeInsets.only(top: 8),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Versi perangkat lain: ${_remoteSummary(operation)}',
                                ),
                                TextButton(
                                  onPressed: _busy == null
                                      ? () => _resolve(
                                          operation,
                                          keepLocal: false,
                                        )
                                      : null,
                                  child: const Text('Pakai versi ini'),
                                ),
                              ],
                            ),
                          ),
                        TextButton(
                          onPressed: _busy == null
                              ? () =>
                                    _resolve(entry.value.last, keepLocal: true)
                              : null,
                          child: const Text('Pertahankan versi perangkat ini'),
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        ),
      );
    },
  );
}
