package com.mostafaalshennawy.keystone

import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.Context
import android.widget.RemoteViews

/**
 * Rounded square (`2x2`) widget displaying today's focus progress ring,
 * streak, tier, and **Keystone Rating** (explicitly labeled KEYSTONE — Rule 1).
 */
class KeystoneScoreWidgetProvider : AppWidgetProvider() {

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
                val minutes = if (result is WidgetLoadResult.Ready) result.snapshot.todayFocusMinutes else 0
                val ringBitmap = KeystoneWidgetDataLoader.drawGoalRingBitmap(context, minutes)

                for (id in appWidgetIds) {
                    val views = RemoteViews(context.packageName, R.layout.widget_score)
                    views.setOnClickPendingIntent(
                        R.id.score_root,
                        KeystoneWidgetUpdater.openAppPendingIntent(context, "/unlocks", id * 20 + 301)
                    )
                    views.setImageViewBitmap(R.id.score_ring, ringBitmap)
                    if (result is WidgetLoadResult.Ready) {
                        val s = result.snapshot
                        views.setTextViewText(R.id.score_rating, "${s.keystoneRating}")
                        views.setTextViewText(R.id.score_meta, "${s.tierName} · ${s.currentStreak}d")
                    } else {
                        views.setTextViewText(R.id.score_rating, "—")
                        views.setTextViewText(R.id.score_meta, KeystoneWidgetUpdater.statusMessage(result))
                    }
                    appWidgetManager.updateAppWidget(id, views)
                }
            } finally {
                pendingResult.finish()
            }
        }
    }
}
