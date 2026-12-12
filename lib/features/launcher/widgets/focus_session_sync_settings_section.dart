import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../data/repositories/sync_consent_repository.dart';
import '../../../data/repositories/sync_outbox_repository.dart';
import '../../../domain/sync_operation.dart';
import '../../../models/terminal_focus_session.dart';
import '../../../providers/providers.dart';
import '../../../services/firebase_sync_service.dart';
import '../../../services/focus_session_sync_coordinator.dart';

class FocusSessionSyncSettingsSection extends ConsumerStatefulWidget {
  const FocusSessionSyncSettingsSection({required this.ownerUid, super.key});
  final String ownerUid;

  @override
  ConsumerState<FocusSessionSyncSettingsSection> createState() =>
      _FocusSessionSyncSettingsSectionState();
}

class _FocusSessionSyncSettingsSectionState
    extends ConsumerState<FocusSessionSyncSettingsSection> {
  late Future<bool> _consent = _readConsent();
  late Future<List<SyncOperation>> _conflicts = _readConflicts();
  bool _busy = false;
  String? _message;

  Future<bool> _readConsent() => ref
      .read(syncConsentRepositoryProvider)
      .hasFocusSessionConsent(widget.ownerUid);

  Future<List<SyncOperation>> _readConflicts() async {
    final store = ref.read(focusStoreProvider);
    if (store == null || !store.isDurable) return const [];
    final operations = await SyncOutboxRepository().conflictsFor(
      store,
      widget.ownerUid,
      limit: 500,
    );
    return operations
        .where((operation) => operation.entityType == 'focusSession')
        .toList();
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<bool>(
    future: _consent,
    builder: (context, snapshot) {
      final enabled = snapshot.data == true;
      return Column(
        children: [
          SwitchListTile(
            title: const Text('Sinkronkan sesi fokus'),
            subtitle: const Text(
              'Riwayat sesi di perangkat ini dan perangkat lain. Aktif hanya setelah persetujuan.',
            ),
            value: enabled,
            onChanged: snapshot.hasData && !_busy ? _changeConsent : null,
          ),
          if (enabled)
            TextButton.icon(
              onPressed: _busy ? null : _syncNow,
              icon: const Icon(Icons.sync),
              label: const Text('Sinkronkan sesi sekarang'),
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
                title: const Text('Sesi fokus perlu ditinjau'),
                subtitle: const Text(
                  'Bukti ini tidak digabung atau dihitung dua kali.',
                ),
                childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                children: [
                  FutureBuilder<List<TerminalFocusSession>>(
                    future: _findOverlappingLocal(operation),
                    builder: (context, snapshot) {
                      final local = snapshot.data ?? const [];
                      return Align(
                        alignment: Alignment.centerLeft,
                        child: Text(
                          [
                            if (local.isNotEmpty)
                              'Perangkat ini\n${local.map(_describe).join('\n')}',
                            'Perangkat lain\n${_describePayload(operation.payload)}',
                            'Kedua bukti tersimpan terpisah. Bukti dari perangkat lain tidak masuk ke total waktu perangkat ini.',
                          ].join('\n\n'),
                        ),
                      );
                    },
                  ),
                  const SizedBox(height: 8),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: TextButton(
                      onPressed: _busy ? null : () => _markReviewed(operation),
                      child: const Text('Tandai sudah ditinjau'),
                    ),
                  ),
                ],
              ),
            ),
        ],
      );
    },
  );

  Future<List<TerminalFocusSession>> _findOverlappingLocal(
    SyncOperation operation,
  ) async {
    final store = ref.read(focusStoreProvider);
    final remoteStart = DateTime.tryParse(
      operation.payload['startedAtUtc'] as String? ?? '',
    );
    final remoteEnd = DateTime.tryParse(
      operation.payload['completedAtUtc'] as String? ?? '',
    );
    if (store == null || remoteStart == null || remoteEnd == null) {
      return const [];
    }
    final sessions = await store.terminalFocusSessions.all();
    return sessions
        .where(
          (local) =>
              local.sessionId != operation.entityKey &&
              local.status != TerminalSessionStatus.cancelled &&
              remoteEnd.isAfter(remoteStart) &&
              local.completedAt.isAfter(local.startedAt) &&
              local.startedAt.isBefore(remoteEnd) &&
              remoteStart.isBefore(local.completedAt),
        )
        .toList();
  }

  String _describe(TerminalFocusSession session) =>
      '${session.titleSnapshot} · ${session.actualDurationSeconds ~/ 60} mnt · ${session.startedAt.toLocal()}';

  String _describePayload(Map<String, Object?> payload) =>
      '${payload['titleSnapshot']} · ${(payload['actualDurationSeconds'] as int) ~/ 60} mnt · ${payload['startedAtUtc']}';

  Future<void> _changeConsent(bool enabled) async {
    if (enabled) {
      final accepted = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Sinkronkan sesi fokus?'),
          content: Text(SyncConsentRepository.focusSessionDataScope.join('. ')),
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
          entityType: 'focusSession',
        );
        if (pending.isNotEmpty && mounted) {
          final proceed = await showDialog<bool>(
            context: context,
            builder: (context) => AlertDialog(
              title: const Text('Sesi belum tersinkron'),
              content: Text(
                '${pending.length} bukti sesi tetap di perangkat ini dan tidak akan berpindah akun.',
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
        await service.grantFocusSessionSyncConsent();
      } else {
        await service.revokeFocusSessionSyncConsent();
      }
      if (mounted) setState(() => _consent = _readConsent());
      if (enabled) await _syncNow();
    } catch (_) {
      if (mounted) {
        setState(() => _message = 'Izin sesi fokus belum diperbarui.');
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
      final result = await FocusSessionSyncCoordinator(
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
            fallback: 'Belum tersinkron. Riwayat lokal tetap aman.',
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _markReviewed(SyncOperation operation) async {
    final store = ref.read(focusStoreProvider);
    if (store == null) return;
    setState(() => _busy = true);
    try {
      await SyncOutboxRepository().resolveConflict(
        store,
        widget.ownerUid,
        operation.operationId,
      );
      if (mounted) {
        setState(() {
          _conflicts = _readConflicts();
          _message =
              'Bukti tetap tersimpan; peninjauan dicatat di perangkat ini.';
        });
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }
}
