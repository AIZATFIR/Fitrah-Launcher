import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../data/repositories/reflection_sync_repository.dart';
import '../../../data/repositories/sync_consent_repository.dart';
import '../../../data/repositories/sync_outbox_repository.dart';
import '../../../domain/sync_operation.dart';
import '../../../providers/providers.dart';
import '../../../providers/sadar_providers.dart';
import '../../../services/firebase_sync_service.dart';
import '../../../services/reflection_sync_coordinator.dart';

class ReflectionSyncSettingsSection extends ConsumerStatefulWidget {
  const ReflectionSyncSettingsSection({required this.ownerUid, super.key});
  final String ownerUid;

  @override
  ConsumerState<ReflectionSyncSettingsSection> createState() =>
      _ReflectionSyncSettingsSectionState();
}

class _ReflectionSyncSettingsSectionState
    extends ConsumerState<ReflectionSyncSettingsSection> {
  late Future<bool> _consent = _readConsent();
  late Future<List<SyncOperation>> _conflicts = _readConflicts();
  bool _busy = false;
  String? _message;

  Future<bool> _readConsent() => ref
      .read(syncConsentRepositoryProvider)
      .hasReflectionConsent(widget.ownerUid);

  Future<List<SyncOperation>> _readConflicts() async {
    final store = ref.read(focusStoreProvider);
    if (store == null || !store.isDurable) return const [];
    return SyncOutboxRepository()
        .conflictsFor(store, widget.ownerUid, limit: 100)
        .then(
          (all) => all.where((op) => op.entityType == 'reflection').toList(),
        );
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<bool>(
    future: _consent,
    builder: (context, snapshot) {
      final enabled = snapshot.data == true;
      return Column(
        children: [
          SwitchListTile(
            title: const Text('Sinkronkan refleksi harian'),
            subtitle: const Text(
              'Perasaan, tulisan refleksi, dan jumlah kegiatan. Aktif hanya setelah persetujuan.',
            ),
            value: enabled,
            onChanged: snapshot.hasData && !_busy ? _changeConsent : null,
          ),
          if (enabled)
            TextButton.icon(
              onPressed: _busy ? null : _syncNow,
              icon: const Icon(Icons.sync),
              label: const Text('Sinkronkan refleksi sekarang'),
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
              child: ExpansionTile(
                title: Text('Refleksi ${operation.entityKey}'),
                subtitle: const Text(
                  'Diedit di dua perangkat. Pilih tulisan yang dipakai.',
                ),
                childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                children: [
                  FutureBuilder(
                    future: ref
                        .read(sadarRepoProvider)
                        .getDailyReflection(operation.entityKey),
                    builder: (context, snapshot) {
                      final local = snapshot.data;
                      return Align(
                        alignment: Alignment.centerLeft,
                        child: Text(
                          'Di perangkat ini\n${[local?.proudOfToday ?? '', local?.note ?? ''].where((text) => text.isNotEmpty).join('\n\n')}',
                        ),
                      );
                    },
                  ),
                  const SizedBox(height: 12),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: Text(
                      'Versi perangkat lain\n${[operation.payload['proudOfToday'] as String? ?? '', operation.payload['note'] as String? ?? ''].where((text) => text.isNotEmpty).join('\n\n')}',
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
          title: const Text('Sinkronkan refleksi harian?'),
          content: Text(SyncConsentRepository.reflectionDataScope.join('. ')),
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
          entityType: 'reflection',
        );
        if (pending.isNotEmpty && mounted) {
          final proceed = await showDialog<bool>(
            context: context,
            builder: (context) => AlertDialog(
              title: const Text('Refleksi belum tersinkron'),
              content: Text(
                '${pending.length} perubahan tetap di perangkat ini dan tidak akan berpindah akun.',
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
        await service.grantReflectionSyncConsent();
      } else {
        await service.revokeReflectionSyncConsent();
      }
      if (mounted) setState(() => _consent = _readConsent());
      if (enabled) await _syncNow();
    } catch (_) {
      if (mounted) setState(() => _message = 'Izin refleksi belum diperbarui.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _syncNow() async {
    final store = ref.read(focusStoreProvider);
    if (store == null) return;
    setState(() => _busy = true);
    try {
      final result = await ReflectionSyncCoordinator(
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
            fallback: 'Belum tersinkron. Tulisan lokal tetap aman.',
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
      await ReflectionSyncRepository(store).resolveConflict(
        operation,
        ownerUid: widget.ownerUid,
        keepLocal: keepLocal,
        isStillAuthorized: () async =>
            service.currentUser?.uid == widget.ownerUid &&
            service.isAuthenticated &&
            await service.hasReflectionSyncConsent &&
            service.currentUser?.uid == widget.ownerUid,
      );
      ref.invalidate(dailyReflectionProvider(operation.entityKey));
      if (mounted) {
        setState(() {
          _conflicts = _readConflicts();
          _message = 'Pilihan refleksi disimpan.';
        });
        await _syncNow();
      }
    } catch (_) {
      if (mounted) setState(() => _message = 'Konflik belum terselesaikan.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }
}
