package com.noop.widget

import android.content.Context
import android.content.res.Configuration
import androidx.compose.ui.graphics.Color
import androidx.glance.unit.ColorProvider

/**
 * Whether a widget should draw dark, resolved the way every widget in this package resolves it.
 *
 * This lived as four byte-identical copies, one per widget. It is extracted because a FIFTH reader
 * arrived that must not disagree with them: [RenderedGate] decides whether a push is worth sending, and
 * the appearance is an input the widgets read at composition rather than one the snapshot carries. A
 * gate that resolved the theme even slightly differently would decline a push the widgets needed, and
 * the widget would sit in the wrong colours until something unrelated moved.
 *
 * The in-app override wins; "system" falls back to the configuration's night mode. Defaults to dark on
 * any failure, matching what the four copies did.
 */
internal object WidgetTheme {

    fun isDark(context: Context): Boolean = runCatching {
        when (context.getSharedPreferences("noop_prefs", Context.MODE_PRIVATE)
            .getString("theme.appearance", "system")) {
            "light" -> false
            "dark" -> true
            else -> (context.resources.configuration.uiMode and
                Configuration.UI_MODE_NIGHT_MASK) == Configuration.UI_MODE_NIGHT_YES
        }
    }.getOrDefault(true)
}

/** Glance runs outside the app's palette. Keep readable, stable domain colors on both surfaces. */
internal class WidgetInk private constructor(dark: Boolean) {
    companion object {
        private val day = WidgetInk(false)
        private val night = WidgetInk(true)
        fun select(dark: Boolean) = if (dark) night else day
    }

    val surface = ColorProvider(if (dark) Color(0xFF0A1322) else Color(0xFFF4F1EA))
    val primary = ColorProvider(if (dark) Color(0xFFF4F6F8) else Color(0xFF1A2230))
    val secondary = ColorProvider(if (dark) Color(0xFFA1ABBB) else Color(0xFF545C69))
    val charge = ColorProvider(if (dark) Color(0xFF69DDB8) else Color(0xFF11684F))
    val effort = ColorProvider(if (dark) Color(0xFF7EB9F3) else Color(0xFF245D94))
    val rest = ColorProvider(if (dark) Color(0xFFA2B8CD) else Color(0xFF475F76))
}
