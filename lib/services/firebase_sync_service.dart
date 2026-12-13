import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:google_sign_in/google_sign_in.dart';

import '../data/repositories/sync_consent_repository.dart';
import '../data/repositories/sync_outbox_repository.dart';
import '../data/store/focus_store.dart';
import '../domain/sync_operation.dart';
import '../providers/providers.dart';

final firebaseAuthProvider = Provider<FirebaseAuth>(
  (ref) => FirebaseAuth.instance,
);
final firestoreProvider = Provider<FirebaseFirestore>(
  (ref) => FirebaseFirestore.instance,
);
final firebaseInitializationProvider = Provider<Future<void>>(
  (_) => Future<void>.value(),
);
final firebaseStartupStateProvider = Provider<FirebaseStartupState>(
  (_) => FirebaseStartupState(ready: Firebase.apps.isNotEmpty),
);

class FirebaseStartupState {
  FirebaseStartupState({required bool ready}) : _ready = ready;

  bool _ready;
  bool get isReady => _ready;
  void markReady() => _ready = true;
}

final syncConsentRepositoryProvider = Provider<SyncConsentRepository>(
  (ref) => SyncConsentRepository(
    SecureSyncConsentStorage(const FlutterSecureStorage()),
  ),
);

final authStateChangesProvider = StreamProvider<User?>((ref) {
  final initialization = ref.watch(firebaseInitializationProvider);
  final startupState = ref.watch(firebaseStartupStateProvider);
  return _authChangesAfterInitialization(initialization, startupState);
});

Stream<User?> _authChangesAfterInitialization(
  Future<void> initialization,
  FirebaseStartupState startupState,
) async* {
  await initialization;
  if (!startupState.isReady) {
    yield null;
    return;
  }
  yield* FirebaseAuth.instance.authStateChanges();
}

/// Safe, user-facing failure for a cloud operation this build cannot decode.
/// The offending payload is deliberately omitted from the exception so it
/// cannot leak through UI or logs.
class SyncCompatibilityException implements Exception {
  const SyncCompatibilityException();

  String get message =>
      'Data sinkron memakai format yang belum didukung atau tidak lengkap. '
      'Data lokal tetap aman dan belum ada data dari unduhan ini yang diterapkan. '
      'Perbarui aplikasi lalu coba lagi.';

  @override
  String toString() => message;
}

String syncFailureMessage(Object error, {required String fallback}) =>
    error is SyncCompatibilityException ? error.message : fallback;

SyncOperation decodePulledSyncOperation({
  required String documentId,
  required Map<String, dynamic> data,
}) {
  try {
    if (data['operationId'] != documentId) {
      throw const FormatException('Sync operation ID does not match path');
    }
    return SyncOperation.decode(data);
  } on FormatException {
    throw const SyncCompatibilityException();
  } on TypeError {
    throw const SyncCompatibilityException();
  } on JsonUnsupportedObjectError {
    throw const SyncCompatibilityException();
  }
}

class FirebaseSyncService {
  FirebaseSyncService({
    FirebaseAuth? auth,
    FirebaseFirestore? db,
    FirebaseStartupState? startupState,
    SyncConsentRepository? consent,
    FocusStore? store,
    SyncOutboxRepository? outbox,
    DateTime Function()? now,
  }) : _authOverride = auth,
       _dbOverride = db,
       _startupState = startupState ?? FirebaseStartupState(ready: true),
       _consent =
           consent ??
           SyncConsentRepository(
             SecureSyncConsentStorage(const FlutterSecureStorage()),
           ),
       _store = store,
       _outbox = outbox ?? SyncOutboxRepository(),
       _now = now ?? DateTime.now;

  final FirebaseAuth? _authOverride;
  final FirebaseFirestore? _dbOverride;
  final FirebaseStartupState _startupState;
  FirebaseAuth get _auth => _authOverride ?? FirebaseAuth.instance;
  FirebaseFirestore get _db => _dbOverride ?? FirebaseFirestore.instance;
  final SyncConsentRepository _consent;
  final FocusStore? _store;
  final SyncOutboxRepository _outbox;
  final DateTime Function() _now;

  User? get currentUser {
    if (!_startupState.isReady) return null;
    try {
      return _auth.currentUser;
    } on Object {
      return null;
    }
  }

  bool get isAuthenticated => currentUser?.isAnonymous == false;
  Future<bool> get hasSyncConsent async {
    final user = currentUser;
    return user != null &&
        !user.isAnonymous &&
        await _consent.hasConsent(user.uid);
  }

  Future<bool> get hasActivitySyncConsent async {
    final user = currentUser;
    return user != null &&
        !user.isAnonymous &&
        await _consent.hasActivityConsent(user.uid);
  }

  Future<bool> get hasHabitSyncConsent async {
    final user = currentUser;
    return user != null &&
        !user.isAnonymous &&
        await _consent.hasHabitConsent(user.uid);
  }

  Future<bool> get hasTaskSyncConsent async {
    final user = currentUser;
    return user != null &&
        !user.isAnonymous &&
        await _consent.hasTaskConsent(user.uid);
  }

  Future<bool> get hasReflectionSyncConsent async {
    final user = currentUser;
    return user != null &&
        !user.isAnonymous &&
        await _consent.hasReflectionConsent(user.uid);
  }

  Future<bool> get hasFocusSessionSyncConsent async {
    final user = currentUser;
    return user != null &&
        !user.isAnonymous &&
        await _consent.hasFocusSessionConsent(user.uid);
  }

  Future<bool> get hasDailyNoteSyncConsent async {
    final user = currentUser;
    return user != null &&
        !user.isAnonymous &&
        await _consent.hasDailyNoteConsent(user.uid);
  }

  Future<void> grantDailyNoteSyncConsent() async {
    final user = _requireRegisteredUser();
    await _consent.grantDailyNote(user.uid, _now().toUtc());
    final store = _store;
    if (store != null) {
      try {
        await _outbox.bindUnassigned(
          store,
          user.uid,
          entityTypes: {'dailyNote'},
        );
      } catch (_) {
        await _consent.revokeDailyNote(user.uid);
        rethrow;
      }
    }
  }

  Future<void> revokeDailyNoteSyncConsent() async {
    final user = currentUser;
    if (user == null || user.isAnonymous) return;
    final store = _store;
    if (store != null) {
      await _outbox.bindUnassigned(store, user.uid, entityTypes: {'dailyNote'});
    }
    await _consent.revokeDailyNote(user.uid);
  }

  Future<void> grantFocusSessionSyncConsent() async {
    final user = _requireRegisteredUser();
    await _consent.grantFocusSession(user.uid, _now().toUtc());
    final store = _store;
    if (store != null) {
      try {
        await _outbox.bindUnassigned(
          store,
          user.uid,
          entityTypes: {'focusSession'},
        );
      } catch (_) {
        await _consent.revokeFocusSession(user.uid);
        rethrow;
      }
    }
  }

  Future<void> revokeFocusSessionSyncConsent() async {
    final user = currentUser;
    if (user == null || user.isAnonymous) return;
    final store = _store;
    if (store != null) {
      await _outbox.bindUnassigned(
        store,
        user.uid,
        entityTypes: {'focusSession'},
      );
    }
    await _consent.revokeFocusSession(user.uid);
  }

  Future<void> grantReflectionSyncConsent() async {
    final user = _requireRegisteredUser();
    await _consent.grantReflection(user.uid, _now().toUtc());
    final store = _store;
    if (store != null) {
      try {
        await _outbox.bindUnassigned(
          store,
          user.uid,
          entityTypes: {'reflection'},
        );
      } catch (_) {
        await _consent.revokeReflection(user.uid);
        rethrow;
      }
    }
  }

  Future<void> revokeReflectionSyncConsent() async {
    final user = currentUser;
    if (user == null || user.isAnonymous) return;
    final store = _store;
    if (store != null) {
      await _outbox.bindUnassigned(
        store,
        user.uid,
        entityTypes: {'reflection'},
      );
    }
    await _consent.revokeReflection(user.uid);
  }

  Future<void> grantTaskSyncConsent() async {
    final user = _requireRegisteredUser();
    await _consent.grantTask(user.uid, _now().toUtc());
    final store = _store;
    if (store != null) {
      try {
        await _outbox.bindUnassigned(store, user.uid, entityTypes: {'task'});
      } catch (_) {
        await _consent.revokeTask(user.uid);
        rethrow;
      }
    }
  }

  Future<void> revokeTaskSyncConsent() async {
    final user = currentUser;
    if (user == null || user.isAnonymous) return;
    final store = _store;
    if (store != null) {
      await _outbox.bindUnassigned(store, user.uid, entityTypes: {'task'});
    }
    await _consent.revokeTask(user.uid);
  }

  Future<void> grantActivitySyncConsent() async {
    final user = _requireRegisteredUser();
    await _consent.grantActivity(user.uid, _now().toUtc());
    final store = _store;
    if (store != null) {
      try {
        await _outbox.bindUnassigned(
          store,
          user.uid,
          entityTypes: {'activity'},
        );
      } catch (_) {
        await _consent.revokeActivity(user.uid);
        rethrow;
      }
    }
  }

  Future<void> revokeActivitySyncConsent() async {
    final user = currentUser;
    if (user == null || user.isAnonymous) return;
    final store = _store;
    if (store != null) {
      await _outbox.bindUnassigned(store, user.uid, entityTypes: {'activity'});
    }
    await _consent.revokeActivity(user.uid);
  }

  Future<void> grantHabitSyncConsent() async {
    final user = _requireRegisteredUser();
    await _consent.grantHabit(user.uid, _now().toUtc());
    final store = _store;
    if (store != null) {
      try {
        await _outbox.bindUnassigned(
          store,
          user.uid,
          entityTypes: {'habit', 'habitEntry'},
        );
      } catch (_) {
        await _consent.revokeHabit(user.uid);
        rethrow;
      }
    }
  }

  Future<void> revokeHabitSyncConsent() async {
    final user = currentUser;
    if (user == null || user.isAnonymous) return;
    final store = _store;
    if (store != null) {
      await _outbox.bindUnassigned(
        store,
        user.uid,
        entityTypes: {'habit', 'habitEntry'},
      );
    }
    await _consent.revokeHabit(user.uid);
  }

  Future<void> grantSyncConsent() async {
    final user = _requireRegisteredUser();
    await _consent.grant(user.uid, _now().toUtc());
    final store = _store;
    if (store != null) {
      try {
        await _outbox.bindUnassigned(store, user.uid, entityTypes: {'goal'});
      } catch (_) {
        await _consent.revokeGoal(user.uid);
        rethrow;
      }
    }
  }

  Future<void> revokeSyncConsent() async {
    final user = currentUser;
    if (user == null || user.isAnonymous) return;
    final store = _store;
    if (store != null) {
      await _outbox.bindUnassigned(store, user.uid, entityTypes: {'goal'});
    }
    await _consent.revokeGoal(user.uid);
  }

  User _requireRegisteredUser() {
    final user = currentUser;
    if (user == null || user.isAnonymous) {
      throw StateError('Masuk ke akun terdaftar untuk sinkronisasi.');
    }
    return user;
  }

  Future<User> _requireConsentedUser({
    String? expectedUid,
    String entityType = 'goal',
  }) async {
    final user = _requireRegisteredUser();
    if (expectedUid != null && user.uid != expectedUid) {
      throw StateError('Akun berubah. Sinkronisasi dihentikan.');
    }
    if (!await _hasConsentFor(user.uid, entityType)) {
      throw StateError('Sinkronisasi belum diaktifkan untuk akun ini.');
    }
    if (_auth.currentUser?.uid != user.uid ||
        (expectedUid != null && user.uid != expectedUid)) {
      throw StateError('Akun berubah. Sinkronisasi dihentikan.');
    }
    return user;
  }

  Future<bool> _hasConsentFor(String uid, String entityType) =>
      switch (entityType) {
        'activity' => _consent.hasActivityConsent(uid),
        'habit' || 'habitEntry' => _consent.hasHabitConsent(uid),
        'task' || 'plannedTask' => _consent.hasTaskConsent(uid),
        'reflection' => _consent.hasReflectionConsent(uid),
        'focusSession' => _consent.hasFocusSessionConsent(uid),
        'dailyNote' => _consent.hasDailyNoteConsent(uid),
        _ => _consent.hasConsent(uid),
      };

  /// Writes one immutable, versioned operation receipt after explicit consent.
  /// Replaying the same operation ID and payload is harmless; reusing its ID
  /// for different content is rejected.
  Future<void> pushOperation(
    SyncOperation operation, {
    required String expectedUid,
  }) async {
    final user = await _requireConsentedUser(
      expectedUid: expectedUid,
      entityType: operation.entityType,
    );
    final ref = _db
        .collection('users')
        .doc(user.uid)
        .collection('sync_v1')
        .doc(operation.operationId);
    await _db.runTransaction((transaction) async {
      if (_auth.currentUser?.uid != user.uid ||
          !await _hasConsentFor(user.uid, operation.entityType)) {
        throw StateError('Persetujuan atau akun berubah; unggahan dihentikan.');
      }
      final existing = await transaction.get(ref);
      if (existing.exists) {
        if (existing.data()?['payloadHash'] != operation.payloadHash) {
          throw StateError('ID operasi sudah dipakai untuk isi yang berbeda.');
        }
        return;
      }
      transaction.set(ref, {
        ...operation.encode(),
        'updatedAtUtc': Timestamp.fromDate(operation.updatedAtUtc),
      });
    });
  }

  /// Reads only versioned operation documents for the current consented UID.
  /// Reads all immutable receipts in bounded pages so later records are not
  /// hidden behind an initial page limit.
  Future<List<SyncOperation>> pullOperations({int limit = 200}) async {
    if (limit < 1 || limit > 500) throw ArgumentError.value(limit, 'limit');
    final user = _requireRegisteredUser();
    final allowedTypes = <String>[];
    if (await _consent.hasConsent(user.uid)) allowedTypes.add('goal');
    if (await _consent.hasActivityConsent(user.uid)) {
      allowedTypes.add('activity');
    }
    if (await _consent.hasHabitConsent(user.uid)) {
      allowedTypes.addAll(['habit', 'habitEntry']);
    }
    if (await _consent.hasTaskConsent(user.uid)) {
      allowedTypes.addAll(['task', 'plannedTask']);
    }
    if (await _consent.hasReflectionConsent(user.uid)) {
      allowedTypes.add('reflection');
    }
    if (await _consent.hasFocusSessionConsent(user.uid)) {
      allowedTypes.add('focusSession');
    }
    if (await _consent.hasDailyNoteConsent(user.uid)) {
      allowedTypes.add('dailyNote');
    }
    if (allowedTypes.isEmpty) {
      throw StateError('Sinkronisasi belum diaktifkan untuk akun ini.');
    }
    var query = _db
        .collection('users')
        .doc(user.uid)
        .collection('sync_v1')
        .where('entityType', whereIn: allowedTypes)
        .orderBy('updatedAtUtc')
        .orderBy(FieldPath.documentId)
        .limit(limit);
    final operations = <SyncOperation>[];
    while (true) {
      final snapshot = await query.get();
      if (_auth.currentUser?.uid != user.uid ||
          !await _hasAnySyncConsent(user.uid, allowedTypes)) {
        throw StateError('Persetujuan atau akun berubah; unduhan dihentikan.');
      }
      for (final doc in snapshot.docs) {
        final data = Map<String, dynamic>.from(doc.data());
        if (!allowedTypes.contains(data['entityType']) ||
            !await _hasConsentFor(
              user.uid,
              data['entityType'] as String? ?? '',
            )) {
          throw StateError(
            'Persetujuan atau akun berubah; unduhan dihentikan.',
          );
        }
        final updatedAt = data['updatedAtUtc'];
        if (updatedAt is Timestamp) {
          data['updatedAtUtc'] = updatedAt.toDate().toUtc().toIso8601String();
        }
        // Pull completes before any coordinator applies records, so failing
        // closed here leaves the whole local dataset untouched.
        operations.add(
          decodePulledSyncOperation(documentId: doc.id, data: data),
        );
      }
      if (snapshot.docs.length < limit) break;
      query = query.startAfterDocument(snapshot.docs.last);
    }
    if (_auth.currentUser?.uid != user.uid ||
        !await _hasAnySyncConsent(user.uid, allowedTypes)) {
      throw StateError('Persetujuan atau akun berubah; unduhan dihentikan.');
    }
    return operations;
  }

  Future<bool> _hasAnySyncConsent(String uid, List<String> entityTypes) async {
    if (entityTypes.contains('goal') && await _consent.hasConsent(uid)) {
      return true;
    }
    if (entityTypes.contains('activity') &&
        await _consent.hasActivityConsent(uid)) {
      return true;
    }
    if ((entityTypes.contains('habit') || entityTypes.contains('habitEntry')) &&
        await _consent.hasHabitConsent(uid)) {
      return true;
    }
    if ((entityTypes.contains('task') || entityTypes.contains('plannedTask')) &&
        await _consent.hasTaskConsent(uid)) {
      return true;
    }
    if (entityTypes.contains('reflection') &&
        await _consent.hasReflectionConsent(uid)) {
      return true;
    }
    if (entityTypes.contains('focusSession') &&
        await _consent.hasFocusSessionConsent(uid)) {
      return true;
    }
    if (entityTypes.contains('dailyNote') &&
        await _consent.hasDailyNoteConsent(uid)) {
      return true;
    }
    return false;
  }

  /// Sign-in is optional and never starts data transport.
  Future<UserCredential?> signInWithGoogle() async {
    try {
      if (kIsWeb) {
        final googleProvider = GoogleAuthProvider()
          ..addScope('email')
          ..addScope('profile');
        return await _auth.signInWithPopup(googleProvider);
      }
      final googleSignIn = GoogleSignIn(scopes: ['email', 'profile']);
      final googleUser = await googleSignIn.signIn();
      if (googleUser == null) return null;
      final googleAuth = await googleUser.authentication;
      final credential = GoogleAuthProvider.credential(
        accessToken: googleAuth.accessToken,
        idToken: googleAuth.idToken,
      );
      return _auth.signInWithCredential(credential);
    } catch (error) {
      debugPrint('Firebase sign-in failed (${error.runtimeType}).');
      rethrow;
    }
  }

  Future<UserCredential> signInWithEmail(String email, String password) =>
      _auth.signInWithEmailAndPassword(email: email, password: password);

  Future<UserCredential> registerWithEmail(String email, String password) =>
      _auth.createUserWithEmailAndPassword(email: email, password: password);

  /// Signing out halts transport; local consent and local data are retained.
  Future<void> signOut() => _auth.signOut();
}

final firebaseSyncServiceProvider = Provider<FirebaseSyncService>((ref) {
  return FirebaseSyncService(
    startupState: ref.watch(firebaseStartupStateProvider),
    consent: ref.watch(syncConsentRepositoryProvider),
    store: ref.watch(focusStoreProvider),
  );
});
