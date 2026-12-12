import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../data/repositories/sync_outbox_repository.dart';
import '../../../data/repositories/sync_consent_repository.dart';
import '../../../providers/intent_providers.dart';
import '../../../providers/providers.dart';
import '../../../services/firebase_sync_service.dart';
import '../../../services/activity_sync_coordinator.dart';
import '../../../services/habit_sync_coordinator.dart';
import 'goal_sync_conflicts_section.dart';
import 'activity_sync_conflicts_section.dart';
import 'habit_sync_conflicts_section.dart';
import 'task_sync_settings_section.dart';
import 'reflection_sync_settings_section.dart';
import 'focus_session_sync_settings_section.dart';
import 'daily_note_sync_settings_section.dart';
import 'sync_status_panel.dart';

class SyncStatusSettingsSection extends ConsumerStatefulWidget {
  const SyncStatusSettingsSection({super.key});

  @override
  ConsumerState<SyncStatusSettingsSection> createState() =>
      _SyncStatusSettingsSectionState();
}

class _SyncStatusSettingsSectionState
    extends ConsumerState<SyncStatusSettingsSection> {
  String? _consentUid;
  Future<bool>? _consentFuture;
  bool _syncing = false;
  String? _syncMessage;

  @override
  Widget build(BuildContext context) {
    final authState = ref.watch(authStateChangesProvider);
    return authState.when(
      loading: () => const SyncStatusPanel(signedIn: false, consented: false),
      error: (_, _) => const SyncStatusPanel(signedIn: false, consented: false),
      data: (user) {
        if (user == null || user.isAnonymous) {
          _consentUid = null;
          _consentFuture = null;
          return SyncStatusPanel(
            signedIn: false,
            consented: false,
            onSignIn: _signIn,
            onEmailSignIn: _signInWithEmail,
            syncMessage: _syncMessage,
          );
        }
        if (_consentUid != user.uid || _consentFuture == null) {
          _consentUid = user.uid;
          _consentFuture = ref
              .read(syncConsentRepositoryProvider)
              .hasConsent(user.uid);
        }
        return FutureBuilder<bool>(
          future: _consentFuture,
          builder: (context, snapshot) {
            return Column(
              children: [
                SyncStatusPanel(
                  signedIn: true,
                  consented: snapshot.data ?? false,
                  onRevoke: snapshot.data == true ? () => _revoke(user) : null,
                  onGrant: snapshot.hasData && snapshot.data != true
                      ? () => _grant(user)
                      : null,
                  onSync: snapshot.data == true ? _syncNow : null,
                  onSignOut: _signOut,
                  syncing: _syncing,
                  syncMessage: _syncMessage,
                ),
                ActivitySyncConsentControl(ownerUid: user.uid),
                const SizedBox(height: 8),
                HabitSyncConsentControl(ownerUid: user.uid),
                const SizedBox(height: 8),
                TaskSyncSettingsSection(ownerUid: user.uid),
                const SizedBox(height: 8),
                ReflectionSyncSettingsSection(ownerUid: user.uid),
                const SizedBox(height: 8),
                FocusSessionSyncSettingsSection(ownerUid: user.uid),
                const SizedBox(height: 8),
                DailyNoteSyncSettingsSection(ownerUid: user.uid),
                const SizedBox(height: 8),
                ActivitySyncConflictsSection(ownerUid: user.uid),
                HabitSyncConflictsSection(ownerUid: user.uid),
                GoalSyncConflictsSection(ownerUid: user.uid),
              ],
            );
          },
        );
      },
    );
  }

  Future<void> _signIn() async {
    try {
      await ref.read(firebaseSyncServiceProvider).signInWithGoogle();
      if (!mounted) return;
      setState(() => _syncMessage = null);
    } catch (_) {
      if (!mounted) return;
      setState(() => _syncMessage = 'Gagal masuk. Coba lagi nanti.');
    }
  }

  Future<void> _signInWithEmail() async {
    final credentials =
        await showDialog<({String email, String password, bool createAccount})>(
          context: context,
          builder: (_) => const EmailSyncCredentialsDialog(),
        );
    if (!mounted || credentials == null) return;
    try {
      final service = ref.read(firebaseSyncServiceProvider);
      if (credentials.createAccount) {
        await service.registerWithEmail(
          credentials.email,
          credentials.password,
        );
      } else {
        await service.signInWithEmail(credentials.email, credentials.password);
      }
      if (!mounted) return;
      setState(() => _syncMessage = null);
    } catch (_) {
      if (mounted) {
        setState(
          () => _syncMessage =
              'Belum bisa masuk. Periksa email dan kata sandi, lalu coba lagi.',
        );
      }
    }
  }

  Future<void> _grant(User user) async {
    final accepted = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Aktifkan sinkronisasi tujuan?'),
        content: const Text(
          'Fitrah Launcher akan mengirim dan mengambil tujuan untuk akun ini: judul, alasan, tanggal target, status pin, dan arsip. Perubahan tujuan lama yang masih lokal juga akan dikirim. Data lain tidak ikut. Kamu bisa mencabut persetujuan kapan saja.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Batal'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Setuju dan aktifkan'),
          ),
        ],
      ),
    );
    if (accepted != true || !mounted) return;
    try {
      await ref.read(firebaseSyncServiceProvider).grantSyncConsent();
      if (!mounted) return;
      setState(() {
        _consentUid = user.uid;
        _consentFuture = Future.value(true);
        _syncMessage =
            'Persetujuan aktif. Tujuan perangkat ini siap disinkronkan.';
      });
      await _syncNow();
    } catch (_) {
      if (!mounted) return;
      setState(() => _syncMessage = 'Persetujuan belum tersimpan. Coba lagi.');
    }
  }

  Future<void> _syncNow() async {
    if (_syncing) return;
    setState(() {
      _syncing = true;
      _syncMessage = null;
    });
    try {
      final result = await ref.read(goalSyncCoordinatorProvider).syncNow();
      if (!mounted) return;
      // A pull can apply a remote goal while Home is kept mounted behind this
      // settings route. Refresh the canonical stream so the launcher cue shows
      // the imported goal as soon as the user returns, without requiring a
      // full app restart.
      ref.invalidate(intentStateProvider);
      final parts = <String>[];
      if (result.downloaded > 0) {
        parts.add('${result.downloaded} tujuan diambil');
      }
      if (result.uploaded > 0) {
        parts.add('${result.uploaded} perubahan dikirim');
      }
      if (result.conflicts > 0) {
        parts.add('${result.conflicts} perlu dipilih');
      }
      setState(() {
        _syncMessage = parts.isEmpty
            ? 'Tujuan sudah terbaru.'
            : parts.join(' · ');
      });
    } catch (error) {
      if (!mounted) return;
      setState(
        () => _syncMessage = syncFailureMessage(
          error,
          fallback: 'Belum tersinkron. Data lokal tetap aman; coba lagi.',
        ),
      );
    } finally {
      if (mounted) setState(() => _syncing = false);
    }
  }

  Future<void> _revoke(User user) async {
    try {
      final service = ref.read(firebaseSyncServiceProvider);
      final store = ref.read(focusStoreProvider);
      if (store != null && store.isDurable) {
        final pending = await SyncOutboxRepository().pendingFor(
          store,
          user.uid,
          limit: 500,
          entityType: 'goal',
        );
        if (pending.isNotEmpty) {
          if (!mounted) return;
          final revokeAnyway = await showDialog<bool>(
            context: context,
            builder: (context) => AlertDialog(
              title: const Text('Perubahan belum tersinkron'),
              content: Text(
                '${pending.length == 500 ? '500 atau lebih' : pending.length} perubahan tujuan masih menunggu. Mencabut persetujuan menghentikan pengiriman; perubahan tetap tersimpan dan terikat ke akun ini. Jika persetujuan akun ini diaktifkan lagi nanti, antrean dapat dilanjutkan.',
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
          if (revokeAnyway != true || !mounted) return;
        }
      }
      if (service.currentUser?.uid != user.uid) {
        if (mounted) {
          setState(
            () => _syncMessage =
                'Akun berubah. Persetujuan tidak dicabut dari akun yang berbeda.',
          );
        }
        return;
      }
      await service.revokeSyncConsent();
      if (!mounted) return;
      setState(() {
        _consentUid = user.uid;
        _consentFuture = Future.value(false);
      });
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Persetujuan sinkronisasi dicabut.')),
      );
    } catch (_) {
      if (mounted) {
        setState(
          () => _syncMessage = 'Persetujuan belum bisa dicabut. Coba lagi.',
        );
      }
    }
  }

  Future<void> _signOut() async {
    try {
      final service = ref.read(firebaseSyncServiceProvider);
      final user = service.currentUser;
      final store = ref.read(focusStoreProvider);
      if (user != null && store != null && store.isDurable) {
        final outbox = SyncOutboxRepository();
        final pending = await outbox.pendingForSignOut(store, user.uid);
        if (pending.isNotEmpty) {
          if (!mounted) return;
          final count = pending.length > 500
              ? '500 atau lebih'
              : '${pending.length}';
          final shouldSignOut = await showDialog<bool>(
            context: context,
            builder: (context) => AlertDialog(
              title: const Text('Perubahan belum tersinkron'),
              content: Text(
                '$count perubahan masih menunggu. Antrean bisa mencakup tujuan, aktivitas, kebiasaan, tugas, refleksi, sesi fokus, atau catatan harian. Semuanya tetap tersimpan di perangkat dan terikat ke akun ini; tidak dipindahkan ke akun lain.',
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(context, false),
                  child: const Text('Tetap masuk'),
                ),
                FilledButton(
                  onPressed: () => Navigator.pop(context, true),
                  child: const Text('Keluar'),
                ),
              ],
            ),
          );
          if (shouldSignOut != true || !mounted) return;
        }
        if (service.currentUser?.uid != user.uid) {
          if (mounted) {
            setState(
              () => _syncMessage =
                  'Akun berubah. Keluar dibatalkan agar perubahan tetap terikat ke akun yang benar.',
            );
          }
          return;
        }
      }
      await service.signOut();
      if (!mounted) return;
      setState(() => _syncMessage = null);
    } catch (_) {
      if (mounted) {
        setState(() => _syncMessage = 'Belum bisa keluar. Coba lagi.');
      }
    }
  }
}

class EmailSyncCredentialsDialog extends StatefulWidget {
  const EmailSyncCredentialsDialog({super.key});

  @override
  State<EmailSyncCredentialsDialog> createState() =>
      _EmailSyncCredentialsDialogState();
}

class _EmailSyncCredentialsDialogState
    extends State<EmailSyncCredentialsDialog> {
  final _email = TextEditingController();
  final _password = TextEditingController();
  bool _createAccount = false;

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(_createAccount ? 'Buat akun' : 'Masuk ke akun'),
    content: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        TextField(
          controller: _email,
          keyboardType: TextInputType.emailAddress,
          autofillHints: const [AutofillHints.email],
          decoration: const InputDecoration(labelText: 'Email'),
        ),
        TextField(
          controller: _password,
          obscureText: true,
          autofillHints: const [AutofillHints.password],
          decoration: const InputDecoration(labelText: 'Kata sandi'),
        ),
        TextButton(
          onPressed: () => setState(() => _createAccount = !_createAccount),
          child: Text(
            _createAccount ? 'Sudah punya akun? Masuk' : 'Buat akun baru',
          ),
        ),
      ],
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Batal'),
      ),
      FilledButton(
        onPressed: () => Navigator.pop(context, (
          email: _email.text.trim(),
          password: _password.text,
          createAccount: _createAccount,
        )),
        child: Text(_createAccount ? 'Daftar' : 'Masuk'),
      ),
    ],
  );
}

class ActivitySyncConsentControl extends ConsumerStatefulWidget {
  const ActivitySyncConsentControl({required this.ownerUid, super.key});
  final String ownerUid;

  @override
  ConsumerState<ActivitySyncConsentControl> createState() =>
      _ActivitySyncConsentControlState();
}

class _ActivitySyncConsentControlState
    extends ConsumerState<ActivitySyncConsentControl> {
  late Future<bool> _consent = _read();
  bool _saving = false;
  bool _syncing = false;
  String? _message;

  Future<bool> _read() => ref
      .read(syncConsentRepositoryProvider)
      .hasActivityConsent(widget.ownerUid);

  @override
  Widget build(BuildContext context) => FutureBuilder<bool>(
    future: _consent,
    builder: (context, snapshot) => Column(
      children: [
        SwitchListTile(
          title: const Text('Sinkronkan aktivitas'),
          subtitle: const Text(
            'Jadwal, deskripsi, pengulangan, status selesai, dan durasi fokus. Persetujuan aktivitas terpisah dari tujuan.',
          ),
          value: snapshot.data == true,
          onChanged: snapshot.hasData && !_saving ? _change : null,
        ),
        if (snapshot.data == true)
          TextButton.icon(
            onPressed: _syncing ? null : _syncNow,
            icon: _syncing
                ? const SizedBox.square(
                    dimension: 16,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.sync),
            label: Text(
              _syncing
                  ? 'Menyinkronkan aktivitas…'
                  : 'Sinkronkan aktivitas sekarang',
            ),
          ),
        if (_message != null)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Text(_message!),
          ),
      ],
    ),
  );

  Future<void> _syncNow() async {
    final store = ref.read(focusStoreProvider);
    if (store == null) return;
    setState(() => _syncing = true);
    try {
      final result = await ActivitySyncCoordinator(
        service: ref.read(firebaseSyncServiceProvider),
        store: store,
      ).syncNow();
      if (mounted) {
        setState(
          () => _message =
              '${result.downloaded} diambil · ${result.uploaded} dikirim · ${result.conflicts} konflik',
        );
      }
    } catch (error) {
      if (mounted) {
        setState(
          () => _message = syncFailureMessage(
            error,
            fallback: 'Aktivitas belum tersinkron. Data lokal tetap aman.',
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _syncing = false);
    }
  }

  Future<void> _change(bool enabled) async {
    if (enabled) {
      final accepted = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Sinkronkan aktivitas?'),
          content: Text(SyncConsentRepository.activityDataScope.join('. ')),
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
    }
    setState(() => _saving = true);
    try {
      final service = ref.read(firebaseSyncServiceProvider);
      if (service.currentUser?.uid != widget.ownerUid) return;
      if (enabled) {
        await service.grantActivitySyncConsent();
      } else {
        final store = ref.read(focusStoreProvider);
        if (store != null && store.isDurable) {
          final pending = await SyncOutboxRepository().pendingFor(
            store,
            widget.ownerUid,
            limit: 500,
            entityType: 'activity',
          );
          if (pending.isNotEmpty && mounted) {
            final revokeAnyway = await showDialog<bool>(
              context: context,
              builder: (context) => AlertDialog(
                title: const Text('Aktivitas belum tersinkron'),
                content: Text(
                  '${pending.length == 500 ? '500 atau lebih' : pending.length} perubahan aktivitas masih menunggu. Persetujuan dicabut, tetapi perubahan tetap tersimpan dan terikat ke akun ini.',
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
            if (revokeAnyway != true || !mounted) return;
          }
        }
        await service.revokeActivitySyncConsent();
      }
      if (mounted) setState(() => _consent = _read());
      if (enabled) await _syncNow();
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }
}

class HabitSyncConsentControl extends ConsumerStatefulWidget {
  const HabitSyncConsentControl({required this.ownerUid, super.key});
  final String ownerUid;

  @override
  ConsumerState<HabitSyncConsentControl> createState() =>
      _HabitSyncConsentControlState();
}

class _HabitSyncConsentControlState
    extends ConsumerState<HabitSyncConsentControl> {
  late Future<bool> _consent = _read();
  bool _saving = false;
  bool _syncing = false;
  String? _message;

  Future<bool> _read() =>
      ref.read(syncConsentRepositoryProvider).hasHabitConsent(widget.ownerUid);

  @override
  Widget build(BuildContext context) => FutureBuilder<bool>(
    future: _consent,
    builder: (context, snapshot) => Column(
      children: [
        SwitchListTile(
          title: const Text('Sinkronkan habit & progres'),
          subtitle: const Text(
            'Habit, target, rencana, catatan progres, dan durasi timer. Daftar aplikasi yang diizinkan tetap hanya di perangkat ini.',
          ),
          value: snapshot.data == true,
          onChanged: snapshot.hasData && !_saving ? _change : null,
        ),
        if (snapshot.data == true)
          TextButton.icon(
            onPressed: _syncing ? null : _syncNow,
            icon: _syncing
                ? const SizedBox.square(
                    dimension: 16,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.sync),
            label: Text(
              _syncing ? 'Menyinkronkan habit…' : 'Sinkronkan habit sekarang',
            ),
          ),
        if (_message != null)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Text(_message!),
          ),
      ],
    ),
  );

  Future<void> _syncNow() async {
    final store = ref.read(focusStoreProvider);
    if (store == null) return;
    setState(() => _syncing = true);
    try {
      final result = await HabitSyncCoordinator(
        service: ref.read(firebaseSyncServiceProvider),
        store: store,
      ).syncNow();
      if (mounted) {
        setState(
          () => _message =
              '${result.downloaded} diambil · ${result.uploaded} dikirim · ${result.conflicts} perlu dipilih',
        );
      }
    } catch (error) {
      if (mounted) {
        setState(
          () => _message = syncFailureMessage(
            error,
            fallback: 'Habit belum tersinkron. Data lokal tetap aman.',
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _syncing = false);
    }
  }

  Future<void> _change(bool enabled) async {
    if (enabled) {
      final accepted = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Sinkronkan habit dan riwayat progres?'),
          content: Text(SyncConsentRepository.habitDataScope.join('. ')),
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
    }
    setState(() => _saving = true);
    try {
      final service = ref.read(firebaseSyncServiceProvider);
      if (service.currentUser?.uid != widget.ownerUid) return;
      if (enabled) {
        await service.grantHabitSyncConsent();
      } else {
        final store = ref.read(focusStoreProvider);
        if (store != null && store.isDurable) {
          final outbox = SyncOutboxRepository();
          final habitPending = await outbox.pendingFor(
            store,
            widget.ownerUid,
            limit: 500,
            entityType: 'habit',
          );
          final entryPending = await outbox.pendingFor(
            store,
            widget.ownerUid,
            limit: 500,
            entityType: 'habitEntry',
          );
          final pendingCount = habitPending.length + entryPending.length;
          if (pendingCount > 0 && mounted) {
            final revokeAnyway = await showDialog<bool>(
              context: context,
              builder: (context) => AlertDialog(
                title: const Text('Perubahan habit belum tersinkron'),
                content: Text(
                  '${pendingCount >= 1000 ? '1000 atau lebih' : pendingCount} perubahan masih menunggu. Data tetap di perangkat ini jika persetujuan dicabut.',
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
            if (revokeAnyway != true || !mounted) return;
          }
        }
        await service.revokeHabitSyncConsent();
      }
      if (mounted) setState(() => _consent = _read());
      if (enabled) await _syncNow();
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }
}
