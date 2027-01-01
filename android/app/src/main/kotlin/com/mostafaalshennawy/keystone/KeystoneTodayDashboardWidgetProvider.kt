package com.mostafaalshennawy.keystone

import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.Context
import android.content.Intent
import android.view.View
import android.widget.RemoteViews

/**
 * Combined Today Dashboard (`4x3`) widget uniting Daily Big 3, top 2 open
 * tasks, 7-day consistency strip, today's focus minutes, and **Keystone Rating**
 * (explicitly labeled — Rule 1).
 */
class KeystoneTodayDashboardWidgetProvider : AppWidgetProvider() {

    override fun onReceive(context: Context, intent: Intent) {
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
        private val P_TITLE = intArrayOf(R.id.dash_p_title_0, R.id.dash_p_title_1, R.id.dash_p_title_2)
        private val P_CHECK = intArrayOf(R.id.dash_p_check_0, R.id.dash_p_check_1, R.id.dash_p_check_2)
        private val T_ROW = intArrayOf(R.id.dash_t_row_0, R.id.dash_t_row_1)
        private val T_TITLE = intArrayOf(R.id.dash_t_title_0, R.id.dash_t_title_1)
        private val T_CHECK = intArrayOf(R.id.dash_t_check_0, R.id.dash_t_check_1)
        private val T_DOT = intArrayOf(R.id.dash_t_dot_0, R.id.dash_t_dot_1)
        private val BARS = intArrayOf(
            R.id.dash_bar_0, R.id.dash_bar_1, R.id.dash_bar_2,
            R.id.dash_bar_3, R.id.dash_bar_4, R.id.dash_bar_5, R.id.dash_bar_6
        )

        private fun buildViews(
            context: Context,
            appWidgetId: Int,
            result: WidgetLoadResult
        ): RemoteViews {
            val views = RemoteViews(context.packageName, R.layout.widget_today_dashboard)
            views.setOnClickPendingIntent(
                R.id.dash_root,
                KeystoneWidgetUpdater.openAppPendingIntent(context, "/", appWidgetId * 30 + 701)
            )
            views.setOnClickPendingIntent(
                R.id.dash_add_btn,
                KeystoneWidgetUpdater.openAppPendingIntent(context, "/?action=new_task", appWidgetId * 30 + 702)
            )
            views.setOnClickPendingIntent(
                R.id.dash_focus_btn,
                KeystoneWidgetUpdater.openAppPendingIntent(context, "/focus", appWidgetId * 30 + 703)
            )

            if (result !is WidgetLoadResult.Ready) {
                views.setTextViewText(R.id.dash_rating_pill, KeystoneWidgetUpdater.statusMessage(result))
                views.setViewVisibility(R.id.dash_t_row_0, View.GONE)
                views.setViewVisibility(R.id.dash_t_row_1, View.GONE)
                for (i in 0 until 3) {
                    views.setTextViewText(P_TITLE[i], "—")
                    views.setViewVisibility(P_CHECK[i], View.INVISIBLE)
                }
                for (i in 0 until 7) {
                    views.setImageViewResource(BARS[i], R.drawable.widget_day_missed)
                }
                return views
            }

            val s = result.snapshot
            views.setTextViewText(R.id.dash_rating_pill, "Keystone ${s.keystoneRating} · ${s.currentStreak}d")
            views.setTextViewText(
                R.id.dash_focus_btn,
                if (s.activeFocusPlannedMinutes != null) {
                    if (s.activeFocusPaused) "Paused · ${s.todayFocusMinutes}m" else "Active · ${s.todayFocusMinutes}m"
                } else {
                    "Focus · ${s.todayFocusMinutes}m"
                }
            )

            val slotsByIdx = s.planSlots.associateBy { it.slotIndex }
            for (i in 0 until 3) {
                val slot = slotsByIdx[i]
                if (slot != null) {
                    views.setTextViewText(P_TITLE[i], slot.title)
                    views.setImageViewResource(
                        P_CHECK[i],
                        if (slot.isDone) R.drawable.widget_checkbox_done else R.drawable.widget_checkbox_open
                    )
                    views.setViewVisibility(P_CHECK[i], View.VISIBLE)
                    views.setOnClickPendingIntent(
                        P_CHECK[i],
                        KeystoneWidgetUpdater.actionPendingIntent(
                            context,
                            KeystoneWidgetActionReceiver.ACTION_TOGGLE_PLAN_SLOT,
                            slot.id,
                            appWidgetId * 30 + 710 + i
                        )
                    )
                } else {
                    views.setTextViewText(P_TITLE[i], "—")
                    views.setViewVisibility(P_CHECK[i], View.INVISIBLE)
                }
            }

            for (i in 0 until 2) {
                if (i < s.tasks.size) {
                    val t = s.tasks[i]
                    views.setViewVisibility(T_ROW[i], View.VISIBLE)
                    views.setTextViewText(T_TITLE[i], t.title)
                    views.setImageViewResource(T_CHECK[i], R.drawable.widget_checkbox_open)
                    views.setImageViewResource(
                        T_DOT[i],
                        when {
                            t.isOverdue -> R.drawable.widget_dot_overdue
                            t.priority >= 2 -> R.drawable.widget_dot_p1
                            t.priority == 1 -> R.drawable.widget_dot_p2
                            else -> R.drawable.widget_dot_p3
                        }
                    )
                    views.setOnClickPendingIntent(
                        T_CHECK[i],
                        KeystoneWidgetUpdater.actionPendingIntent(
                            context,
                            KeystoneWidgetActionReceiver.ACTION_COMPLETE_TASK,
                            t.id,
                            appWidgetId * 30 + 720 + i
                        )
                    )
                } else {
                    views.setViewVisibility(T_ROW[i], View.GONE)
                }
            }

            for (i in 0 until 7) {
                val res = if (i < s.last7Days.size) {
                    when {
                        s.last7Days[i].worked -> R.drawable.widget_day_worked
                        s.last7Days[i].froze -> R.drawable.widget_day_froze
                        else -> R.drawable.widget_day_missed
                    }
                } else {
                    R.drawable.widget_day_missed
                }
                views.setImageViewResource(BARS[i], res)
            }
            return views
        }
    }
}
