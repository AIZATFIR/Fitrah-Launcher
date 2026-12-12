import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme.dart';
import '../../../services/firebase_sync_service.dart';
import '../../launcher/widgets/focus_session_sync_settings_section.dart';
import '../../launcher/widgets/reflection_sync_settings_section.dart';
import '../../launcher/widgets/sync_status_settings_section.dart';

class SadarSyncSettingsSheet extends ConsumerStatefulWidget {
  const SadarSyncSettingsSheet({super.key});

  @override
  ConsumerState<SadarSyncSettingsSheet> createState() =>
      _SadarSyncSettingsSheetState();
}

class _SadarSyncSettingsSheetState
    extends ConsumerState<SadarSyncSettingsSheet> {
  String? _message;
  bool _busy = false;

  @override
  Widget build(BuildContext context) {
    final auth = ref.watch(authStateChangesProvider);
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 36,
                  height: 4,
                  decoration: BoxDecoration(
                    color: BookpaperPalette.stroke,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 20),
              Text(
                'Sinkronisasi Sadar',
                style: Theme.of(context).textTheme.titleLarge?.copyWith(
                  color: BookpaperPalette.text,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 6),
              const Text(
                'Sadar tetap berjalan tanpa akun. Pilih sendiri data yang ingin dibawa ke perangkat lain.',
                style: TextStyle(color: BookpaperPalette.textDim, height: 1.4),
              ),
              const SizedBox(height: 16),
              auth.when(
                loading: () => const Center(
                  child: Padding(
                    padding: EdgeInsets.all(20),
                    child: CircularProgressIndicator(),
                  ),
                ),
                error: (_, _) => _accountCard(context, null),
                data: (user) => _accountCard(
                  context,
                  user == null || user.isAnonymous ? null : user,
                ),
              ),
              if (_message != null) ...[
                const SizedBox(height: 8),
                Text(
                  _message!,
                  style: const TextStyle(color: BookpaperPalette.textDim),
                ),
              ],
              auth.valueOrNull != null && !auth.value!.isAnonymous
                  ? SadarSyncDataScopes(ownerUid: auth.value!.uid)
                  : const SizedBox.shrink(),
            ],
          ),
        ),
      ),
    );
  }

  Widget _accountCard(BuildContext context, User? user) => Card(
    color: BookpaperPalette.card,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(18),
      side: const BorderSide(color: BookpaperPalette.stroke),
    ),
    child: Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.cloud_outlined, color: BookpaperPalette.accent),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  user == null ? 'Hanya tersimpan di perangkat' : 'Akun terhubung',
                  style: const TextStyle(
                    color: BookpaperPalette.text,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            user == null
                ? 'Belum ada data yang dikirim. Masuk akun tidak wajib.'
                : '${user.email ?? 'Akun Firebase'} · belum ada data yang disinkronkan kecuali izin di bawah aktif.',
            style: const TextStyle(
              color: BookpaperPalette.textDim,
              height: 1.4,
            ),
          ),
          if (user == null) ...[
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 4,
              children: [
                OutlinedButton.icon(
                  onPressed: _busy ? null : _signInWithGoogle,
                  icon: const Icon(Icons.account_circle_outlined),
                  label: const Text('Masuk dengan Google'),
                ),
                TextButton(
                  onPressed: _busy ? null : _signInWithEmail,
                  child: const Text('Masuk atau daftar dengan email'),
                ),
              ],
            ),
          ] else ...[
            const SizedBox(height: 4),
            Align(
              alignment: Alignment.centerRight,
              child: TextButton(
                onPressed: _busy ? null : _signOut,
                child: const Text('Keluar dari akun'),
              ),
            ),
            const Text(
              'Perubahan yang belum terkirim tetap tersimpan di perangkat dan terkait ke akun ini.',
              style: TextStyle(
                color: BookpaperPalette.textDim,
                fontSize: 12,
                height: 1.35,
              ),
            ),
          ],
        ],
      ),
    ),
  );

  Future<void> _signInWithGoogle() async {
    setState(() => _busy = true);
    try {
      await ref.read(firebaseSyncServiceProvider).signInWithGoogle();
      if (mounted) setState(() => _message = null);
    } catch (_) {
      if (mounted) {
        setState(() => _message = 'Belum bisa masuk. Coba lagi nanti.');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _signInWithEmail() async {
    final credentials =
        await showDialog<({String email, String password, bool createAccount})>(
          context: context,
          builder: (_) => const EmailSyncCredentialsDialog(),
        );
    if (!mounted || credentials == null) return;
    setState(() => _busy = true);
    try {
      final service = ref.read(firebaseSyncServiceProvider);
      if (credentials.createAccount) {
        await service.registerWithEmail(
          credentials.email,
          credentials.password,
        );
      } else {
        await service.signInWithEmail(
          credentials.email,
          credentials.password,
        );
      }
      if (mounted) setState(() => _message = null);
    } catch (_) {
      if (mounted) {
        setState(
          () => _message =
              'Belum bisa masuk. Periksa email dan kata sandi, lalu coba lagi.',
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _signOut() async {
    setState(() => _busy = true);
    try {
      await ref.read(firebaseSyncServiceProvider).signOut();
      if (mounted) setState(() => _message = null);
    } catch (_) {
      if (mounted) {
        setState(() => _message = 'Belum bisa keluar. Coba lagi nanti.');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }
}

class SadarSyncDataScopes extends StatelessWidget {
  const SadarSyncDataScopes({required this.ownerUid, super.key});

  final String ownerUid;

  @override
  Widget build(BuildContext context) => Column(
    children: [
      const SizedBox(height: 16),
      HabitSyncConsentControl(ownerUid: ownerUid),
      const Divider(color: BookpaperPalette.stroke),
      ReflectionSyncSettingsSection(ownerUid: ownerUid),
      const Divider(color: BookpaperPalette.stroke),
      FocusSessionSyncSettingsSection(ownerUid: ownerUid),
    ],
  );
}
