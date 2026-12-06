import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../data/repositories/sync_consent_repository.dart';
import '../../../data/repositories/sync_outbox_repository.dart';
import '../../../data/repositories/task_sync_repository.dart';
import '../../../domain/sync_operation.dart';
import '../../../providers/providers.dart';
import '../../../services/firebase_sync_service.dart';
import '../../../services/task_sync_coordinator.dart';

class TaskSyncSettingsSection extends ConsumerStatefulWidget {
  const TaskSyncSettingsSection({required this.ownerUid, super.key});
  final String ownerUid;

  @override
  ConsumerState<TaskSyncSettingsSection> createState() =>
      _TaskSyncSettingsSectionState();
}

class _TaskSyncSettingsSectionState
    extends ConsumerState<TaskSyncSettingsSection> {
  late Future<bool> _consent = _readConsent();
  late Future<List<SyncOperation>> _conflicts = _readConflicts();
  bool _busy = false;
  String? _message;

  Future<bool> _readConsent() =>
      ref.read(syncConsentRepositoryProvider).hasTaskConsent(widget.ownerUid);

  Future<List<SyncOperation>> _readConflicts() async {
    final store = ref.read(focusStoreProvider);
    if (store == null || !store.isDurable) return const [];
    return SyncOutboxRepository()
        .conflictsFor(store, widget.ownerUid, limit: 100)
        .then((all) => all.where((op) => op.entityType == 'task').toList());
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<bool>(
    future: _consent,
    builder: (context, snapshot) {
      final enabled = snapshot.data == true;
      return Column(
        children: [
          SwitchListTile(
            title: const Text('Sinkronkan tugas'),
            subtitle: const Text(
              'Judul, deskripsi, prioritas, tenggat, status selesai, dan subtugas. Tautan jadwal lokal tidak dikirim.',
            ),
            value: enabled,
            onChanged: snapshot.hasData && !_busy ? _changeConsent : null,
          ),
          if (enabled)
            TextButton.icon(
              onPressed: _busy ? null : _syncNow,
              icon: const Icon(Icons.sync),
              label: const Text('Sinkronkan tugas sekarang'),
            ),
          if (_message != null)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Text(_message!),
            ),
          if (enabled) _buildConflicts(),
        ],
      );
    },
  );

  Widget _buildConflicts() => FutureBuilder<List<SyncOperation>>(
    future: _conflicts,
    builder: (context, snapshot) {
      final conflicts = snapshot.data ?? const <SyncOperation>[];
      if (conflicts.isEmpty) return const SizedBox.shrink();
      return Column(
        children: [
          for (final operation in conflicts)
            Card(
              child: ListTile(
                title: Text(
                  operation.tombstone
                      ? 'Tugas dihapus di perangkat lain'
                      : (operation.payload['title'] as String? ?? 'Tugas'),
                ),
                subtitle: const Text(
                  'Perubahan bertabrakan. Pilih versi yang dipakai.',
                ),
                isThreeLine: true,
                trailing: Wrap(
                  spacing: 4,
                  children: [
                    TextButton(
                      onPressed: _busy ? null : () => _resolve(operation, true),
                      child: const Text('Versi lokal'),
                    ),
                    TextButton(
                      onPressed: _busy
                          ? null
                          : () => _resolve(operation, false),
                      child: const Text('Versi lain'),
                    ),
                  ],
                ),
              ),
            ),
        ],
      );
    },
  );

  Future<void> _changeConsent(bool enabled) async {
    if (enabled) {
      final accepted = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Sinkronkan tugas?'),
          content: Text(SyncConsentRepository.taskDataScope.join('. ')),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('Batal'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('Setuju'),
            ),
          ],
        ),
      );
      if (accepted != true || !mounted) return;
    } else {
      final store = ref.read(focusStoreProvider);
      if (store != null && store.isDurable) {
        final pending = await SyncOutboxRepository().pendingFor(
          store,
          widget.ownerUid,
          limit: 500,
          entityType: 'task',
        );
        if (pending.isNotEmpty && mounted) {
          final proceed = await showDialog<bool>(
            context: context,
            builder: (context) => AlertDialog(
              title: const Text('Tugas belum tersinkron'),
              content: Text(
                '${pending.length == 500 ? '500 atau lebih' : pending.length} perubahan tetap tersimpan lokal dan terikat ke akun ini jika persetujuan dicabut.',
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(context, false),
                  child: const Text('Kembali'),
                ),
                FilledButton(
                  onPressed: () => Navigator.pop(context, true),
                  child: const Text('Cabut persetujuan'),
                ),
              ],
            ),
          );
          if (proceed != true || !mounted) return;
        }
      }
    }
    setState(() => _busy = true);
    try {
      final service = ref.read(firebaseSyncServiceProvider);
      if (service.currentUser?.uid != widget.ownerUid) return;
      if (enabled) {
        await service.grantTaskSyncConsent();
      } else {
        await service.revokeTaskSyncConsent();
      }
      if (mounted) setState(() => _consent = _readConsent());
      if (enabled) await _syncNow();
    } catch (_) {
      if (mounted) {
        setState(() => _message = 'Persetujuan tugas belum diperbarui.');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _syncNow() async {
    final store = ref.read(focusStoreProvider);
    if (store == null) return;
    setState(() => _busy = true);
    try {
      final result = await TaskSyncCoordinator(
        service: ref.read(firebaseSyncServiceProvider),
        store: store,
      ).syncNow();
      if (mounted) {
        setState(() {
          _message =
              '${result.downloaded} diambil · ${result.uploaded} dikirim · ${result.conflicts} perlu ditinjau';
          _conflicts = _readConflicts();
        });
      }
    } catch (error) {
      if (mounted) {
        setState(
          () => _message = syncFailureMessage(
            error,
            fallback: 'Tugas belum tersinkron. Perubahan lokal tetap aman.',
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _resolve(SyncOperation operation, bool keepLocal) async {
    final store = ref.read(focusStoreProvider);
    final service = ref.read(firebaseSyncServiceProvider);
    if (store == null || service.currentUser?.uid != widget.ownerUid) return;
    setState(() => _busy = true);
    try {
      await TaskSyncRepository(store).resolveConflict(
        operation,
        ownerUid: widget.ownerUid,
        keepLocal: keepLocal,
        isStillAuthorized: () async =>
            service.currentUser?.uid == widget.ownerUid &&
            service.isAuthenticated &&
            await service.hasTaskSyncConsent &&
            service.currentUser?.uid == widget.ownerUid,
      );
      if (mounted) {
        setState(() {
          _message = 'Konflik tugas diselesaikan.';
          _conflicts = _readConflicts();
        });
      }
    } catch (_) {
      if (mounted) {
        setState(
          () => _message =
              'Konflik belum diselesaikan. Perubahan lokal tetap aman.',
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }
}
