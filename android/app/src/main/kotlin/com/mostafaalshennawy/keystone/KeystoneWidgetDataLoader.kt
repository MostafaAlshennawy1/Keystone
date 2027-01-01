package com.mostafaalshennawy.keystone

import android.content.Context
import android.content.res.Configuration
import android.database.sqlite.SQLiteDatabase
import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.Paint
import android.graphics.RectF
import java.io.File
import java.text.SimpleDateFormat
import java.util.Calendar
import java.util.Date
import java.util.Locale
import java.util.TimeZone
import java.util.concurrent.ExecutorService
import java.util.concurrent.Executors

data class WidgetTaskRow(
    val id: String,
    val title: String,
    val priority: Int,
    val dueLabel: String,
    val isOverdue: Boolean
)

data class WidgetPlanSlot(
    val id: String,
    val slotIndex: Int,
    val taskId: String?,
    val title: String,
    val isDone: Boolean,
    val isCarried: Boolean
)

data class WidgetDayStatus(
    val label: String,
    val worked: Boolean,
    val froze: Boolean
)

data class WidgetSnapshot(
    val openTasksCount: Int,
    val tasks: List<WidgetTaskRow>,
    val planSlots: List<WidgetPlanSlot>,
    val todayFocusMinutes: Int,
    val currentStreak: Int,
    val keystoneRating: Int,
    val tierName: String,
    val last7Days: List<WidgetDayStatus>,
    val activeFocusPlannedMinutes: Int?,
    val activeFocusPaused: Boolean
)

sealed class WidgetLoadResult {
    object SignedOut : WidgetLoadResult()
    object MissingDatabase : WidgetLoadResult()
    object NewerSchema : WidgetLoadResult()
    data class TransientError(val message: String) : WidgetLoadResult()
    data class Ready(val snapshot: WidgetSnapshot) : WidgetLoadResult()
}

/**
 * Shared read-only-safe SQLite snapshot loader for all Keystone home widgets.
 * Runs off the main thread via [executor] and refuses to open databases created
 * by a newer app schema version (> [SUPPORTED_SCHEMA_VERSION]).
 */
object KeystoneWidgetDataLoader {
    const val SUPPORTED_SCHEMA_VERSION = 6
    const val PREFS_NAME = "keystone_widget"
    const val KEY_DATABASE_NAME = "databaseName"
    const val DAILY_GOAL_MINUTES = 50
    private const val MAX_TASKS_SHOWN = 5

    val executor: ExecutorService = Executors.newSingleThreadExecutor()

    fun findDatabaseFile(context: Context, dbName: String): File? {
        val appDir = context.filesDir.parentFile
        val candidates = listOf(
            context.getDatabasePath(dbName),
            File(appDir, "databases/$dbName"),
            File(appDir, "app_flutter/$dbName")
        )
        return candidates.firstOrNull { it.exists() }
    }

    fun getActiveDatabaseName(context: Context): String? {
        val prefs = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
        val name = prefs.getString(KEY_DATABASE_NAME, null)
        return if (name.isNullOrEmpty()) null else name
    }

    fun openSafeDatabase(context: Context, readOnlyIntent: Boolean): Pair<SQLiteDatabase?, WidgetLoadResult?> {
        val dbName = getActiveDatabaseName(context) ?: return null to WidgetLoadResult.SignedOut
        val file = findDatabaseFile(context, dbName) ?: return null to WidgetLoadResult.MissingDatabase
        return try {
            val flags = if (readOnlyIntent) SQLiteDatabase.OPEN_READWRITE else SQLiteDatabase.OPEN_READWRITE
            val db = SQLiteDatabase.openDatabase(file.absolutePath, null, flags)
            db.rawQuery("PRAGMA busy_timeout = 3000", null).use { it.moveToFirst() }
            var version = 0
            db.rawQuery("PRAGMA user_version", null).use { c ->
                if (c.moveToFirst()) version = c.getInt(0)
            }
            if (version > SUPPORTED_SCHEMA_VERSION) {
                db.close()
                return null to WidgetLoadResult.NewerSchema
            }
            db to null
        } catch (e: Exception) {
            null to WidgetLoadResult.TransientError(e.message ?: "locked")
        }
    }

    fun loadSnapshot(context: Context): WidgetLoadResult {
        val (db, error) = openSafeDatabase(context, readOnlyIntent = true)
        if (error != null || db == null) return error ?: WidgetLoadResult.MissingDatabase

        try {
            val todayCal = Calendar.getInstance()
            val todayKey = formatLocalDay(todayCal.time)

            // 1. Open tasks (exclude completed and deleted).
            var openCount = 0
            db.rawQuery(
                "SELECT COUNT(*) FROM tasks WHERE is_deleted = 0 AND is_completed = 0",
                null
            ).use { c ->
                if (c.moveToFirst()) openCount = c.getInt(0)
            }

            val tasks = mutableListOf<WidgetTaskRow>()
            db.rawQuery(
                """
                SELECT id, title, priority, due_date FROM tasks
                WHERE is_deleted = 0 AND is_completed = 0
                ORDER BY priority DESC, due_date IS NULL ASC, due_date ASC, updated_at DESC
                LIMIT $MAX_TASKS_SHOWN
                """.trimIndent(),
                null
            ).use { c ->
                while (c.moveToNext()) {
                    val id = c.getString(0) ?: continue
                    val title = c.getString(1) ?: ""
                    val priority = c.getInt(2)
                    val dueRaw = c.getString(3)
                    val (dueLabel, isOverdue) = formatLocalDue(dueRaw, todayKey)
                    tasks.add(WidgetTaskRow(id, title, priority, dueLabel, isOverdue))
                }
            }

            // 2. Today's Big 3 daily plan slots.
            val planSlots = mutableListOf<WidgetPlanSlot>()
            try {
                db.rawQuery(
                    """
                    SELECT id, slot_index, task_id, title, is_done, carried_from FROM daily_plan
                    WHERE day = ? AND is_deleted = 0
                    ORDER BY slot_index ASC
                    LIMIT 3
                    """.trimIndent(),
                    arrayOf(todayKey)
                ).use { c ->
                    while (c.moveToNext()) {
                        val id = c.getString(0) ?: continue
                        val slotIndex = c.getInt(1)
                        val taskId = if (c.isNull(2)) null else c.getString(2)
                        val title = c.getString(3) ?: ""
                        val isDone = c.getInt(4) == 1
                        val carried = !c.isNull(5) && c.getString(5).isNotEmpty()
                        planSlots.add(WidgetPlanSlot(id, slotIndex, taskId, title, isDone, carried))
                    }
                }
            } catch (_: Exception) {
                // Table may not exist on legacy v3 DBs.
            }

            // 3. Stats: streak, Keystone Rating (skip zeroed days), last 7 days.
            var todayFocus = 0
            var streak = 0
            var keystoneRating = 800
            val statsByDay = mutableMapOf<String, Triple<Int, Boolean, Boolean>>() // rating, worked, froze
            try {
                db.rawQuery(
                    """
                    SELECT day, focus_minutes, rating, is_work_day, froze FROM daily_stats
                    ORDER BY day ASC
                    """.trimIndent(),
                    null
                ).use { c ->
                    val rows = mutableListOf<Pair<String, Triple<Int, Boolean, Boolean>>>()
                    while (c.moveToNext()) {
                        val day = c.getString(0) ?: continue
                        val fm = c.getInt(1)
                        val r = c.getInt(2)
                        val worked = c.getInt(3) == 1
                        val froze = c.getInt(4) == 1
                        if (day == todayKey) todayFocus = fm
                        if (r > 0) keystoneRating = r
                        val t = Triple(r, worked, froze)
                        statsByDay[day] = t
                        rows.add(day to t)
                    }
                    // Compute streak matching ProgressRules.
                    for (i in rows.size - 1 downTo 0) {
                        val (day, meta) = rows[i]
                        if (day > todayKey) continue
                        if (day == todayKey) {
                            if (meta.second) streak++
                            continue
                        }
                        if (meta.second) {
                            streak++
                        } else if (meta.third) {
                            continue
                        } else {
                            break
                        }
                    }
                }
            } catch (_: Exception) {}

            // 4. Last 7 local days consistency strip.
            val dayLabels = SimpleDateFormat("EEEEE", Locale.getDefault())
            val last7 = mutableListOf<WidgetDayStatus>()
            val iterCal = Calendar.getInstance()
            iterCal.add(Calendar.DAY_OF_YEAR, -6)
            for (i in 0 until 7) {
                val key = formatLocalDay(iterCal.time)
                val info = statsByDay[key]
                last7.add(
                    WidgetDayStatus(
                        label = dayLabels.format(iterCal.time).uppercase(Locale.getDefault()),
                        worked = info?.second ?: false,
                        froze = info?.third ?: false
                    )
                )
                iterCal.add(Calendar.DAY_OF_YEAR, 1)
            }

            // 5. Local active focus block (status-only read; never writes or ticks).
            var activePlanned: Int? = null
            var activePaused = false
            try {
                db.rawQuery(
                    """
                    SELECT planned_minutes, paused_at FROM focus_sessions
                    WHERE status = 'running' AND is_deleted = 0
                    ORDER BY started_at DESC
                    LIMIT 1
                    """.trimIndent(),
                    null
                ).use { c ->
                    if (c.moveToFirst()) {
                        activePlanned = c.getInt(0)
                        activePaused = !c.isNull(1) && c.getString(1).isNotEmpty()
                    }
                }
            } catch (_: Exception) {}

            return WidgetLoadResult.Ready(
                WidgetSnapshot(
                    openTasksCount = openCount,
                    tasks = tasks,
                    planSlots = planSlots,
                    todayFocusMinutes = todayFocus,
                    currentStreak = streak,
                    keystoneRating = keystoneRating,
                    tierName = tierForRating(keystoneRating),
                    last7Days = last7,
                    activeFocusPlannedMinutes = activePlanned,
                    activeFocusPaused = activePaused
                )
            )
        } catch (e: Exception) {
            return WidgetLoadResult.TransientError(e.message ?: "read_error")
        } finally {
            db.close()
        }
    }

    fun isDarkMode(context: Context): Boolean {
        val mode = context.resources.configuration.uiMode and Configuration.UI_MODE_NIGHT_MASK
        return mode == Configuration.UI_MODE_NIGHT_YES
    }

    fun drawGoalRingBitmap(context: Context, minutes: Int, sizePx: Int = 168): Bitmap {
        val bitmap = Bitmap.createBitmap(sizePx, sizePx, Bitmap.Config.ARGB_8888)
        val canvas = Canvas(bitmap)
        val dark = isDarkMode(context)

        val strokeWidth = sizePx * 0.11f
        val pad = strokeWidth / 2f + 4f
        val rect = RectF(pad, pad, sizePx - pad, sizePx - pad)

        val trackPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            style = Paint.Style.STROKE
            this.strokeWidth = strokeWidth
            color = if (dark) 0xFF26262A.toInt() else 0xFFE5E0D6.toInt()
        }
        canvas.drawOval(rect, trackPaint)

        val fraction = (minutes.toFloat() / DAILY_GOAL_MINUTES.toFloat()).coerceIn(0f, 1f)
        if (fraction > 0f) {
            val arcPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
                style = Paint.Style.STROKE
                this.strokeWidth = strokeWidth
                strokeCap = Paint.Cap.ROUND
                color = if (fraction >= 1f) {
                    if (dark) 0xFF6EE7B7.toInt() else 0xFF15803D.toInt()
                } else {
                    if (dark) 0xFFF2EFE9.toInt() else 0xFF171614.toInt()
                }
            }
            canvas.drawArc(rect, -90f, fraction * 360f, false, arcPaint)
        }

        val textPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
            color = if (dark) 0xFFF2EFE9.toInt() else 0xFF171614.toInt()
            textSize = sizePx * 0.24f
            textAlign = Paint.Align.CENTER
            isFakeBoldText = true
        }
        val textY = sizePx / 2f - (textPaint.descent() + textPaint.ascent()) / 2f
        canvas.drawText("${minutes}m", sizePx / 2f, textY, textPaint)
        return bitmap
    }

    fun tierForRating(rating: Int): String = when {
        rating >= 1400 -> "Grandmaster"
        rating >= 1300 -> "Master"
        rating >= 1200 -> "Cand. Master"
        rating >= 1100 -> "Expert"
        rating >= 1000 -> "Specialist"
        rating >= 900 -> "Pupil"
        else -> "Newbie"
    }

    fun formatLocalDay(date: Date): String {
        val fmt = SimpleDateFormat("yyyy-MM-dd", Locale.US)
        fmt.timeZone = TimeZone.getDefault()
        return fmt.format(date)
    }

    /** Formats a UTC ISO-8601 timestamp into a local short due label + overdue flag. */
    private fun formatLocalDue(raw: String?, todayKey: String): Pair<String, Boolean> {
        if (raw.isNullOrEmpty()) return "" to false
        val parsed = parseIsoUtc(raw) ?: return "" to false
        val dayKey = formatLocalDay(parsed)
        val isOverdue = dayKey < todayKey
        val label = if (dayKey == todayKey) {
            "Today"
        } else {
            val out = SimpleDateFormat("MMM d", Locale.getDefault())
            out.timeZone = TimeZone.getDefault()
            out.format(parsed)
        }
        return label to isOverdue
    }

    fun parseIsoUtc(raw: String): Date? {
        val patterns = listOf(
            "yyyy-MM-dd'T'HH:mm:ss.SSSSSS'Z'",
            "yyyy-MM-dd'T'HH:mm:ss.SSS'Z'",
            "yyyy-MM-dd'T'HH:mm:ss'Z'"
        )
        for (p in patterns) {
            try {
                val fmt = SimpleDateFormat(p, Locale.US)
                fmt.timeZone = TimeZone.getTimeZone("UTC")
                // Trim/pad fractional digits to avoid SimpleDateFormat ms overflow.
                val sanitized = if (p.contains("SSSSSS")) {
                    normalizeFraction(raw, 3)
                } else {
                    raw
                }
                val pat = if (p.contains("SSSSSS")) "yyyy-MM-dd'T'HH:mm:ss.SSS'Z'" else p
                val parser = SimpleDateFormat(pat, Locale.US)
                parser.timeZone = TimeZone.getTimeZone("UTC")
                return parser.parse(sanitized)
            } catch (_: Exception) {}
        }
        return null
    }

    private fun normalizeFraction(raw: String, digits: Int): String {
        val dot = raw.indexOf('.')
        val z = raw.indexOf('Z')
        if (dot == -1 || z == -1 || z <= dot) return raw
        val frac = raw.substring(dot + 1, z)
        val adjusted = frac.padEnd(digits, '0').take(digits)
        return raw.substring(0, dot + 1) + adjusted + raw.substring(z)
    }

    /** Formats current UTC time using fixed 6-digit microseconds (matches Dart normalizeUtcIso). */
    fun nowUtcMicrosIso(): String {
        val nowMs = System.currentTimeMillis()
        val fmt = SimpleDateFormat("yyyy-MM-dd'T'HH:mm:ss.SSS", Locale.US)
        fmt.timeZone = TimeZone.getTimeZone("UTC")
        return "${fmt.format(Date(nowMs))}000Z"
    }
}
