package com.mostafaalshennawy.keystone

import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.Context
import android.view.View
import android.widget.RemoteViews

/**
 * Upgraded Keystone Tasks home-screen widget (`4x2`–`4x4` resizable card).
 * Keeps the original class name so existing pinned widgets survive app upgrades.
 */
class KeystoneWidgetProvider : AppWidgetProvider() {

    override fun onReceive(context: Context, intent: android.content.Intent) {
        if (!KeystoneWidgetUpdater.handleSystemBroadcast(context, intent)) {
            super.onReceive(context, intent)
        }
    }

    override fun onUpdate(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetIds: IntArray
    ) {
        val pendingResult = goAsync()
        KeystoneWidgetDataLoader.executor.execute {
            try {
                val result = KeystoneWidgetDataLoader.loadSnapshot(context)
                for (id in appWidgetIds) {
                    appWidgetManager.updateAppWidget(id, buildViews(context, id, result))
                }
            } finally {
                pendingResult.finish()
            }
        }
    }

    companion object {
        const val CHANNEL_NAME = "keystone/home_widget"

        fun triggerUpdate(context: Context) = KeystoneWidgetUpdater.updateAllWidgets(context)

        fun saveActiveDatabase(context: Context, databaseName: String?) =
            KeystoneWidgetUpdater.saveActiveDatabase(context, databaseName)

        private val ROW_IDS = intArrayOf(
            R.id.task_row_0, R.id.task_row_1, R.id.task_row_2, R.id.task_row_3, R.id.task_row_4
        )
        private val CHECK_IDS = intArrayOf(
            R.id.task_check_0, R.id.task_check_1, R.id.task_check_2, R.id.task_check_3, R.id.task_check_4
        )
        private val DOT_IDS = intArrayOf(
            R.id.task_dot_0, R.id.task_dot_1, R.id.task_dot_2, R.id.task_dot_3, R.id.task_dot_4
        )
        private val TITLE_IDS = intArrayOf(
            R.id.task_title_0, R.id.task_title_1, R.id.task_title_2, R.id.task_title_3, R.id.task_title_4
        )
        private val DUE_IDS = intArrayOf(
            R.id.task_due_0, R.id.task_due_1, R.id.task_due_2, R.id.task_due_3, R.id.task_due_4
        )

        private fun buildViews(
            context: Context,
            appWidgetId: Int,
            result: WidgetLoadResult
        ): RemoteViews {
            val views = RemoteViews(context.packageName, R.layout.widget_keystone)
            views.setOnClickPendingIntent(
                R.id.widget_root,
                KeystoneWidgetUpdater.openAppPendingIntent(context, "/", appWidgetId * 20 + 1)
            )
            views.setOnClickPendingIntent(
                R.id.widget_add_btn,
                KeystoneWidgetUpdater.openAppPendingIntent(context, "/?action=new_task", appWidgetId * 20 + 2)
            )

            if (result !is WidgetLoadResult.Ready || result.snapshot.tasks.isEmpty()) {
                val open = if (result is WidgetLoadResult.Ready) result.snapshot.openTasksCount else 0
                views.setTextViewText(R.id.widget_count, "$open open")
                views.setTextViewText(R.id.widget_empty, KeystoneWidgetUpdater.statusMessage(result))
                views.setViewVisibility(R.id.widget_empty, View.VISIBLE)
                views.setViewVisibility(R.id.widget_rows, View.GONE)
                return views
            }

            val snap = result.snapshot
            views.setTextViewText(R.id.widget_count, "${snap.openTasksCount} open")
            views.setViewVisibility(R.id.widget_empty, View.GONE)
            views.setViewVisibility(R.id.widget_rows, View.VISIBLE)

            for (i in ROW_IDS.indices) {
                if (i < snap.tasks.size) {
                    val task = snap.tasks[i]
                    views.setViewVisibility(ROW_IDS[i], View.VISIBLE)
                    views.setTextViewText(TITLE_IDS[i], task.title)
                    views.setTextViewText(DUE_IDS[i], task.dueLabel)
                    views.setViewVisibility(DUE_IDS[i], if (task.dueLabel.isEmpty()) View.GONE else View.VISIBLE)
                    views.setImageViewResource(CHECK_IDS[i], R.drawable.widget_checkbox_open)

                    val dotRes = when {
                        task.isOverdue -> R.drawable.widget_dot_overdue
                        task.priority >= 2 -> R.drawable.widget_dot_p1
                        task.priority == 1 -> R.drawable.widget_dot_p2
                        else -> R.drawable.widget_dot_p3
                    }
                    views.setImageViewResource(DOT_IDS[i], dotRes)
                    views.setOnClickPendingIntent(
                        CHECK_IDS[i],
                        KeystoneWidgetUpdater.actionPendingIntent(
                            context,
                            KeystoneWidgetActionReceiver.ACTION_COMPLETE_TASK,
                            task.id,
                            appWidgetId * 20 + 10 + i
                        )
                    )
                } else {
                    views.setViewVisibility(ROW_IDS[i], View.GONE)
                }
            }
            return views
        }
    }
}
