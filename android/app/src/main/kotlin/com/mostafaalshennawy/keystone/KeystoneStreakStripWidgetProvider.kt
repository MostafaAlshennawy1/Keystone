package com.mostafaalshennawy.keystone

import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.Context
import android.widget.RemoteViews

/** Slim `4x1` bar widget showing the last 7 local days of consistency. */
class KeystoneStreakStripWidgetProvider : AppWidgetProvider() {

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
                    val views = RemoteViews(context.packageName, R.layout.widget_streak_strip)
                    views.setOnClickPendingIntent(
                        R.id.strip_root,
                        KeystoneWidgetUpdater.openAppPendingIntent(context, "/unlocks", id * 20 + 501)
                    )
                    if (result is WidgetLoadResult.Ready) {
                        views.setTextViewText(R.id.strip_streak, "${result.snapshot.currentStreak}d")
                        val days = result.snapshot.last7Days
                        for (i in 0 until 7) {
                            if (i >= days.size) continue
                            val day = days[i]
                            views.setTextViewText(LBL_IDS[i], day.label)
                            val res = when {
                                day.worked -> R.drawable.widget_day_worked
                                day.froze -> R.drawable.widget_day_froze
                                else -> R.drawable.widget_day_missed
                            }
                            views.setImageViewResource(BAR_IDS[i], res)
                        }
                    } else {
                        views.setTextViewText(R.id.strip_streak, "0d")
                        for (i in 0 until 7) {
                            views.setImageViewResource(BAR_IDS[i], R.drawable.widget_day_missed)
                        }
                    }
                    appWidgetManager.updateAppWidget(id, views)
                }
            } finally {
                pendingResult.finish()
            }
        }
    }

    companion object {
        private val BAR_IDS = intArrayOf(
            R.id.strip_bar_0, R.id.strip_bar_1, R.id.strip_bar_2,
            R.id.strip_bar_3, R.id.strip_bar_4, R.id.strip_bar_5, R.id.strip_bar_6
        )
        private val LBL_IDS = intArrayOf(
            R.id.strip_lbl_0, R.id.strip_lbl_1, R.id.strip_lbl_2,
            R.id.strip_lbl_3, R.id.strip_lbl_4, R.id.strip_lbl_5, R.id.strip_lbl_6
        )
    }
}
