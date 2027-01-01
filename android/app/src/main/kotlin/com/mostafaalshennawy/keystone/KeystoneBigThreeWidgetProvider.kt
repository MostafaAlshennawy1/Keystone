package com.mostafaalshennawy.keystone

import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.Context
import android.view.View
import android.widget.RemoteViews

/** Daily Big 3 (`4x2`) horizontal card widget showing today's 3 plan slots. */
class KeystoneBigThreeWidgetProvider : AppWidgetProvider() {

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
        private val ROW_IDS = intArrayOf(R.id.big3_row_0, R.id.big3_row_1, R.id.big3_row_2)
        private val TITLE_IDS = intArrayOf(R.id.big3_title_0, R.id.big3_title_1, R.id.big3_title_2)
        private val CARRIED_IDS = intArrayOf(R.id.big3_carried_0, R.id.big3_carried_1, R.id.big3_carried_2)
        private val CHECK_IDS = intArrayOf(R.id.big3_check_0, R.id.big3_check_1, R.id.big3_check_2)

        private fun buildViews(
            context: Context,
            appWidgetId: Int,
            result: WidgetLoadResult
        ): RemoteViews {
            val views = RemoteViews(context.packageName, R.layout.widget_big_three)
            views.setOnClickPendingIntent(
                R.id.big3_root,
                KeystoneWidgetUpdater.openAppPendingIntent(context, "/", appWidgetId * 20 + 101)
            )

            if (result !is WidgetLoadResult.Ready || result.snapshot.planSlots.isEmpty()) {
                val msg = if (result is WidgetLoadResult.Ready) {
                    "Tap to plan today's Big 3"
                } else {
                    KeystoneWidgetUpdater.statusMessage(result)
                }
                views.setTextViewText(R.id.big3_progress, "0 / 3")
                views.setTextViewText(R.id.big3_empty, msg)
                views.setViewVisibility(R.id.big3_empty, View.VISIBLE)
                views.setViewVisibility(R.id.big3_rows, View.GONE)
                return views
            }

            val slotsByIdx = result.snapshot.planSlots.associateBy { it.slotIndex }
            val doneCount = result.snapshot.planSlots.count { it.isDone }
            views.setTextViewText(R.id.big3_progress, "$doneCount / 3")
            views.setViewVisibility(R.id.big3_empty, View.GONE)
            views.setViewVisibility(R.id.big3_rows, View.VISIBLE)

            for (i in 0 until 3) {
                val slot = slotsByIdx[i]
                if (slot != null) {
                    views.setViewVisibility(ROW_IDS[i], View.VISIBLE)
                    views.setTextViewText(TITLE_IDS[i], slot.title)
                    views.setViewVisibility(CARRIED_IDS[i], if (slot.isCarried && !slot.isDone) View.VISIBLE else View.GONE)
                    views.setImageViewResource(
                        CHECK_IDS[i],
                        if (slot.isDone) R.drawable.widget_checkbox_done else R.drawable.widget_checkbox_open
                    )
                    views.setViewVisibility(CHECK_IDS[i], View.VISIBLE)
                    views.setOnClickPendingIntent(
                        CHECK_IDS[i],
                        KeystoneWidgetUpdater.actionPendingIntent(
                            context,
                            KeystoneWidgetActionReceiver.ACTION_TOGGLE_PLAN_SLOT,
                            slot.id,
                            appWidgetId * 20 + 110 + i
                        )
                    )
                } else {
                    views.setViewVisibility(ROW_IDS[i], View.VISIBLE)
                    views.setTextViewText(TITLE_IDS[i], "—")
                    views.setViewVisibility(CARRIED_IDS[i], View.GONE)
                    views.setViewVisibility(CHECK_IDS[i], View.INVISIBLE)
                }
            }
            return views
        }
    }
}
