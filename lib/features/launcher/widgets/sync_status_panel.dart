import 'package:flutter/material.dart';

class SyncStatusPanel extends StatelessWidget {
  const SyncStatusPanel({
    super.key,
    required this.signedIn,
    required this.consented,
    this.onRevoke,
    this.onGrant,
    this.onSync,
    this.onSignIn,
    this.onEmailSignIn,
    this.onSignOut,
    this.syncing = false,
    this.syncMessage,
  });

  final bool signedIn;
  final bool consented;
  final VoidCallback? onRevoke;
  final VoidCallback? onGrant;
  final VoidCallback? onSync;
  final VoidCallback? onSignIn;
  final VoidCallback? onEmailSignIn;
  final VoidCallback? onSignOut;
  final bool syncing;
  final String? syncMessage;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Card(
      color: colors.surfaceContainerLow,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.cloud_off_rounded, color: colors.onSurfaceVariant),
                SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'Sinkronisasi tujuan',
                    style: TextStyle(fontWeight: FontWeight.w600),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              'Tujuan tetap tersimpan di perangkat ini. Sinkronisasi hanya berjalan setelah kamu mengaktifkannya.',
            ),
            const SizedBox(height: 8),
            Text(
              signedIn
                  ? consented
                        ? 'Akun terhubung dan sinkronisasi tujuan aktif.'
                        : 'Akun terhubung, tetapi belum ada persetujuan sinkronisasi.'
                  : 'Belum ada akun yang terhubung. Login tidak diperlukan untuk memakai aplikasi.',
              style: TextStyle(color: colors.onSurfaceVariant),
            ),
            const SizedBox(height: 8),
            Text(
              'Jika diaktifkan, yang disinkronkan hanya tujuan: judul, alasan, tanggal target, status pin, dan arsip. Tujuan lokal yang sudah ada juga akan masuk ke akun ini. Data lain tetap di perangkat.',
              style: TextStyle(fontSize: 13, color: colors.onSurfaceVariant),
            ),
            if (syncMessage != null) ...[
              const SizedBox(height: 8),
              Text(
                syncMessage!,
                style: TextStyle(fontSize: 13, color: colors.onSurface),
              ),
            ],
            if (!signedIn && onSignIn != null) ...[
              const SizedBox(height: 8),
              Align(
                alignment: Alignment.centerRight,
                child: OutlinedButton.icon(
                  onPressed: onSignIn,
                  icon: const Icon(Icons.account_circle_outlined),
                  label: const Text('Masuk dengan Google'),
                ),
              ),
            ],
            if (!signedIn && onEmailSignIn != null)
              Align(
                alignment: Alignment.centerRight,
                child: TextButton(
                  onPressed: onEmailSignIn,
                  child: const Text('Masuk atau daftar dengan email'),
                ),
              ),
            if (signedIn && !consented && onGrant != null) ...[
              const SizedBox(height: 8),
              Align(
                alignment: Alignment.centerRight,
                child: FilledButton(
                  onPressed: onGrant,
                  child: const Text('Aktifkan sinkronisasi tujuan'),
                ),
              ),
            ],
            if (signedIn && consented && onSync != null) ...[
              const SizedBox(height: 8),
              Align(
                alignment: Alignment.centerRight,
                child: FilledButton.icon(
                  onPressed: syncing ? null : onSync,
                  icon: syncing
                      ? const SizedBox.square(
                          dimension: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.sync_rounded),
                  label: Text(
                    syncing ? 'Menyinkronkan…' : 'Sinkronkan sekarang',
                  ),
                ),
              ),
            ],
            if (consented && onRevoke != null) ...[
              const SizedBox(height: 8),
              Align(
                alignment: Alignment.centerRight,
                child: TextButton(
                  onPressed: onRevoke,
                  child: const Text('Cabut persetujuan'),
                ),
              ),
            ],
            if (signedIn && onSignOut != null) ...[
              Align(
                alignment: Alignment.centerRight,
                child: TextButton(
                  onPressed: onSignOut,
                  child: const Text('Keluar dari akun'),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
