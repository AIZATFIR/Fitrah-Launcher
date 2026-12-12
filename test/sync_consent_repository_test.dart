import 'package:flutter_test/flutter_test.dart';
import 'package:fitrah_launcher/data/repositories/sync_consent_repository.dart';

void main() {
  test('consent defaults off and is isolated and revocable per UID', () async {
    final storage = _MemoryConsentStorage();
    final repository = SyncConsentRepository(storage);

    expect(await repository.hasConsent('uid-a'), isFalse);
    await repository.grant('uid-a', DateTime.utc(2026, 11, 25));
    expect(await repository.hasConsent('uid-a'), isTrue);
    expect(await repository.hasConsent('uid-b'), isFalse);
    await repository.revoke('uid-a');
    expect(await repository.hasConsent('uid-a'), isFalse);
  });

  test('malformed saved consent fails closed', () async {
    final storage = _MemoryConsentStorage()
      ..values['firebase_sync_consent_uid-a'] = '{';
    final repository = SyncConsentRepository(storage);

    expect(await repository.hasConsent('uid-a'), isFalse);
  });

  test(
    'activity consent is a separate scope and revokes independently',
    () async {
      final repository = SyncConsentRepository(_MemoryConsentStorage());
      expect(await repository.hasActivityConsent('uid-a'), isFalse);
      await repository.grant('uid-a', DateTime.utc(2026, 11, 25));
      await repository.grantActivity('uid-a', DateTime.utc(2026, 11, 26));
      expect(await repository.hasConsent('uid-a'), isTrue);
      expect(await repository.hasActivityConsent('uid-a'), isTrue);
      await repository.revokeActivity('uid-a');
      expect(await repository.hasConsent('uid-a'), isTrue);
      expect(await repository.hasActivityConsent('uid-a'), isFalse);
    },
  );

  test('task consent is UID-bound and independent from other scopes', () async {
    final repository = SyncConsentRepository(_MemoryConsentStorage());
    expect(await repository.hasTaskConsent('uid-a'), isFalse);
    await repository.grantTask('uid-a', DateTime.utc(2026, 11, 27));
    expect(await repository.hasTaskConsent('uid-a'), isTrue);
    expect(await repository.hasTaskConsent('uid-b'), isFalse);
    await repository.revokeTask('uid-a');
    expect(await repository.hasTaskConsent('uid-a'), isFalse);
  });

  test('focus-session consent is opt-in and revokes independently', () async {
    final repository = SyncConsentRepository(_MemoryConsentStorage());
    expect(await repository.hasFocusSessionConsent('uid-a'), isFalse);
    await repository.grant('uid-a', DateTime.utc(2026, 11, 25));
    await repository.grantFocusSession('uid-a', DateTime.utc(2026, 11, 28));
    expect(await repository.hasConsent('uid-a'), isTrue);
    expect(await repository.hasFocusSessionConsent('uid-a'), isTrue);
    expect(await repository.hasFocusSessionConsent('uid-b'), isFalse);
    await repository.revokeFocusSession('uid-a');
    expect(await repository.hasConsent('uid-a'), isTrue);
    expect(await repository.hasFocusSessionConsent('uid-a'), isFalse);
  });
}

class _MemoryConsentStorage implements SyncConsentStorage {
  final Map<String, String> values = {};
  @override
  Future<String?> read(String key) async => values[key];
  @override
  Future<void> write(String key, String value) async => values[key] = value;
  @override
  Future<void> delete(String key) async => values.remove(key);
}
