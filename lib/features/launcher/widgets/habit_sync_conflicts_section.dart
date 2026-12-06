import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../data/repositories/habit_sync_repository.dart';
import '../../../data/repositories/sync_outbox_repository.dart';
import '../../../domain/sync_operation.dart';
import '../../../models/habit.dart';
import '../../../models/habit_entry.dart';
import '../../../providers/providers.dart';
import '../../../services/firebase_sync_service.dart';

class HabitSyncConflictsSection extends ConsumerStatefulWidget {
  const HabitSyncConflictsSection({super.key, required this.ownerUid});
  final String ownerUid;

  @override
  ConsumerState<HabitSyncConflictsSection> createState() =>
      _HabitSyncConflictsSectionState();
}

class _HabitSyncConflictsSectionState
    extends ConsumerState<HabitSyncConflictsSection> {
  late Future<
    ({
      List<SyncOperation> conflicts,
      List<Habit> habits,
      List<HabitEntry> entries,
    })
  >
  _snapshot;
  String? _busy;

  @override
  void initState() {
    super.initState();
    _snapshot = _load();
  }

  @override
  void didUpdateWidget(covariant HabitSyncConflictsSection oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.ownerUid != widget.ownerUid) _refresh();
  }

  Future<
    ({
      List<SyncOperation> conflicts,
      List<Habit> habits,
      List<HabitEntry> entries,
    })
  >
  _load() async {
    final service = ref.read(firebaseSyncServiceProvider);
    if (!service.isAuthenticated ||
        service.currentUser?.uid != widget.ownerUid ||
        !await service.hasHabitSyncConsent) {
      return (
        conflicts: const <SyncOperation>[],
        habits: const <Habit>[],
        entries: const <HabitEntry>[],
      );
    }
    final store = ref.read(focusStoreProvider);
    if (store == null || !store.isDurable) {
      throw StateError('Habit storage unavailable.');
    }
    final conflicts =
        (await SyncOutboxRepository().conflictsFor(store, widget.ownerUid))
            .where(
              (operation) =>
                  operation.entityType == 'habit' ||
                  operation.entityType == 'habitEntry',
            )
            .toList();
    return (
      conflicts: conflicts,
      habits: await store.habits.all(),
      entries: await store.habitEntrys.all(),
    );
  }

  void _refresh() => setState(() => _snapshot = _load());

  Future<void> _resolve(
    SyncOperation operation, {
    required bool keepLocal,
  }) async {
    setState(() => _busy = operation.operationId);
    try {
      final service = ref.read(firebaseSyncServiceProvider);
      await HabitSyncRepository(ref.read(focusStoreProvider)!).resolveConflict(
        operation,
        ownerUid: widget.ownerUid,
        keepLocal: keepLocal,
        isStillAuthorized: () async =>
            service.isAuthenticated &&
            service.currentUser?.uid == widget.ownerUid &&
            await service.hasHabitSyncConsent &&
            service.currentUser?.uid == widget.ownerUid,
      );
      if (mounted) _refresh();
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Konflik habit belum bisa diselesaikan.'),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = null);
    }
  }

  String _localSummary(
    SyncOperation operation,
    List<Habit> habits,
    List<HabitEntry> entries,
  ) {
    if (operation.entityType == 'habit') {
      final local = habits
          .where((row) => row.syncId == operation.entityKey)
          .firstOrNull;
      return local == null
          ? 'Habit di perangkat ini sudah dihapus'
          : local.name;
    }
    final local = entries
        .where((row) => row.syncId == operation.entityKey)
        .firstOrNull;
    if (local == null) return 'Catatan hari ini di perangkat ini sudah dihapus';
    final habit = habits.where((row) => row.id == local.habitId).firstOrNull;
    return '${habit?.name ?? 'Habit'} · ${local.dateString} · ${local.status.name} · ${local.valueCompleted}';
  }

  String _remoteSummary(SyncOperation operation) {
    if (operation.tombstone) return 'Dihapus dari perangkat lain';
    if (operation.entityType == 'habit') {
      return '${operation.payload['name']} · target ${operation.payload['target']}';
    }
    return '${operation.payload['dateString']} · ${operation.payload['status']} · ${operation.payload['valueCompleted']}';
  }

  @override
  Widget build(BuildContext context) => FutureBuilder(
    future: _snapshot,
    builder: (context, snapshot) {
      if (snapshot.connectionState != ConnectionState.done ||
          !snapshot.hasData ||
          snapshot.data!.conflicts.isEmpty) {
        return const SizedBox.shrink();
      }
      final data = snapshot.data!;
      final groups = <String, List<SyncOperation>>{};
      for (final operation in data.conflicts) {
        groups
            .putIfAbsent(
              '${operation.entityType}:${operation.entityKey}',
              () => [],
            )
            .add(operation);
      }
      return Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Perubahan habit perlu dipilih (${groups.length})',
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 6),
              const Text(
                'Kedua versi tersimpan lokal. Pilih versi yang ingin dipakai.',
              ),
              for (final group in groups.values) ...[
                const SizedBox(height: 8),
                Text(
                  'Di perangkat ini: ${_localSummary(group.first, data.habits, data.entries)}',
                ),
                for (final operation in group)
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            'Versi lain: ${_remoteSummary(operation)}',
                          ),
                        ),
                        TextButton(
                          onPressed: _busy == null
                              ? () => _resolve(operation, keepLocal: false)
                              : null,
                          child: const Text('Pakai versi ini'),
                        ),
                      ],
                    ),
                  ),
                TextButton(
                  onPressed: _busy == null
                      ? () => _resolve(group.last, keepLocal: true)
                      : null,
                  child: const Text('Pertahankan versi di perangkat ini'),
                ),
              ],
            ],
          ),
        ),
      );
    },
  );
}
