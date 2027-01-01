package com.mostafaalshennawy.keystone

import android.content.Context

/**
 * Resolves the active widget appearance preference (`auto`, `oled`, `bone`) and
 * cosmetic `widget.accent` unlock flag across all 8 home-screen widgets.
 */
object KeystoneWidgetThemeResolver {
    private const val KEY_THEME = "widgetTheme"
    private const val KEY_ACCENT_UNLOCKED = "widgetAccentUnlocked"

    const val THEME_AUTO = "auto"
    const val THEME_OLED = "oled"
    const val THEME_BONE = "bone"

    fun savePreferences(context: Context, theme: String?, accentUnlocked: Boolean?) {
        val editor = context.getSharedPreferences(
            KeystoneWidgetDataLoader.PREFS_NAME,
            Context.MODE_PRIVATE
        ).edit()
        if (theme != null) editor.putString(KEY_THEME, theme)
        if (accentUnlocked != null) editor.putBoolean(KEY_ACCENT_UNLOCKED, accentUnlocked)
        editor.apply()
    }

    fun clearAccent(context: Context) {
        context.getSharedPreferences(
            KeystoneWidgetDataLoader.PREFS_NAME,
            Context.MODE_PRIVATE
        ).edit()
            .remove(KEY_ACCENT_UNLOCKED)
            .apply()
    }

    fun getTheme(context: Context): String {
        val prefs = context.getSharedPreferences(
            KeystoneWidgetDataLoader.PREFS_NAME,
            Context.MODE_PRIVATE
        )
        return prefs.getString(KEY_THEME, THEME_AUTO) ?: THEME_AUTO
    }

    fun isAccentUnlocked(context: Context): Boolean {
        val prefs = context.getSharedPreferences(
            KeystoneWidgetDataLoader.PREFS_NAME,
            Context.MODE_PRIVATE
        )
        return prefs.getBoolean(KEY_ACCENT_UNLOCKED, false)
    }

    fun effectiveDark(context: Context): Boolean = when (getTheme(context)) {
        THEME_OLED -> true
        THEME_BONE -> false
        else -> KeystoneWidgetDataLoader.isDarkMode(context)
    }
}
