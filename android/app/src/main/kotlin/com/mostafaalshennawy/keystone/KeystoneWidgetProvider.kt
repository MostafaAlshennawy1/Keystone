package com.mostafaalshennawy.keystone

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.database.sqlite.SQLiteDatabase
import android.widget.RemoteViews
import java.io.File

/**
 * Android home-screen widget showing the open tasks from the same SQLite
 * database the Flutter app uses. The Dart side tells us which per-user
 * database file is active through the `keystone/home_widget` channel and
 * calls [triggerUpdate] after task changes; the system also calls
 * [onUpdate] periodically (see res/xml/keystone_widget_info.xml).
 */
class KeystoneWidgetProvider : AppWidgetProvider() {

    override fun onUpdate(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetIds: IntArray
    ) {
        for (appWidgetId in appWidgetIds) {
            updateWidget(context, appWidgetManager, appWidgetId)
        }
    }

    companion object {
        const val CHANNEL_NAME = "keystone/home_widget"
        private const val PREFS_NAME = "keystone_widget"
        private const val KEY_DATABASE_NAME = "databaseName"
        private const val DEFAULT_DATABASE_NAME = "keystone.db"
        private const val MAX_TASKS_SHOWN = 5

        /** Broadcasts an update to every placed widget instance. */
        fun triggerUpdate(context: Context) {
            val manager = AppWidgetManager.getInstance(context)
            val component = ComponentName(context, KeystoneWidgetProvider::class.java)
            val ids = manager.getAppWidgetIds(component)
            if (ids.isEmpty()) return
            val intent = Intent(context, KeystoneWidgetProvider::class.java).apply {
                action = AppWidgetManager.ACTION_APPWIDGET_UPDATE
                putExtra(AppWidgetManager.EXTRA_APPWIDGET_IDS, ids)
            }
            context.sendBroadcast(intent)
        }

        fun saveActiveDatabase(context: Context, databaseName: String?) {
            val editor = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE).edit()
            if (databaseName.isNullOrEmpty()) {
                // Item 24: clear stored database name on sign-out so the widget
                // never displays another account's tasks.
                editor.remove(KEY_DATABASE_NAME)
            } else {
                editor.putString(KEY_DATABASE_NAME, databaseName)
            }
            editor.apply()
        }

        private fun updateWidget(
            context: Context,
            appWidgetManager: AppWidgetManager,
            appWidgetId: Int
        ) {
            val (header, body) = loadSummary(context)
            val views = RemoteViews(context.packageName, R.layout.widget_keystone)
            views.setTextViewText(R.id.widget_header, header)
            views.setTextViewText(R.id.widget_body, body)

            val openIntent = Intent(context, MainActivity::class.java).apply {
                flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TASK
            }
            val pendingIntent = PendingIntent.getActivity(
                context,
                0,
                openIntent,
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
            )
            views.setOnClickPendingIntent(R.id.widget_root, pendingIntent)

            appWidgetManager.updateAppWidget(appWidgetId, views)
        }

        private fun loadSummary(context: Context): Pair<String, String> {
            val prefs = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
            // Item 24: when no account is active, show empty state instead of
            // falling back to another account's database file.
            val dbName = prefs.getString(KEY_DATABASE_NAME, null)
                ?: return "Keystone" to "Sign in to view your tasks"
            val file = findDatabaseFile(context, dbName)
                ?: return "Keystone" to "Open Keystone to load your tasks"

            // OPEN_READWRITE (not READONLY): the app database runs in WAL
            // mode, and a read-only open from another process can fail or
            // miss the latest -wal contents.
            var db: SQLiteDatabase? = null
            try {
                db = SQLiteDatabase.openDatabase(
                    file.absolutePath, null, SQLiteDatabase.OPEN_READWRITE
                )
                // Item 55: match app busy timeout to avoid empty fallback during writes.
                db.rawQuery("PRAGMA busy_timeout = 5000", null).use { it.moveToFirst() }

                var openCount = 0
                db.rawQuery(
                    "SELECT COUNT(*) FROM tasks WHERE is_deleted = 0 AND is_completed = 0",
                    null
                ).use { cursor ->
                    if (cursor.moveToFirst()) openCount = cursor.getInt(0)
                }

                val lines = mutableListOf<String>()
                db.rawQuery(
                    """
                    SELECT title, is_completed, due_date FROM tasks
                    WHERE is_deleted = 0
                    ORDER BY is_completed ASC, due_date IS NULL ASC, due_date ASC, updated_at DESC
                    LIMIT $MAX_TASKS_SHOWN
                    """.trimIndent(),
                    null
                ).use { cursor ->
                    while (cursor.moveToNext()) {
                        val done = cursor.getInt(1) == 1
                        val title = cursor.getString(0) ?: ""
                        val due = cursor.getString(2)
                        val dueLabel = if (due != null && due.length >= 10) {
                            " · ${due.substring(5, 10)}"
                        } else {
                            ""
                        }
                        val marker = if (done) "[x]" else "[ ]"
                        lines.add("$marker ${title.take(36)}$dueLabel")
                    }
                }

                val header = if (openCount > 0) "Keystone · $openCount open" else "Keystone"
                val body = if (lines.isEmpty()) "No active tasks" else lines.joinToString("\n")
                return header to body
            } catch (e: Exception) {
                return "Keystone" to "Open Keystone to load your tasks"
            } finally {
                db?.close()
            }
        }

        private fun findDatabaseFile(context: Context, dbName: String): File? {
            val appDir = context.filesDir.parentFile
            val candidates = listOf(
                context.getDatabasePath(dbName),
                File(appDir, "databases/$dbName"),
                File(appDir, "app_flutter/$dbName")
            )
            // Item 24: never guess or pick the newest DB file from another account.
            return candidates.firstOrNull { it.exists() }
        }
    }
}
