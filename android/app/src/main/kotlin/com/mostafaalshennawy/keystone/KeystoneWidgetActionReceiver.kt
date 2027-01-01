package com.mostafaalshennawy.keystone

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent

/**
 * Handles interactive taps from home-screen widgets (check off task, toggle
 * Daily Big 3 slot) safely off the main thread using [goAsync].
 *
 * Never modifies `daily_stats` directly — Dart's `DailyStatsCalculator` remains
 * the sole writer of derived points and rating rows.
 */
class KeystoneWidgetActionReceiver : BroadcastReceiver() {

    override fun onReceive(context: Context, intent: Intent?) {
        val action = intent?.action ?: return
        val targetId = intent.getStringExtra(EXTRA_TARGET_ID) ?: return
        val pendingResult = goAsync()

        KeystoneWidgetDataLoader.executor.execute {
            try {
                when (action) {
                    ACTION_COMPLETE_TASK -> completeTask(context, targetId)
                    ACTION_TOGGLE_PLAN_SLOT -> togglePlanSlot(context, targetId)
                }
                KeystoneWidgetUpdater.updateAllWidgets(context)
            } finally {
                pendingResult.finish()
            }
        }
    }

    private fun completeTask(context: Context, taskId: String) {
        val (db, error) = KeystoneWidgetDataLoader.openSafeDatabase(context, readOnlyIntent = false)
        if (error != null || db == null) return
        try {
            val nowIso = KeystoneWidgetDataLoader.nowUtcMicrosIso()
            db.execSQL(
                """
                UPDATE tasks
                SET is_completed = 1, completed_at = ?, updated_at = ?, is_synced = 0
                WHERE id = ? AND is_deleted = 0
                """.trimIndent(),
                arrayOf(nowIso, nowIso, taskId)
            )
            // Keep any linked Big 3 slot aligned with the completed task.
            db.execSQL(
                """
                UPDATE daily_plan
                SET is_done = 1, updated_at = ?, is_synced = 0
                WHERE task_id = ? AND is_deleted = 0
                """.trimIndent(),
                arrayOf(nowIso, taskId)
            )
        } catch (_: Exception) {
        } finally {
            db.close()
        }
    }

    private fun togglePlanSlot(context: Context, slotId: String) {
        val (db, error) = KeystoneWidgetDataLoader.openSafeDatabase(context, readOnlyIntent = false)
        if (error != null || db == null) return
        try {
            var currentDone = 0
            var taskId: String? = null
            db.rawQuery(
                "SELECT is_done, task_id FROM daily_plan WHERE id = ? AND is_deleted = 0 LIMIT 1",
                arrayOf(slotId)
            ).use { c ->
                if (!c.moveToFirst()) return
                currentDone = c.getInt(0)
                taskId = if (c.isNull(1)) null else c.getString(1)
            }
            val nextDone = if (currentDone == 1) 0 else 1
            val nowIso = KeystoneWidgetDataLoader.nowUtcMicrosIso()
            if (!taskId.isNullOrEmpty()) {
                db.execSQL(
                    """
                    UPDATE tasks
                    SET is_completed = ?, completed_at = ?, updated_at = ?, is_synced = 0
                    WHERE id = ? AND is_deleted = 0
                    """.trimIndent(),
                    arrayOf<Any?>(nextDone, if (nextDone == 1) nowIso else null, nowIso, taskId)
                )
            }
            db.execSQL(
                """
                UPDATE daily_plan
                SET is_done = ?, updated_at = ?, is_synced = 0
                WHERE id = ? AND is_deleted = 0
                """.trimIndent(),
                arrayOf<Any>(nextDone, nowIso, slotId)
            )
        } catch (_: Exception) {
        } finally {
            db.close()
        }
    }

    companion object {
        const val ACTION_COMPLETE_TASK = "com.mostafaalshennawy.keystone.WIDGET_COMPLETE_TASK"
        const val ACTION_TOGGLE_PLAN_SLOT = "com.mostafaalshennawy.keystone.WIDGET_TOGGLE_PLAN_SLOT"
        const val EXTRA_TARGET_ID = "target_id"
    }
}
