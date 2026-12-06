import 'dart:convert';
import 'dart:js_interop';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/widgets.dart';
import 'package:fitrah_launcher/core/time_math.dart';
import 'package:fitrah_launcher/data/repositories/activity_repository.dart';
import 'package:fitrah_launcher/data/repositories/intent_repository.dart';
import 'package:fitrah_launcher/data/repositories/daily_note_sync_repository.dart';
import 'package:fitrah_launcher/data/repositories/sadar_repository.dart';
import 'package:fitrah_launcher/data/repositories/task_repository.dart';
import 'package:fitrah_launcher/data/repositories/sync_consent_repository.dart';
import 'package:fitrah_launcher/data/repositories/sync_outbox_repository.dart';
import 'package:fitrah_launcher/data/store/browser_focus_store.dart';
import 'package:fitrah_launcher/firebase_options.dart';
import 'package:fitrah_launcher/models/terminal_focus_session.dart';
import 'package:fitrah_launcher/models/task.dart';
import 'package:fitrah_launcher/models/activity.dart';
import 'package:fitrah_launcher/models/habit.dart';
import 'package:fitrah_launcher/models/habit_entry.dart';
import 'package:fitrah_launcher/models/daily_reflection.dart';
import 'package:fitrah_launcher/services/activity_sync_coordinator.dart';
import 'package:fitrah_launcher/services/firebase_sync_service.dart';
import 'package:fitrah_launcher/services/focus_session_sync_coordinator.dart';
import 'package:fitrah_launcher/services/goal_sync_coordinator.dart';
import 'package:fitrah_launcher/services/notification_service.dart';
import 'package:fitrah_launcher/services/task_sync_coordinator.dart';
import 'package:fitrah_launcher/services/habit_sync_coordinator.dart';
import 'package:fitrah_launcher/services/daily_note_sync_coordinator.dart';
import 'package:fitrah_launcher/services/reflection_sync_coordinator.dart';

@JS('syncCommand')
external set syncCommand(JSFunction callback);

class MemoryConsent implements SyncConsentStorage {
  final values = <String, String>{};
  @override
  Future<String?> read(String key) async => values[key];
  @override
  Future<void> write(String key, String value) async => values[key] = value;
  @override
  Future<void> delete(String key) async => values.remove(key);
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final dbName = Uri.base.queryParameters['db'];
  if (dbName == null || !dbName.startsWith('sync_emulator_')) {
    throw StateError('An isolated sync_emulator_ database name is required');
  }
  await Firebase.initializeApp(options: DefaultFirebaseOptions.web);
  final auth = FirebaseAuth.instance;
  final db = FirebaseFirestore.instance;
  auth.useAuthEmulator('127.0.0.1', 9099);
  db.useFirestoreEmulator('127.0.0.1', 8080);
  final store = await BrowserFocusStore.open(name: dbName);
  final outbox = SyncOutboxRepository();
  final consent = SyncConsentRepository(MemoryConsent());
  final service = FirebaseSyncService(
    auth: auth,
    db: db,
    startupState: FirebaseStartupState(ready: true),
    consent: consent,
    store: store,
    outbox: outbox,
  );
  final intents = IntentRepository(
    store,
    currentOwnerUid: () => service.currentUser?.uid,
  );
  final tasks = TaskRepository.store(store);
  final activities = ActivityRepository.store(store, NotificationService());
  final sadar = SadarRepository.store(store);
  final dailyNotes = DailyNoteSyncRepository(store, outbox);
  final coordinator = GoalSyncCoordinator(
    service: service,
    store: store,
    intents: intents,
    outbox: outbox,
  );
  final focusSessionCoordinator = FocusSessionSyncCoordinator(
    service: service,
    store: store,
    outbox: outbox,
  );
  final taskCoordinator = TaskSyncCoordinator(
    service: service,
    store: store,
    outbox: outbox,
  );
  final activityCoordinator = ActivitySyncCoordinator(
    service: service,
    store: store,
    outbox: outbox,
  );
  final habitCoordinator = HabitSyncCoordinator(
    service: service,
    store: store,
    outbox: outbox,
  );
  final dailyNoteCoordinator = DailyNoteSyncCoordinator(
    service: service,
    store: store,
    notes: dailyNotes,
    outbox: outbox,
  );
  final reflectionCoordinator = ReflectionSyncCoordinator(
    service: service,
    store: store,
    outbox: outbox,
  );

  Future<Map<String, dynamic>> command(String raw) async {
    try {
      final args = jsonDecode(raw) as Map<String, dynamic>;
      final action = args['action'] as String;
      switch (action) {
        case 'register':
          await service.registerWithEmail(
            args['email'] as String,
            args['password'] as String,
          );
          break;
        case 'signIn':
          await service.signInWithEmail(
            args['email'] as String,
            args['password'] as String,
          );
          break;
        case 'signOut':
          await service.signOut();
          break;
        case 'grant':
          await service.grantSyncConsent();
          break;
        case 'revoke':
          await service.revokeSyncConsent();
          break;
        case 'grantFocusSession':
          await service.grantFocusSessionSyncConsent();
          break;
        case 'grantTask':
          await service.grantTaskSyncConsent();
          break;
        case 'grantActivity':
          await service.grantActivitySyncConsent();
          break;
        case 'grantHabit':
          await service.grantHabitSyncConsent();
          break;
        case 'grantDailyNote':
          await service.grantDailyNoteSyncConsent();
          break;
        case 'grantReflection':
          await service.grantReflectionSyncConsent();
          break;
        case 'goal':
          await intents.saveGoal(
            id: args['id'] as String,
            title: args['title'] as String,
            expectedRevision: args['revision'] as int?,
          );
          break;
        case 'sync':
          final result = await coordinator.syncNow();
          return {
            'downloaded': result.downloaded,
            'uploaded': result.uploaded,
            'conflicts': result.conflicts,
            'uid': service.currentUser?.uid,
          };
        case 'createFocusSession':
          final startedAt = DateTime.parse(
            args['startedAtUtc'] as String,
          ).toLocal();
          final session = TerminalFocusSession()
            ..sessionId = args['sessionId'] as String
            ..sourceKind = args['sourceKind'] as String
            ..titleSnapshot = args['titleSnapshot'] as String
            ..goalId = args['goalId'] as String?
            ..goalTitleSnapshot = args['goalTitleSnapshot'] as String?
            ..startedAt = startedAt
            ..completedAt = startedAt.add(
              Duration(seconds: args['actualDurationSeconds'] as int),
            )
            ..actualDurationSeconds = args['actualDurationSeconds'] as int
            ..status = TerminalSessionStatus.completed;
          session.validate();
          await store.writeTxn(() => store.terminalFocusSessions.put(session));
          break;
        case 'syncFocusSession':
          final result = await focusSessionCoordinator.syncNow();
          return {
            'downloaded': result.downloaded,
            'uploaded': result.uploaded,
            'conflicts': result.conflicts,
            'uid': service.currentUser?.uid,
          };
        case 'createTask':
          final task = Task()
            ..syncId = args['syncId'] as String
            ..title = args['title'] as String
            ..description = args['description'] as String
            ..importance = args['importance'] as int
            ..deadline = DateTime.parse(args['deadline'] as String)
            ..isCompleted = args['isCompleted'] as bool
            ..subtasks = (args['subtasks'] as List)
                .map((item) => jsonEncode(item))
                .toList();
          await tasks.add(task);
          return {'syncId': task.syncId};
        case 'syncTask':
          final result = await taskCoordinator.syncNow();
          return {
            'downloaded': result.downloaded,
            'uploaded': result.uploaded,
            'conflicts': result.conflicts,
            'uid': service.currentUser?.uid,
          };
        case 'createActivity':
          final activity = Activity()
            ..syncId = args['syncId'] as String
            ..title = args['title'] as String
            ..date = DateTime.parse(args['date'] as String)
            ..startMinute = args['startMinute'] as int
            ..endMinute = args['endMinute'] as int
            ..ampmHalf = AmPmHalf.values.byName(args['ampmHalf'] as String)
            ..description = args['description'] as String
            ..colorValue = args['colorValue'] as int
            ..recurrence = 'none';
          final localId = await activities.upsert(activity);
          return {'id': localId, 'syncId': activity.syncId};
        case 'syncActivity':
          final result = await activityCoordinator.syncNow();
          return {
            'downloaded': result.downloaded,
            'uploaded': result.uploaded,
            'conflicts': result.conflicts,
            'uid': service.currentUser?.uid,
          };
        case 'createHabit':
          final habit = Habit()
            ..syncId = args['syncId'] as String
            ..name = args['name'] as String
            ..target = args['target'] as int
            ..unit = HabitUnit.count
            ..habitType = 'count'
            ..timerEnabled = false
            ..colorValue = 4283215696
            ..createdAt = DateTime.parse(args['createdAt'] as String);
          final localId = await sadar.upsertHabit(habit);
          final entry = await sadar.recordEntryStatus(
            habitId: localId,
            dateString: args['dateString'] as String,
            status: HabitStatus.yes,
            valueCompleted: args['valueCompleted'] as int,
            targetSnapshot: args['target'] as int,
            source: 'manual',
            completedAt: DateTime.parse(args['completedAt'] as String),
          );
          return {
            'id': localId,
            'syncId': habit.syncId,
            'entrySyncId': entry.syncId,
          };
        case 'syncHabit':
          final result = await habitCoordinator.syncNow();
          return {
            'downloaded': result.downloaded,
            'uploaded': result.uploaded,
            'conflicts': result.conflicts,
            'uid': service.currentUser?.uid,
          };
        case 'readHabit':
          final habit = (await store.habits.all())
              .where((row) => row.syncId == args['syncId'])
              .firstOrNull;
          final entry = habit == null
              ? null
              : (await store.habitEntrys.all())
                    .where(
                      (row) =>
                          row.habitId == habit.id &&
                          row.dateString == args['dateString'],
                    )
                    .firstOrNull;
          return {
            'habit': habit == null
                ? null
                : {
                    'syncId': habit.syncId,
                    'name': habit.name,
                    'target': habit.target,
                    'unit': habit.unit.name,
                    'habitType': habit.habitType,
                  },
            'entry': entry == null
                ? null
                : {
                    'syncId': entry.syncId,
                    'dateString': entry.dateString,
                    'status': entry.status.name,
                    'valueCompleted': entry.valueCompleted,
                    'targetSnapshot': entry.targetSnapshot,
                    'source': entry.source,
                    'completedAt': entry.completedAt?.toUtc().toIso8601String(),
                  },
          };
        case 'createDailyNote':
          await dailyNotes.save(
            args['dateKey'] as String,
            args['text'] as String,
          );
          final note = await dailyNotes.get(args['dateKey'] as String);
          return {
            'dateKey': note?.dateKey,
            'syncRevision': note?.syncRevision,
            'text': note?.text,
          };
        case 'syncDailyNote':
          final result = await dailyNoteCoordinator.syncNow();
          return {
            'downloaded': result.downloaded,
            'uploaded': result.uploaded,
            'conflicts': result.conflicts,
            'uid': service.currentUser?.uid,
          };
        case 'readDailyNote':
          final note = await dailyNotes.get(args['dateKey'] as String);
          return {
            'note': note == null
                ? null
                : {
                    'dateKey': note.dateKey,
                    'syncRevision': note.syncRevision,
                    'baseRevision': note.baseRevision,
                    'text': note.text,
                    'isDeleted': note.isDeleted,
                  },
          };
        case 'createReflection':
          final reflection = DailyReflection()
            ..dateString = args['dateString'] as String
            ..feeling = ReflectionFeeling.values.byName(
              args['feeling'] as String,
            )
            ..proudOfToday = args['proudOfToday'] as String
            ..note = args['note'] as String
            ..completedCount = args['completedCount'] as int
            ..totalCount = args['totalCount'] as int;
          await sadar.saveDailyReflection(reflection);
          final saved = await sadar.getDailyReflection(reflection.dateString);
          return saved == null
              ? {'reflection': null}
              : {
                  'reflection': {
                    'dateString': saved.dateString,
                    'feeling': saved.feeling.name,
                    'proudOfToday': saved.proudOfToday,
                    'note': saved.note,
                    'completedCount': saved.completedCount,
                    'totalCount': saved.totalCount,
                    'updatedAtUtc': saved.updatedAt.toUtc().toIso8601String(),
                  },
                };
        case 'syncReflection':
          final result = await reflectionCoordinator.syncNow();
          return {
            'downloaded': result.downloaded,
            'uploaded': result.uploaded,
            'conflicts': result.conflicts,
            'uid': service.currentUser?.uid,
          };
        case 'readReflection':
          final reflection = await sadar.getDailyReflection(
            args['dateString'] as String,
          );
          return {
            'reflection': reflection == null
                ? null
                : {
                    'dateString': reflection.dateString,
                    'feeling': reflection.feeling.name,
                    'proudOfToday': reflection.proudOfToday,
                    'note': reflection.note,
                    'completedCount': reflection.completedCount,
                    'totalCount': reflection.totalCount,
                    'updatedAtUtc': reflection.updatedAt
                        .toUtc()
                        .toIso8601String(),
                  },
          };
        case 'readActivity':
          final activity = (await store.activitys.all())
              .where((row) => row.syncId == args['syncId'])
              .firstOrNull;
          return {
            'activity': activity == null
                ? null
                : {
                    'syncId': activity.syncId,
                    'syncRevision': activity.syncRevision,
                    'title': activity.title,
                    'date': activity.date.toIso8601String().split('T').first,
                    'startMinute': activity.startMinute,
                    'endMinute': activity.endMinute,
                    'ampmHalf': activity.ampmHalf.name,
                    'description': activity.description,
                    'recurrence': activity.recurrence,
                  },
          };
        case 'readTask':
          final task = (await tasks.getAll())
              .where((row) => row.syncId == args['syncId'])
              .firstOrNull;
          return {
            'task': task == null
                ? null
                : {
                    'syncId': task.syncId,
                    'syncRevision': task.syncRevision,
                    'title': task.title,
                    'description': task.description,
                    'importance': task.importance,
                    'deadline': task.deadline
                        ?.toIso8601String()
                        .split('T')
                        .first,
                    'isCompleted': task.isCompleted,
                    'subtasks': task.subtasks.map(jsonDecode).toList(),
                  },
          };
        case 'readFocusSession':
          final sessions = await store.terminalFocusSessions.all();
          final session = sessions
              .where((row) => row.sessionId == args['sessionId'])
              .firstOrNull;
          return {
            'session': session == null
                ? null
                : {
                    'sessionId': session.sessionId,
                    'sourceKind': session.sourceKind,
                    'titleSnapshot': session.titleSnapshot,
                    'goalId': session.goalId,
                    'goalTitleSnapshot': session.goalTitleSnapshot,
                    'actualDurationSeconds': session.actualDurationSeconds,
                    'status': session.status.name,
                  },
          };
        case 'pending':
          return {
            'pending': (await outbox.pending(
              store,
            )).map((x) => x.encode()).toList(),
          };
        case 'pendingFor':
          final uid = args['uid'] as String;
          return {
            'pending': (await outbox.pendingFor(
              store,
              uid,
            )).map((x) => x.encode()).toList(),
          };
        case 'conflicts':
          final uid = args['uid'] as String;
          return {
            'conflicts': (await outbox.conflictsFor(
              store,
              uid,
            )).map((x) => x.encode()).toList(),
          };
        case 'readGoal':
          final goal = (await intents.read()).goals
              .where((g) => g.id == args['id'])
              .firstOrNull;
          return {
            'goal': goal == null
                ? null
                : {
                    'id': goal.id,
                    'title': goal.title,
                    'revision': goal.revision,
                  },
          };
        case 'network':
          if (args['enabled'] == true) {
            await db.enableNetwork();
          } else {
            await db.disableNetwork();
          }
          break;
        case 'cloudCount':
          final uid = args['uid'] as String;
          final snap = await db
              .collection('users')
              .doc(uid)
              .collection('sync_v1')
              .get();
          return {
            'count': snap.size,
            'operationIds': snap.docs.map((doc) => doc.id).toList(),
          };
        default:
          throw ArgumentError('Unknown action: $action');
      }
      return {'ok': true, 'uid': service.currentUser?.uid};
    } catch (error) {
      return {'error': error.toString(), 'type': error.runtimeType.toString()};
    }
  }

  syncCommand = ((JSString raw) => command(
    raw.toDart,
  ).then((value) => jsonEncode(value).toJS).toJS).toJS;
}
