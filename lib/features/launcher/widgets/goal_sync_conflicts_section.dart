import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../data/repositories/intent_repository.dart';
import '../../../data/repositories/sync_outbox_repository.dart';
import '../../../domain/focus_intent.dart';
import '../../../domain/sync_operation.dart';
import '../../../providers/intent_providers.dart';
import '../../../providers/providers.dart';
import '../../../services/firebase_sync_service.dart';

class GoalSyncConflictsSection extends ConsumerStatefulWidget {
  const GoalSyncConflictsSection({super.key, required this.ownerUid});

  final String ownerUid;

  @override
  ConsumerState<GoalSyncConflictsSection> createState() =>
      _GoalSyncConflictsSectionState();
}

class _GoalSyncConflictsSectionState
    extends ConsumerState<GoalSyncConflictsSection> {
  late Future<({List<SyncOperation> conflicts, IntentState state})> _snapshot;
  String? _resolving;

  @override
  void initState() {
    super.initState();
    _snapshot = _load();
  }

  @override
  void didUpdateWidget(covariant GoalSyncConflictsSection oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.ownerUid != widget.ownerUid) _refresh();
  }

  Future<({List<SyncOperation> conflicts, IntentState state})> _load() async {
    final store = ref.read(focusStoreProvider);
    if (store == null || !store.isDurable) {
      throw StateError('Penyimpanan tujuan tidak tersedia.');
    }
    final results = await Future.wait<Object>([
      SyncOutboxRepository().conflictsFor(store, widget.ownerUid),
      ref.read(intentRepositoryProvider).read(),
    ]);
    return (
      conflicts: (results[0] as List<SyncOperation>)
          .where((operation) => operation.entityType == 'goal')
          .toList(),
      state: results[1] as IntentState,
    );
  }

  void _refresh() => setState(() => _snapshot = _load());

  Future<void> _resolve(
    SyncOperation operation, {
    required bool keepLocal,
  }) async {
    setState(() => _resolving = operation.operationId);
    try {
      final syncService = ref.read(firebaseSyncServiceProvider);
      final result = await ref
          .read(intentRepositoryProvider)
          .resolveRemoteGoalConflict(
            operation,
            ownerUid: widget.ownerUid,
            keepLocal: keepLocal,
            isStillAuthorized: () async =>
                syncService.isAuthenticated &&
                syncService.currentUser?.uid == widget.ownerUid &&
                await syncService.hasSyncConsent &&
                syncService.currentUser?.uid == widget.ownerUid,
          );
      if (!mounted) return;
      if (result == RemoteGoalApplyResult.conflict) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Konflik belum berubah. Muat ulang sebelum memilih.'),
          ),
        );
      } else {
        _refresh();
      }
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Konflik belum bisa diselesaikan.')),
      );
    } finally {
      if (mounted) setState(() => _resolving = null);
    }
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
      final colors = Theme.of(context).colorScheme;
      return Card(
        color: colors.surfaceContainerLow,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Tujuan perlu dipilih (${data.conflicts.length})',
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 6),
              Text(
                'Tujuan di perangkat ini dan versi dari perangkat lain sama-sama berubah. Pilih versi yang ingin dipakai.',
                style: TextStyle(color: colors.onSurfaceVariant),
              ),
              const SizedBox(height: 12),
              for (final operation in data.conflicts)
                _buildConflict(operation, data.state),
            ],
          ),
        ),
      );
    },
  );

  Widget _buildConflict(SyncOperation operation, IntentState state) {
    final colors = Theme.of(context).colorScheme;
    final remote = operation.tombstone
        ? null
        : IntentGoal.fromJson(Map<String, dynamic>.from(operation.payload));
    final local = state.goals
        .where((goal) => goal.id == operation.entityKey)
        .firstOrNull;
    final busy = _resolving == operation.operationId;
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: colors.surfaceContainerHigh,
          borderRadius: BorderRadius.circular(14),
        ),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Di perangkat ini'),
              Text(
                local?.title ?? 'Tujuan ini sudah tidak ada di perangkat ini',
                style: const TextStyle(fontSize: 16),
              ),
              const SizedBox(height: 10),
              const Text('Versi dari perangkat lain'),
              Text(
                remote?.title ?? 'Tujuan ini dihapus',
                style: const TextStyle(fontSize: 16),
              ),
              if (busy) ...[
                const SizedBox(height: 10),
                const LinearProgressIndicator(),
              ] else ...[
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  children: [
                    OutlinedButton(
                      onPressed: local == null
                          ? null
                          : () => _resolve(operation, keepLocal: true),
                      child: const Text('Pertahankan versi ini'),
                    ),
                    FilledButton(
                      onPressed: () => _resolve(operation, keepLocal: false),
                      child: Text(
                        operation.tombstone
                            ? 'Hapus di perangkat ini'
                            : 'Pakai versi perangkat lain',
                      ),
                    ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
