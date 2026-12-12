enum SyncConsentScope { goal, activity, habit, task, reflection, focusSession, dailyNote }

Set<SyncConsentScope> selectSyncScopes({
  required bool forcePull,
  required bool goalConsented,
  required bool activityConsented,
  required bool habitConsented,
  required bool taskConsented,
  required bool reflectionConsented,
  bool focusSessionConsented = false,
  bool dailyNoteConsented = false,
  required bool goalPending,
  required bool activityPending,
  required bool habitPending,
  required bool taskPending,
  required bool reflectionPending,
  bool focusSessionPending = false,
  bool dailyNotePending = false,
}) => {
  if (goalConsented && (forcePull || goalPending)) SyncConsentScope.goal,
  if (activityConsented && (forcePull || activityPending))
    SyncConsentScope.activity,
  if (habitConsented && (forcePull || habitPending)) SyncConsentScope.habit,
  if (taskConsented && (forcePull || taskPending)) SyncConsentScope.task,
  if (reflectionConsented && (forcePull || reflectionPending))
    SyncConsentScope.reflection,
  if (focusSessionConsented && (forcePull || focusSessionPending))
    SyncConsentScope.focusSession,
  if (dailyNoteConsented && (forcePull || dailyNotePending))
    SyncConsentScope.dailyNote,
};
