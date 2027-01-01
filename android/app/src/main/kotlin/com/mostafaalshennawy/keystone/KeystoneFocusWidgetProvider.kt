package com.mostafaalshennawy.keystone

import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.Context
import android.widget.RemoteViews

/**
 * Quick Focus Launcher (`2x2`) widget with static active/paused badge (zero
 * background ticking) and `25 / 50 / 90` minute launch presets.
 */
class KeystoneFocusWidgetProvider : AppWidgetProvider() {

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
                    val views = RemoteViews(context.packageName, R.layout.widget_focus)
                    val active = (result as? WidgetLoadResult.Ready)?.snapshot?.activeFocusPlannedMinutes
                    val paused = (result as? WidgetLoadResult.Ready)?.snapshot?.activeFocusPaused ?: false

                    if (active != null) {
                        views.setTextViewText(R.id.focus_status, if (paused) "PAUSED" else "ACTIVE")
                        views.setTextViewText(R.id.focus_start_btn, "Open Focus")
                    } else {
                        views.setTextViewText(R.id.focus_status, "FOCUS")
                        views.setTextViewText(R.id.focus_start_btn, "Start 50m")
                    }

                    views.setOnClickPendingIntent(
                        R.id.focus_root,
                        KeystoneWidgetUpdater.openAppPendingIntent(context, "/focus", id * 20 + 401)
                    )
                    views.setOnClickPendingIntent(
                        R.id.focus_start_btn,
                        KeystoneWidgetUpdater.openAppPendingIntent(context, "/focus", id * 20 + 402, focusMinutes = 50)
                    )
                    views.setOnClickPendingIntent(
                        R.id.focus_preset_25,
                        KeystoneWidgetUpdater.openAppPendingIntent(context, "/focus", id * 20 + 403, focusMinutes = 25)
                    )
                    views.setOnClickPendingIntent(
                        R.id.focus_preset_50,
                        KeystoneWidgetUpdater.openAppPendingIntent(context, "/focus", id * 20 + 404, focusMinutes = 50)
                    )
                    views.setOnClickPendingIntent(
                        R.id.focus_preset_90,
                        KeystoneWidgetUpdater.openAppPendingIntent(context, "/focus", id * 20 + 405, focusMinutes = 90)
                    )
                    appWidgetManager.updateAppWidget(id, views)
                }
            } finally {
                pendingResult.finish()
            }
        }
    }
}
