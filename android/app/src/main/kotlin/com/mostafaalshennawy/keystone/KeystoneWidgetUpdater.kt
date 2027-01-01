package com.mostafaalshennawy.keystone

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.content.ComponentName
import android.content.Context
import android.content.Intent

/**
 * Coordinates updates, active-database tracking, and safe PendingIntents across
 * ALL 7 Keystone home-screen widget providers.
 */
object KeystoneWidgetUpdater {
    const val EXTRA_WIDGET_ROUTE = "keystone_widget_route"
    const val EXTRA_FOCUS_MINUTES = "keystone_focus_minutes"

    val ALL_PROVIDERS: List<Class<*>> = listOf(
        KeystoneWidgetProvider::class.java,
        KeystoneBigThreeWidgetProvider::class.java,
        KeystonePulseWidgetProvider::class.java,
        KeystoneScoreWidgetProvider::class.java,
        KeystoneFocusWidgetProvider::class.java,
        KeystoneStreakStripWidgetProvider::class.java,
        KeystoneQuickDockWidgetProvider::class.java,
        KeystoneTodayDashboardWidgetProvider::class.java
    )

    fun saveActiveDatabase(context: Context, databaseName: String?) {
        val editor = context.getSharedPreferences(
            KeystoneWidgetDataLoader.PREFS_NAME,
            Context.MODE_PRIVATE
        ).edit()
        if (databaseName.isNullOrEmpty()) {
            editor.remove(KeystoneWidgetDataLoader.KEY_DATABASE_NAME)
        } else {
            editor.putString(KeystoneWidgetDataLoader.KEY_DATABASE_NAME, databaseName)
        }
        editor.apply()
    }

    fun updateAllWidgets(context: Context) {
        val manager = AppWidgetManager.getInstance(context)
        for (provider in ALL_PROVIDERS) {
            val component = ComponentName(context, provider)
            val ids = manager.getAppWidgetIds(component)
            if (ids.isEmpty()) continue
            val intent = Intent(context, provider).apply {
                action = AppWidgetManager.ACTION_APPWIDGET_UPDATE
                putExtra(AppWidgetManager.EXTRA_APPWIDGET_IDS, ids)
            }
            context.sendBroadcast(intent)
        }
    }

    /**
     * Opens Keystone at [route] WITHOUT destroying a running Focus block
     * (`FLAG_ACTIVITY_SINGLE_TOP | FLAG_ACTIVITY_CLEAR_TOP`).
     */
    fun openAppPendingIntent(
        context: Context,
        route: String,
        requestCode: Int,
        focusMinutes: Int? = null
    ): PendingIntent {
        val intent = Intent(context, MainActivity::class.java).apply {
            flags = Intent.FLAG_ACTIVITY_NEW_TASK or
                Intent.FLAG_ACTIVITY_SINGLE_TOP or
                Intent.FLAG_ACTIVITY_CLEAR_TOP
            putExtra(EXTRA_WIDGET_ROUTE, route)
            if (focusMinutes != null) {
                putExtra(EXTRA_FOCUS_MINUTES, focusMinutes)
            }
        }
        return PendingIntent.getActivity(
            context,
            requestCode,
            intent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )
    }

    fun actionPendingIntent(
        context: Context,
        action: String,
        targetId: String,
        requestCode: Int
    ): PendingIntent {
        val intent = Intent(context, KeystoneWidgetActionReceiver::class.java).apply {
            this.action = action
            putExtra(KeystoneWidgetActionReceiver.EXTRA_TARGET_ID, targetId)
        }
        return PendingIntent.getBroadcast(
            context,
            requestCode,
            intent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )
    }

    fun statusMessage(result: WidgetLoadResult): String = when (result) {
        WidgetLoadResult.SignedOut -> "Sign in to view Keystone"
        WidgetLoadResult.MissingDatabase -> "Open Keystone to load data"
        WidgetLoadResult.NewerSchema -> "Update Keystone to view data"
        is WidgetLoadResult.TransientError -> "Open Keystone to refresh"
        is WidgetLoadResult.Ready -> "All clear for today"
    }

    /** Handles midnight, clock, timezone, and package-replace broadcasts. */
    fun handleSystemBroadcast(context: Context, intent: Intent?): Boolean {
        val action = intent?.action ?: return false
        return when (action) {
            Intent.ACTION_DATE_CHANGED,
            Intent.ACTION_TIME_CHANGED,
            Intent.ACTION_TIMEZONE_CHANGED,
            Intent.ACTION_MY_PACKAGE_REPLACED -> {
                updateAllWidgets(context)
                true
            }
            else -> false
        }
    }
}
