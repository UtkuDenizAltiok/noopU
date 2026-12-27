package com.noop.widget
import com.noop.ui.uiString

import android.content.Context
import androidx.compose.runtime.Composable
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.glance.GlanceId
import androidx.glance.GlanceModifier
import androidx.glance.action.actionStartActivity
import androidx.glance.action.clickable
import androidx.glance.appwidget.GlanceAppWidget
import androidx.glance.appwidget.cornerRadius
import androidx.glance.appwidget.provideContent
import androidx.glance.background
import androidx.glance.layout.Alignment
import androidx.glance.layout.Column
import androidx.glance.layout.Row
import androidx.glance.layout.Spacer
import androidx.glance.layout.fillMaxSize
import androidx.glance.layout.fillMaxWidth
import androidx.glance.layout.height
import androidx.glance.layout.padding
import androidx.glance.layout.width
import androidx.glance.semantics.contentDescription
import androidx.glance.semantics.semantics
import androidx.glance.text.FontWeight
import androidx.glance.text.Text
import androidx.glance.text.TextStyle
import androidx.glance.unit.ColorProvider
import com.noop.R
import com.noop.ui.MainActivity
import java.util.Date
import com.noop.analytics.ClockFormat
import com.noop.ui.ClockPrefs

/**
 * Home-screen widget: today's three top scores (Charge · Effort · Rest), with live HR
 * and strap battery at a glance (#516). Renders purely from the [WidgetSnapshotStore] SharedPreferences
 * snapshot — no BLE, no DB — so it costs nothing and survives process death. Tapping anywhere opens the
 * app. Each score is honest-null ("—") until NOOP has scored it; it never fabricates a number.
 */
class NoopGlanceWidget : GlanceAppWidget() {

    override suspend fun provideGlance(context: Context, id: GlanceId) {
        // A corrupt pref must degrade to the empty-state widget, not throw mid-provide.
        val snap = runCatching { WidgetSnapshotStore.load(context) }.getOrDefault(WidgetSnapshot())
        // Follow the app's Light/Dark/System theme (read straight from noop_prefs; the widget runs in a
        // separate process so it can't see the in-app snapshot state). System resolves off the device's
        // night-mode config. Any failure degrades to dark (the historical default).
        val dark = WidgetTheme.isDark(context)
        provideContent { WidgetContent(snap, dark) }
    }

    /** Defence-in-depth, NOT a crash fix: Glance 1.1.0's default already contains composition errors
     *  (it renders its built-in error layout; verified in bytecode while investigating #82 — which we
     *  could not reproduce). This override only swaps that generic layout for our own friendlier one.
     *  The widget heals on the next successful push. */
    override fun onCompositionError(
        context: Context,
        glanceId: GlanceId,
        appWidgetId: Int,
        throwable: Throwable,
    ) {
        runCatching {
            val rv = android.widget.RemoteViews(context.packageName, R.layout.noop_widget_error)
            android.appwidget.AppWidgetManager.getInstance(context).updateAppWidget(appWidgetId, rv)
        }
    }
}

@Composable
private fun WidgetContent(snap: WidgetSnapshot, dark: Boolean) {
    val ink = WidgetInk.select(dark)
    val surface = ink.surface
    val textPrimary = ink.primary
    val textSecondary = ink.secondary
    Column(
        modifier = GlanceModifier
            .fillMaxSize()
            .background(surface)
            .cornerRadius(16.dp)
            .clickable(actionStartActivity<MainActivity>())
            .padding(horizontal = 14.dp, vertical = 12.dp),
        horizontalAlignment = Alignment.CenterHorizontally,
        verticalAlignment = Alignment.CenterVertically,
    ) {
        // Keep Today's order. Each cell needs its own score on the selected day.
        Row(
            modifier = GlanceModifier.fillMaxWidth(),
            horizontalAlignment = Alignment.CenterHorizontally,
            verticalAlignment = Alignment.Bottom,
        ) {
            ScoreCell(
                label = uiString(R.string.l10n_noop_glance_widget_charge_49a8cb83),
                value = snap.recoveryPct?.toString(),
                color = ink.charge,
                textSecondary = textSecondary,
                modifier = GlanceModifier.defaultWeight(),
            )
            ScoreCell(
                label = uiString(R.string.l10n_noop_glance_widget_effort_660752e7),
                value = snap.effortText,
                max = snap.effortMax,
                color = ink.effort,
                textSecondary = textSecondary,
                modifier = GlanceModifier.defaultWeight(),
            )
            ScoreCell(
                label = uiString(R.string.l10n_noop_glance_widget_rest_cbaaa181),
                value = snap.restPct?.toString(),
                color = ink.rest,
                textSecondary = textSecondary,
                modifier = GlanceModifier.defaultWeight(),
            )
        }
        Spacer(modifier = GlanceModifier.height(8.dp))
        // The ♥ and ⚡ are characters inside the text, not labelled images, so TalkBack reads whatever
        // the glyph happens to be called - or skips it - and the metric arrives as a bare number with no
        // name and no unit. The compact widget is not the accessible counterexample it looks like: only
        // its battery IMAGE ever carried a contentDescription, and its heart-rate line is the same
        // unlabelled text as this one, fixed alongside it here. (#1799)
        //
        // Built here rather than inside the semantics lambda. uiString would resolve there too - it is a
        // plain function over the Application resources, not a composable - but #571 recorded that the
        // i18n audit cannot see copy assigned inside a semantics {} lambda, so a literal written there
        // would pass CI and ship English to every locale. Keeping the lookup outside puts it where the
        // audit can see it.
        val hrLabel = uiString(R.string.l10n_noop_glance_widget_heart_rate_410aa15c)
        val batteryLabel = uiString(R.string.l10n_noop_glance_widget_strap_battery_a6c7f09c)
        // The stale/live distinction is drawn ONLY by dimming the text below, which is a colour-only
        // channel: TalkBack, and anyone who cannot perceive the dim, was told a carried-over reading was
        // current. Marked on the LIVE side rather than the stale one, so a stale value simply carries no
        // claim instead of needing a word for it - and because "live" already exists in all seven
        // locales as the Today sync chip, so this adds no new copy to translate.
        val liveSuffix =
            if (snap.heartRateStale) "" else " " + uiString(R.string.l10n_today_screen_sync_chip_live_98aadb37)
        val hrDescription = snap.heartRate
            ?.let { "$hrLabel ${uiString(R.string.l10n_today_screen_value_bpm_8f3a90c3, it)}$liveSuffix" }
            ?: hrLabel
        val batteryDescription = snap.batteryPct
            ?.let { "$batteryLabel ${uiString(R.string.l10n_today_screen_pct_ee63e247, it)}" }
            ?: batteryLabel
        Row(verticalAlignment = Alignment.CenterVertically) {
            Text(
                text = snap.heartRate?.let { "♥ $it" } ?: "♥ - ",
                // Dim a carried-over reading so a stale HR can't masquerade as a live one.
                style = TextStyle(color = if (snap.heartRateStale) textSecondary else textPrimary, fontSize = 13.sp),
                modifier = GlanceModifier.semantics { contentDescription = hrDescription },
            )
            Spacer(modifier = GlanceModifier.width(10.dp))
            Text(
                text = snap.batteryPct?.let { "⚡ $it%" } ?: "⚡ - ",
                style = TextStyle(color = textPrimary, fontSize = 13.sp),
                modifier = GlanceModifier.semantics { contentDescription = batteryDescription },
            )
        }
        Spacer(modifier = GlanceModifier.height(2.dp))
        Text(
            text = when {
                snap.connected -> uiString(R.string.recording_chip_title_connected)
                snap.updatedAtMs > 0L ->
                    java.text.SimpleDateFormat(   // #1821: the reader's chosen clock
                        ClockFormat.hourMinutePattern(ClockPrefs.uses24Hour(androidx.glance.LocalContext.current)),
                        java.util.Locale.getDefault(),
                    ).format(Date(snap.updatedAtMs))
                else -> androidx.glance.LocalContext.current.getString(com.noop.R.string.widget_open_connect)
            },
            style = TextStyle(color = textSecondary, fontSize = 11.sp),
        )
    }
}

@Composable
private fun ScoreCell(
    label: String,
    value: String?,
    color: ColorProvider,
    textSecondary: ColorProvider,
    max: Int = 100,
    modifier: GlanceModifier = GlanceModifier,
) {
    val spoken = value?.let { uiString(R.string.widget_score_out_of, it, max) } ?: uiString(R.string.today_no_data)
    val scoreInk = if (value == null) textSecondary else color
    Column(
        modifier = modifier,
        horizontalAlignment = Alignment.CenterHorizontally,
    ) {
        Text(
            text = label,
            style = TextStyle(color = textSecondary, fontSize = 10.sp, fontWeight = FontWeight.Medium),
        )
        Text(
            text = value ?: "—",
            modifier = GlanceModifier.semantics { contentDescription = spoken },
            style = TextStyle(color = scoreInk, fontSize = 22.sp, fontWeight = FontWeight.Bold),
        )
    }
}
