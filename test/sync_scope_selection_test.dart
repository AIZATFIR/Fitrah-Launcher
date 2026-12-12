import 'package:flutter_test/flutter_test.dart';
import 'package:fitrah_launcher/domain/sync_scope_selection.dart';

void main() {
  test('local outbox changes sync only opted-in scopes with pending data', () {
    expect(
      selectSyncScopes(
        forcePull: false,
        goalConsented: true,
        activityConsented: true,
        habitConsented: true,
        taskConsented: true,
        reflectionConsented: false,
        goalPending: false,
        activityPending: true,
        habitPending: false,
        taskPending: true,
        reflectionPending: false,
      ),
      {SyncConsentScope.activity, SyncConsentScope.task},
    );
  });

  test('startup and resume pull every opted-in scope', () {
    expect(
      selectSyncScopes(
        forcePull: true,
        goalConsented: true,
        activityConsented: false,
        habitConsented: true,
        taskConsented: true,
        reflectionConsented: true,
        goalPending: false,
        activityPending: true,
        habitPending: false,
        taskPending: false,
        reflectionPending: false,
      ),
      {
        SyncConsentScope.goal,
        SyncConsentScope.habit,
        SyncConsentScope.task,
        SyncConsentScope.reflection,
      },
    );
  });

  test('habit-entry operations share the separate habit consent scope', () {
    expect(
      selectSyncScopes(
        forcePull: false,
        goalConsented: false,
        activityConsented: false,
        habitConsented: true,
        taskConsented: false,
        reflectionConsented: false,
        goalPending: false,
        activityPending: false,
        habitPending: true,
        taskPending: true,
        reflectionPending: true,
      ),
      {SyncConsentScope.habit},
    );
  });

  test('no remote work starts without an explicit consent', () {
    expect(
      selectSyncScopes(
        forcePull: true,
        goalConsented: false,
        activityConsented: false,
        habitConsented: false,
        taskConsented: false,
        reflectionConsented: false,
        goalPending: true,
        activityPending: true,
        habitPending: true,
        taskPending: true,
        reflectionPending: true,
      ),
      isEmpty,
    );
  });
}
