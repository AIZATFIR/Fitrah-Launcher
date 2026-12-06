import 'package:fitrah_launcher/domain/sync_operation.dart';
import 'package:fitrah_launcher/services/firebase_sync_service.dart';
import 'package:fitrah_launcher/features/launcher/widgets/sync_status_panel.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('unsupported remote schema becomes a safe compatibility failure', () {
    final operation = SyncOperation.create(
      operationId: 'op-1',
      sourceStoreId: 'device-1',
      entityType: 'goal',
      entityKey: 'goal-1',
      baseRevision: 0,
      payload: {
        'id': 'goal-1',
        'title': 'Study',
        'why': '',
        'targetDate': null,
        'pinned': false,
        'archived': false,
        'revision': 1,
      },
      updatedAtUtc: DateTime.utc(2026),
    );
    final unsupported = operation.encode()..['version'] = 999;

    expect(
      () => decodePulledSyncOperation(
        documentId: operation.operationId,
        data: unsupported,
      ),
      throwsA(isA<SyncCompatibilityException>()),
    );
    expect(
      const SyncCompatibilityException().message,
      contains('Data lokal tetap aman'),
    );
  });

  testWidgets('sync settings can display recoverable compatibility status', (
    tester,
  ) async {
    final message = const SyncCompatibilityException().message;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SyncStatusPanel(
            signedIn: true,
            consented: true,
            syncMessage: message,
          ),
        ),
      ),
    );

    expect(find.text(message), findsOneWidget);
  });
}
