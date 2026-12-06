import 'dart:async';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../data/repositories/sync_outbox_repository.dart';
import '../../../domain/sync_scope_selection.dart';
import '../../../providers/intent_providers.dart';
import '../../../providers/providers.dart';
import '../../../services/activity_sync_coordinator.dart';
import '../../../services/firebase_sync_service.dart';
import '../../../services/habit_sync_coordinator.dart';
import '../../../services/task_sync_coordinator.dart';
import '../../../services/reflection_sync_coordinator.dart';
import '../../../services/focus_session_sync_coordinator.dart';
import '../../../services/daily_note_sync_coordinator.dart';

/// Runs consented sync on startup/resume and after a durable local outbox write.
class GoalSyncLifecycle extends ConsumerStatefulWidget {
  const GoalSyncLifecycle({super.key, required this.child});

  final Widget child;

  @override
  ConsumerState<GoalSyncLifecycle> createState() => _GoalSyncLifecycleState();
}

class _GoalSyncLifecycleState extends ConsumerState<GoalSyncLifecycle>
    with WidgetsBindingObserver {
  final _outbox = SyncOutboxRepository();
  StreamSubscription<void>? _storeChanges;
  Timer? _debounce;
  Timer? _retryTimer;
  DateTime? _retryAfter;
  Duration _retryDelay = const Duration(seconds: 30);
  bool _running = false;
  bool _forcePull = false;
  bool _retryForcePull = false;
  bool _isForeground = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _storeChanges = ref
        .read(focusStoreProvider)
        ?.watch()
        .listen((_) => _schedule(), onError: (_) => _schedule());
    ref.listenManual<AsyncValue<User?>>(authStateChangesProvider, (_, next) {
      if (next.hasValue) _schedule(forcePull: true);
    }, fireImmediately: true);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _isForeground = state == AppLifecycleState.resumed;
    if (_isForeground) _schedule(forcePull: true);
  }

  void _schedule({bool forcePull = false}) {
    _forcePull = _forcePull || forcePull;
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 650), _syncIfReady);
  }

  Future<void> _syncIfReady() async {
    if (!mounted || _running || !_isForeground) return;
    final forcePull = _forcePull;
    _forcePull = false;
    final service = ref.read(firebaseSyncServiceProvider);
    final user = service.currentUser;
    final store = ref.read(focusStoreProvider);
    if (user == null || user.isAnonymous || store == null || !store.isDurable) {
      return;
    }
    try {
      final goalConsented = await service.hasSyncConsent;
      final activityConsented = await service.hasActivitySyncConsent;
      final habitConsented = await service.hasHabitSyncConsent;
      final taskConsented = await service.hasTaskSyncConsent;
      final reflectionConsented = await service.hasReflectionSyncConsent;
      final focusSessionConsented = await service.hasFocusSessionSyncConsent;
      final dailyNoteConsented = await service.hasDailyNoteSyncConsent;
      Future<bool> hasPending(String type) async => (await _outbox.pendingFor(
        store,
        user.uid,
        limit: 1,
        entityType: type,
      )).isNotEmpty;
      final scopes = selectSyncScopes(
        forcePull: forcePull,
        goalConsented: goalConsented,
        activityConsented: activityConsented,
        habitConsented: habitConsented,
        taskConsented: taskConsented,
        reflectionConsented: reflectionConsented,
        focusSessionConsented: focusSessionConsented,
        dailyNoteConsented: dailyNoteConsented,
        goalPending: goalConsented && await hasPending('goal'),
        activityPending: activityConsented && await hasPending('activity'),
        habitPending:
            habitConsented &&
            (await hasPending('habit') || await hasPending('habitEntry')),
        taskPending: taskConsented && await hasPending('task'),
        reflectionPending:
            reflectionConsented && await hasPending('reflection'),
        focusSessionPending:
            focusSessionConsented && await hasPending('focusSession'),
        dailyNotePending:
            dailyNoteConsented && await hasPending('dailyNote'),
      );
      if (scopes.isEmpty) return;
      if (!forcePull &&
          _retryAfter != null &&
          DateTime.now().isBefore(_retryAfter!)) {
        return;
      }
      _running = true;
      Object? scopeFailure;
      if (scopes.contains(SyncConsentScope.goal)) {
        final coordinator = ref.read(goalSyncCoordinatorProvider);
        if (coordinator.isRunning) {
          _schedule(forcePull: forcePull);
        } else {
          try {
            await coordinator.syncNow();
            if (mounted) ref.invalidate(intentStateProvider);
          } catch (error) {
            scopeFailure ??= error;
          }
        }
      }
      if (scopes.contains(SyncConsentScope.activity)) {
        try {
          await ActivitySyncCoordinator(
            service: service,
            store: store,
            outbox: _outbox,
          ).syncNow();
        } catch (error) {
          scopeFailure ??= error;
        }
      }
      if (scopes.contains(SyncConsentScope.habit)) {
        try {
          await HabitSyncCoordinator(
            service: service,
            store: store,
            outbox: _outbox,
          ).syncNow();
        } catch (error) {
          scopeFailure ??= error;
        }
      }
      if (scopes.contains(SyncConsentScope.task)) {
        try {
          await TaskSyncCoordinator(service: service, store: store).syncNow();
        } catch (error) {
          scopeFailure ??= error;
        }
      }
      if (scopes.contains(SyncConsentScope.reflection)) {
        try {
          await ReflectionSyncCoordinator(
            service: service,
            store: store,
            outbox: _outbox,
          ).syncNow();
        } catch (error) {
          scopeFailure ??= error;
        }
      }
      if (scopes.contains(SyncConsentScope.focusSession)) {
        try {
          await FocusSessionSyncCoordinator(
            service: service,
            store: store,
            outbox: _outbox,
          ).syncNow();
        } catch (error) {
          scopeFailure ??= error;
        }
      }
      if (scopes.contains(SyncConsentScope.dailyNote)) {
        try {
          await DailyNoteSyncCoordinator(
            service: service,
            store: store,
            outbox: _outbox,
          ).syncNow();
        } catch (error) {
          scopeFailure ??= error;
        }
      }
      if (scopeFailure != null) throw scopeFailure;
      _retryTimer?.cancel();
      _retryAfter = null;
      _retryDelay = const Duration(seconds: 30);
      _retryForcePull = false;
    } catch (error) {
      final delay = _retryDelay;
      _retryAfter = DateTime.now().add(delay);
      _retryForcePull = _retryForcePull || forcePull;
      _retryTimer?.cancel();
      _retryTimer = Timer(delay, () {
        if (_isForeground) _schedule(forcePull: _retryForcePull);
      });
      _retryDelay = Duration(
        seconds: (_retryDelay.inSeconds * 2).clamp(30, 300).toInt(),
      );
      debugPrint('Automatic ecosystem sync deferred (${error.runtimeType}).');
    } finally {
      _running = false;
      if (_forcePull) _schedule(forcePull: true);
    }
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _retryTimer?.cancel();
    _storeChanges?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
