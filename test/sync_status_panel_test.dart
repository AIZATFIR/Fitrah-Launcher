import 'package:fitrah_launcher/features/launcher/widgets/sync_status_panel.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('explains local-first sync scope with consent off', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(
          body: SyncStatusPanel(signedIn: false, consented: false),
        ),
      ),
    );

    expect(find.text('Sinkronisasi tujuan'), findsOneWidget);
    expect(
      find.textContaining('Tujuan tetap tersimpan di perangkat ini'),
      findsOneWidget,
    );
    expect(find.textContaining('Login tidak diperlukan'), findsOneWidget);
    expect(
      find.textContaining('yang disinkronkan hanya tujuan'),
      findsOneWidget,
    );
    expect(find.text('Aktifkan sinkronisasi tujuan'), findsNothing);
    expect(find.byType(Switch), findsNothing);
  });

  testWidgets('shows and can revoke old UID-bound consent without upload', (
    tester,
  ) async {
    var revoked = false;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SyncStatusPanel(
            signedIn: true,
            consented: true,
            onRevoke: () => revoked = true,
          ),
        ),
      ),
    );

    expect(
      find.textContaining('Akun terhubung dan sinkronisasi tujuan aktif'),
      findsOneWidget,
    );
    expect(
      find.textContaining('judul, alasan, tanggal target'),
      findsOneWidget,
    );
    await tester.tap(find.text('Cabut persetujuan'));
    expect(revoked, isTrue);
  });
}
