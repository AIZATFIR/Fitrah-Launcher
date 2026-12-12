import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../data/repositories/daily_note_sync_repository.dart';
import '../../../data/repositories/sync_consent_repository.dart';
import '../../../data/repositories/sync_outbox_repository.dart';
import '../../../domain/sync_operation.dart';
import '../../../models/daily_note.dart';
import '../../../providers/providers.dart';
import '../../../services/daily_note_sync_coordinator.dart';
import '../../../services/firebase_sync_service.dart';

class DailyNoteSyncSettingsSection extends ConsumerStatefulWidget {
  const DailyNoteSyncSettingsSection({required this.ownerUid, super.key});
  final String ownerUid;

  @override
  ConsumerState<DailyNoteSyncSettingsSection> createState() =>
      _DailyNoteSyncSettingsSectionState();
}

class _DailyNoteSyncSettingsSectionState
    extends ConsumerState<DailyNoteSyncSettingsSection> {
  late Future<bool> _consent = ref
      .read(syncConsentRepositoryProvider)
      .hasDailyNoteConsent(widget.ownerUid);
  late Future<List<SyncOperation>> _conflicts = _readConflicts();
  bool _busy = false;
  String? _message;

  Future<List<SyncOperation>> _readConflicts() async {
    final store = ref.read(focusStoreProvider);
    if (store == null || !store.isDurable) return const [];
    final rows = await SyncOutboxRepository().conflictsFor(
      store,
      widget.ownerUid,
      limit: 500,
    );
    final byDate = <String, SyncOperation>{};
    for (final row in rows.where((op) => op.entityType == 'dailyNote')) {
      final previous = byDate[row.entityKey];
      final revision = row.tombstone
          ? row.baseRevision + 1
          : row.payload['revision'] as int;
      final previousRevision = previous == null
          ? -1
          : previous.tombstone
          ? previous.baseRevision + 1
          : previous.payload['revision'] as int;
      if (revision > previousRevision) byDate[row.entityKey] = row;
    }
    return byDate.values.toList()
      ..sort((a, b) => a.entityKey.compareTo(b.entityKey));
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<bool>(
    future: _consent,
    builder: (context, snapshot) {
      final enabled = snapshot.data == true;
      return Column(
        children: [
          SwitchListTile(
            title: const Text('Sinkronkan catatan harian'),
            subtitle: const Text(
              'Tanggal dan isi catatan scratchpad. Persetujuan ini terpisah; catatan tetap lokal sampai diaktifkan.',
            ),
            value: enabled,
            onChanged: snapshot.hasData && !_busy ? _changeConsent : null,
          ),
          if (enabled)
            TextButton.icon(
              onPressed: _busy ? null : _syncNow,
              icon: const Icon(Icons.sync),
              label: const Text('Sinkronkan catatan sekarang'),
            ),
          if (_message != null)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Text(_message!),
            ),
          if (enabled) _conflictList(),
        ],
      );
    },
  );

  Widget _conflictList() => FutureBuilder<List<SyncOperation>>(
    future: _conflicts,
    builder: (context, snapshot) {
      final conflicts = snapshot.data ?? const <SyncOperation>[];
      if (conflicts.isEmpty) return const SizedBox.shrink();
      return Column(
        children: [
          for (final operation in conflicts)
            Card(
              child: ExpansionTile(
                title: Text('Catatan ${operation.entityKey} perlu ditinjau'),
                subtitle: const Text(
                  'Kedua versi disimpan sampai kamu memilih.',
                ),
                childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                children: [
                  FutureBuilder<DailyNote?>(
                    future: ref
                        .read(dailyNoteSyncRepositoryProvider)
                        .get(operation.entityKey),
                    builder: (context, local) => Align(
                      alignment: Alignment.centerLeft,
                      child: Text(
                        'Perangkat ini\n${local.data?.text ?? '(catatan dihapus)'}',
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: Text(
                      'Perangkat lain\n${operation.tombstone ? '(catatan dihapus)' : operation.payload['text'] as String}',
                    ),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    children: [
                      TextButton(
                        onPressed: _busy
                            ? null
                            : () => _resolve(operation, true),
                        child: const Text('Tetap pakai perangkat ini'),
                      ),
                      TextButton(
                        onPressed: _busy
                            ? null
                            : () => _resolve(operation, false),
                        child: const Text('Pakai versi lain'),
                      ),
                    ],
                  ),
                ],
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
          title: const Text('Sinkronkan catatan harian?'),
          content: Text(SyncConsentRepository.dailyNoteDataScope.join('. ')),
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
          entityType: 'dailyNote',
        );
        if (pending.isNotEmpty && mounted) {
          final proceed = await showDialog<bool>(
            context: context,
            builder: (context) => AlertDialog(
              title: const Text('Catatan belum tersinkron'),
              content: Text(
                '${pending.length} perubahan tetap tersimpan di perangkat ini dan tidak berpindah akun.',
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
        await service.grantDailyNoteSyncConsent();
      } else {
        await service.revokeDailyNoteSyncConsent();
      }
      if (mounted) {
        setState(
          () => _consent = ref
              .read(syncConsentRepositoryProvider)
              .hasDailyNoteConsent(widget.ownerUid),
        );
      }
      if (enabled) await _syncNow();
    } catch (_) {
      if (mounted) {
        setState(() => _message = 'Persetujuan catatan belum diperbarui.');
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
      final result = await DailyNoteSyncCoordinator(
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
            fallback: 'Catatan belum tersinkron. Versi lokal tetap aman.',
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _resolve(SyncOperation operation, bool keepLocal) async {
    final store = ref.read(focusStoreProvider);
    if (store == null) return;
    setState(() => _busy = true);
    try {
      final service = ref.read(firebaseSyncServiceProvider);
      final uid = widget.ownerUid;
      await DailyNoteSyncRepository(store).resolveConflict(
        uid,
        operation,
        keepLocal: keepLocal,
        isStillAuthorized: () async =>
            service.currentUser?.uid == uid &&
            service.isAuthenticated &&
            await service.hasDailyNoteSyncConsent,
      );
      if (mounted) {
        setState(() {
          _conflicts = _readConflicts();
          _message = keepLocal
              ? 'Versi lokal akan dikirim sebagai pembaruan.'
              : 'Versi lain diterapkan.';
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() => _message = 'Konflik belum dapat diselesaikan.');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }
}
