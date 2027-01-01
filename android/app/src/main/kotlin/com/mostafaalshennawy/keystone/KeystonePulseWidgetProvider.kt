package com.mostafaalshennawy.keystone

import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.Context
import android.widget.RemoteViews

/** Compact `2x1` pill widget showing live streak + today's focus minutes. */
class KeystonePulseWidgetProvider : AppWidgetProvider() {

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
                    val views = RemoteViews(context.packageName, R.layout.widget_pulse)
                    views.setOnClickPendingIntent(
                        R.id.pulse_root,
                        KeystoneWidgetUpdater.openAppPendingIntent(context, "/unlocks", id * 20 + 201)
                    )
                    if (result is WidgetLoadResult.Ready) {
                        views.setTextViewText(R.id.pulse_streak, "${result.snapshot.currentStreak}d")
                        views.setTextViewText(R.id.pulse_minutes, "${result.snapshot.todayFocusMinutes}m")
                    } else {
                        views.setTextViewText(R.id.pulse_streak, "—")
                        views.setTextViewText(R.id.pulse_minutes, "0m")
                    }
                    appWidgetManager.updateAppWidget(id, views)
                }
            } finally {
                pendingResult.finish()
            }
        }
    }
}
