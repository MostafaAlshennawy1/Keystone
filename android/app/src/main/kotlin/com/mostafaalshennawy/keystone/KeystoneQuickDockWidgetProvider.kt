package com.mostafaalshennawy.keystone

import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.Context
import android.widget.RemoteViews

/** Slim `4x1` Quick Actions Dock with fast links to + Task, Focus, and Big 3. */
class KeystoneQuickDockWidgetProvider : AppWidgetProvider() {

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
                for (id in appWidgetIds) {
                    val views = RemoteViews(context.packageName, R.layout.widget_quick_dock)
                    views.setOnClickPendingIntent(
                        R.id.dock_add_task,
                        KeystoneWidgetUpdater.openAppPendingIntent(context, "/?action=new_task", id * 20 + 601)
                    )
                    views.setOnClickPendingIntent(
                        R.id.dock_focus,
                        KeystoneWidgetUpdater.openAppPendingIntent(context, "/focus", id * 20 + 602)
                    )
                    views.setOnClickPendingIntent(
                        R.id.dock_big3,
                        KeystoneWidgetUpdater.openAppPendingIntent(context, "/", id * 20 + 603)
                    )
                    appWidgetManager.updateAppWidget(id, views)
                }
            } finally {
                pendingResult.finish()
            }
        }
    }
}
