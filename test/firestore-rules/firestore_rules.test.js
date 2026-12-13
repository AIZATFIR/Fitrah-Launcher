import assert from 'node:assert/strict';
import { readFile } from 'node:fs/promises';
import { after, before, test } from 'node:test';
import {
  assertFails,
  assertSucceeds,
  initializeTestEnvironment,
} from '@firebase/rules-unit-testing';

let environment;

before(async () => {
  environment = await initializeTestEnvironment({
    projectId: 'demo-focus-clock',
    firestore: {
      host: '127.0.0.1',
      port: 8080,
      rules: await readFile(new URL('../../firestore.rules', import.meta.url), 'utf8'),
    },
  });
});

after(async () => environment?.cleanup());

const validOperation = (operationId = 'operation-1') => ({
  version: 1,
  operationId,
  sourceStoreId: 'store-source-uuid',
  entityType: 'goal',
  entityKey: 'entity-uuid',
  baseRevision: 0,
  payload: {
    id: 'entity-uuid',
    title: 'Read',
    why: null,
    targetDate: null,
    pinned: false,
    archived: false,
    revision: 1,
  },
  payloadHash: 'a'.repeat(64),
  updatedAtUtc: new Date('2026-11-25T00:00:00Z'),
  tombstone: false,
  acknowledgedAtUtc: null,
});

const validActivityOperation = (operationId = 'activity-1') => ({
  ...validOperation(operationId),
  entityType: 'activity',
  entityKey: '123e4567-e89b-12d3-a456-426614174000',
  payload: {
    id: '123e4567-e89b-12d3-a456-426614174000', title: 'Reading', date: '2026-11-25',
    startMinute: 30, endMinute: 60, ampmHalf: 'am', description: '',
    iconKey: 'book', colorValue: 4280391411, recurrence: 'none', groupId: null,
    importance: 0, deadline: null, isCompleted: false,
    actualDurationSeconds: 0, isLocked: false, excludedDates: [],
    createdAtUtc: '2026-11-25T00:00:00.000Z',
    updatedAtUtc: '2026-11-25T00:00:00.000Z', revision: 1,
  },
});

const validHabitOperation = (operationId = 'habit-1') => ({
  ...validOperation(operationId),
  entityType: 'habit',
  entityKey: '123e4567-e89b-12d3-a456-426614174001',
  payload: {
    id: '123e4567-e89b-12d3-a456-426614174001',
    name: 'Morning walk',
    iconKey: 'walk',
    target: 1,
    unit: 'count',
    thingType: 'habit',
    habitType: 'binary',
    progressionPlanJson: null,
    currentProgressionIndex: 0,
    hybridSets: 0,
    hybridDurationSeconds: 0,
    hybridRestSeconds: 0,
    category: 'health',
    preferredTime: null,
    timerEnabled: false,
    colorValue: 4280391411,
    recurrence: 'daily',
    orderIndex: 0,
    isArchived: false,
    createdAtUtc: '2026-11-25T00:00:00.000Z',
    updatedAtUtc: '2026-11-25T00:00:00.000Z',
    revision: 1,
  },
});

const validHabitEntryOperation = (operationId = 'habit-entry-1') => ({
  ...validOperation(operationId),
  entityType: 'habitEntry',
  entityKey: '223e4567-e89b-12d3-a456-426614174000',
  payload: {
    id: '223e4567-e89b-12d3-a456-426614174000',
    habitId: '123e4567-e89b-12d3-a456-426614174001',
    dateString: '2026-11-25',
    status: 'yes',
    valueCompleted: 1,
    targetSnapshot: 1,
    actualDurationMinutes: 5,
    actualDurationSeconds: 300,
    completedAtUtc: '2026-11-25T00:00:00.000Z',
    source: 'manual',
    note: null,
    progressionCompletionSnapshotJson: null,
    createdAtUtc: '2026-11-25T00:00:00.000Z',
    updatedAtUtc: '2026-11-25T00:00:00.000Z',
    revision: 1,
  },
});

const validTaskOperation = (operationId = 'task-1') => ({
  ...validOperation(operationId),
  entityType: 'task',
  entityKey: '323e4567-e89b-12d3-a456-426614174000',
  payload: {
    id: '323e4567-e89b-12d3-a456-426614174000', title: 'Read chapter',
    description: '', importance: 0, deadline: null, isCompleted: false,
    subtasks: [], createdAtUtc: '2026-11-25T00:00:00.000Z',
    updatedAtUtc: '2026-11-25T00:00:00.000Z', revision: 1,
  },
});

const validPlannedTaskOperation = (operationId = 'planned-task-1') => ({
  ...validOperation(operationId),
  entityType: 'plannedTask',
  entityKey: '423e4567-e89b-12d3-a456-426614174000',
  payload: {
    id: '423e4567-e89b-12d3-a456-426614174000',
    title: 'Write client brief', description: '', location: null,
    importance: 0, deadline: null, isCompleted: false,
    activitySyncId: '523e4567-e89b-12d3-a456-426614174000',
    startMinute: 540, endMinute: 600, date: '2026-11-25', ampmHalf: 'am',
    subtasks: [], createdAtUtc: '2026-11-25T00:00:00.000Z',
    updatedAtUtc: '2026-11-25T00:00:00.000Z', revision: 1,
  },
});

const validReflectionOperation = (operationId = 'reflection-1') => ({
  ...validOperation(operationId),
  entityType: 'reflection',
  entityKey: '2026-11-27',
  payload: {
    id: '2026-11-27', feeling: 'good', proudOfToday: 'Kept my promise',
    note: '', completedCount: 2, totalCount: 3,
    updatedAtUtc: '2026-11-27T12:00:00.000Z',
    revision: new Date('2026-11-27T12:00:00.000Z').getTime(),
  },
});

const validFocusSessionOperation = (operationId = 'focus-session-1') => ({
  ...validOperation(operationId),
  entityType: 'focusSession',
  entityKey: '423e4567-e89b-42d3-a456-426614174000',
  payload: {
    id: '423e4567-e89b-42d3-a456-426614174000',
    sourceKind: 'focus_clock',
    titleSnapshot: 'Read chapter',
    goalId: null,
    goalTitleSnapshot: null,
    startedAtUtc: '2026-11-27T12:00:00.000Z',
    completedAtUtc: '2026-11-27T12:25:00.000Z',
    actualDurationSeconds: 1500,
    status: 'completed',
  },
});

test('registered owner can create and read an operation in own UID scope', async () => {
  const db = environment.authenticatedContext('owner', {
    firebase: { sign_in_provider: 'google.com' },
  }).firestore();
  const ref = db.doc('users/owner/sync_v1/operation-1');
  await assertSucceeds(ref.set(validOperation()));
  await assertSucceeds(ref.get());
});

test('another registered UID cannot read or write the owner operation', async () => {
  const ownerDb = environment.authenticatedContext('owner', {
    firebase: { sign_in_provider: 'google.com' },
  }).firestore();
  await assertSucceeds(
    ownerDb.doc('users/owner/sync_v1/operation-2').set(validOperation('operation-2')),
  );
  const otherDb = environment.authenticatedContext('other', {
    firebase: { sign_in_provider: 'google.com' },
  }).firestore();
  const ref = otherDb.doc('users/owner/sync_v1/operation-2');
  await assertFails(ref.get());
  await assertFails(ref.set(validOperation('operation-2')));
});

test('anonymous and unauthenticated access are denied', async () => {
  const anonymousDb = environment.authenticatedContext('anon', {
    firebase: { sign_in_provider: 'anonymous' },
  }).firestore();
  await assertFails(
    anonymousDb.doc('users/anon/sync_v1/operation-3').set(validOperation('operation-3')),
  );
  await assertFails(
    environment.unauthenticatedContext().firestore()
      .doc('users/owner/sync_v1/operation-1').get(),
  );
});

test('unlisted collections and malformed operation payloads are denied', async () => {
  const db = environment.authenticatedContext('owner', {
    firebase: { sign_in_provider: 'google.com' },
  }).firestore();
  await assertFails(db.doc('users/owner/activities/legacy').set({ title: 'Read' }));
  await assertFails(db.doc('users/other/sync_v1/operation-4').set(validOperation('operation-4')));
  await assertFails(
    db.doc('users/owner/sync_v1/operation-5').set({
      ...validOperation('operation-5'),
      entityType: 'activeTimer',
    }),
  );
  await assertFails(
    db.doc('users/owner/sync_v1/operation-6').set({
      ...validOperation('operation-6'),
      version: 99,
    }),
  );
  await assertFails(
    db.doc('users/owner/sync_v1/operation-7').set({
      ...validOperation('operation-7'),
      unexpected: true,
    }),
  );
});

test('task payloads use a strict portable schema and reject local IDs', async () => {
  const db = environment.authenticatedContext('owner', {
    firebase: { sign_in_provider: 'google.com' },
  }).firestore();
  await assertSucceeds(db.doc('users/owner/sync_v1/task-1').set(validTaskOperation()));
  await assertFails(db.doc('users/owner/sync_v1/task-private').set({
    ...validTaskOperation('task-private'),
    payload: {...validTaskOperation().payload, activityId: 42},
  }));
});

test('task payloads preserve Focus Clock planning fields', async () => {
  const db = environment.authenticatedContext('owner', {
    firebase: { sign_in_provider: 'google.com' },
  }).firestore();
  const operation = validTaskOperation('task-planned');
  operation.entityKey = '623e4567-e89b-12d3-a456-426614174000';
  operation.payload = {
    ...operation.payload,
    id: operation.entityKey,
    location: 'Library',
    activitySyncId: '723e4567-e89b-12d3-a456-426614174000',
    startMinute: 540,
    endMinute: 600,
    date: '2026-11-25',
    ampmHalf: 'am',
    subtasks: [{ title: 'Open notes', isCompleted: false }],
  };

  await assertSucceeds(
    db.doc('users/owner/sync_v1/task-planned').set(operation),
  );
});

test('planned task payloads accept stable IDs and reject device-local links', async () => {
  const db = environment.authenticatedContext('owner', {
    firebase: { sign_in_provider: 'google.com' },
  }).firestore();
  await assertSucceeds(
    db.doc('users/owner/sync_v1/planned-task-1').set(validPlannedTaskOperation()),
  );
  await assertFails(
    db.doc('users/owner/sync_v1/planned-task-private').set({
      ...validPlannedTaskOperation('planned-task-private'),
      payload: {
        ...validPlannedTaskOperation().payload,
        activityId: 42,
      },
    }),
  );
});

test('reflection payloads allow only explicitly scoped personal fields', async () => {
  const db = environment.authenticatedContext('owner', {
    firebase: { sign_in_provider: 'google.com' },
  }).firestore();
  await assertSucceeds(
    db.doc('users/owner/sync_v1/reflection-1').set(validReflectionOperation()),
  );
  await assertFails(
    db.doc('users/owner/sync_v1/reflection-private').set({
      ...validReflectionOperation('reflection-private'),
      payload: {...validReflectionOperation().payload, transcript: 'secret'},
    }),
  );
  await assertFails(
    db.doc('users/owner/sync_v1/reflection-bad-revision').set({
      ...validReflectionOperation('reflection-bad-revision'),
      payload: {...validReflectionOperation().payload, revision: 0},
    }),
  );
});

test('focus-session receipts are immutable and exclude device-local links', async () => {
  const db = environment.authenticatedContext('owner', {
    firebase: { sign_in_provider: 'google.com' },
  }).firestore();
  await assertSucceeds(
    db.doc('users/owner/sync_v1/focus-session-1').set(validFocusSessionOperation()),
  );
  await assertFails(
    db.doc('users/owner/sync_v1/focus-session-private').set({
      ...validFocusSessionOperation('focus-session-private'),
      payload: {...validFocusSessionOperation().payload, habitId: 42},
    }),
  );
  await assertFails(
    db.doc('users/owner/sync_v1/focus-session-edit').set({
      ...validFocusSessionOperation('focus-session-edit'),
      tombstone: true,
    }),
  );
});

test('operation receipts cannot be overwritten or deleted', async () => {
  const db = environment.authenticatedContext('owner', {
    firebase: { sign_in_provider: 'google.com' },
  }).firestore();
  const ref = db.doc('users/owner/sync_v1/operation-8');
  await assertSucceeds(ref.set(validOperation('operation-8')));
  await assertFails(ref.set(validOperation('operation-8')));
  await assertFails(ref.delete());
});

test('goal payloads cannot carry fields outside the consented scope', async () => {
  const db = environment.authenticatedContext('owner', {
    firebase: { sign_in_provider: 'google.com' },
  }).firestore();
  await assertFails(
    db.doc('users/owner/sync_v1/operation-private').set({
      ...validOperation('operation-private'),
      payload: {
        ...validOperation().payload,
        privateNote: 'unexpected',
      },
    }),
  );
  await assertFails(
    db.doc('users/owner/sync_v1/operation-malformed-goal').set({
      ...validOperation('operation-malformed-goal'),
      payload: {
        ...validOperation().payload,
        pinned: 'yes',
      },
    }),
  );
});

test('goal bootstrap snapshots and tombstones pass their exact schemas', async () => {
  const db = environment.authenticatedContext('owner', {
    firebase: { sign_in_provider: 'google.com' },
  }).firestore();
  await assertSucceeds(
    db.doc('users/owner/sync_v1/operation-snapshot').set({
      ...validOperation('operation-snapshot'),
      payload: {...validOperation().payload, _snapshot: true},
    }),
  );
  await assertSucceeds(
    db.doc('users/owner/sync_v1/operation-tombstone').set({
      ...validOperation('operation-tombstone'),
      payload: { id: 'entity-uuid' },
      tombstone: true,
    }),
  );
});

test('activity payloads use a strict portable schema', async () => {
  const db = environment.authenticatedContext('owner', {
    firebase: { sign_in_provider: 'google.com' },
  }).firestore();
  await assertSucceeds(
    db.doc('users/owner/sync_v1/activity-1').set(validActivityOperation()),
  );
  await assertFails(
    db.doc('users/owner/sync_v1/activity-private').set({
      ...validActivityOperation('activity-private'),
      payload: {...validActivityOperation().payload, habitId: 7},
    }),
  );
});

test('habit definitions and completion history use strict portable schemas', async () => {
  const db = environment.authenticatedContext('owner', {
    firebase: { sign_in_provider: 'google.com' },
  }).firestore();

  await assertSucceeds(
    db.doc('users/owner/sync_v1/habit-1').set(validHabitOperation()),
  );
  await assertSucceeds(
    db.doc('users/owner/sync_v1/habit-entry-1').set(validHabitEntryOperation()),
  );
  await assertSucceeds(
    db.doc('users/owner/sync_v1/habit-deleted').set({
      ...validHabitOperation('habit-deleted'),
      payload: { id: validHabitOperation().entityKey },
      tombstone: true,
    }),
  );
  await assertSucceeds(
    db.doc('users/owner/sync_v1/habit-entry-deleted').set({
      ...validHabitEntryOperation('habit-entry-deleted'),
      payload: { id: validHabitEntryOperation().entityKey },
      tombstone: true,
    }),
  );
  await assertFails(
    db.doc('users/owner/sync_v1/habit-extra-field').set({
      ...validHabitOperation('habit-extra-field'),
      payload: {...validHabitOperation().payload, secret: 'must not sync'},
    }),
  );
  await assertFails(
    db.doc('users/owner/sync_v1/habit-entry-wrong-parent').set({
      ...validHabitEntryOperation('habit-entry-wrong-parent'),
      payload: {
        ...validHabitEntryOperation().payload,
        habitId: 'not-a-stable-id',
      },
    }),
  );
});
