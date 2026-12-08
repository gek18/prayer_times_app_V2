package com.wisam.salatTime

import android.app.AlarmManager
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import dev.fluttercommunity.workmanager.WorkManagerWrapper
import dev.fluttercommunity.workmanager.pigeon.BackoffPolicy
import dev.fluttercommunity.workmanager.pigeon.BackoffPolicyConfig
import dev.fluttercommunity.workmanager.pigeon.ExistingWorkPolicy
import dev.fluttercommunity.workmanager.pigeon.OneOffTaskRequest

/**
 * Runs the existing cached-notification refresh once when scheduled requests go
 * stale while the app is closed: after boot (the notification plugin drops exact
 * requests it may no longer submit), after an update, and when Android reports
 * that exact alarms were granted.
 */
class NotificationRecoveryReceiver : BroadcastReceiver() {
  override fun onReceive(context: Context, intent: Intent) {
    if (intent.action != Intent.ACTION_BOOT_COMPLETED &&
      intent.action != Intent.ACTION_MY_PACKAGE_REPLACED &&
      intent.action != AlarmManager.ACTION_SCHEDULE_EXACT_ALARM_PERMISSION_STATE_CHANGED
    ) {
      return
    }
    WorkManagerWrapper(context.applicationContext).enqueueOneOffTask(
      OneOffTaskRequest(
        uniqueName = "prayer_notification_recovery_v1",
        // Must match prayerRefreshRecoveryTaskName in prayer_background_work.dart.
        taskName = "refresh_prayer_notification_window_recovery",
        // Never cancel a running job: a stopped engine cannot release the sync
        // lock. APPEND maps to WorkManager's APPEND_OR_REPLACE.
        existingWorkPolicy = ExistingWorkPolicy.APPEND,
        backoffPolicy = BackoffPolicyConfig(BackoffPolicy.EXPONENTIAL, 30_000L)
      )
    )
  }
}
