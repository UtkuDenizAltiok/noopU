package com.noop.widget

import android.content.Context
import com.noop.NoopApplication
import androidx.glance.appwidget.GlanceAppWidgetManager
import androidx.glance.appwidget.updateAll

/**
 * The handful of numbers the home-screen widget shows, persisted to SharedPreferences so the
 * widget can render after a process restart (Glance recomposes from disk, not from app memory).
 */
data class WidgetSnapshot(
    /** Today's recovery / Charge 0–100, null until NOOP has scored enough nights (honest-blank). */
    val recoveryPct: Int? = null,
    /** Today's Rest 0–100 (the sleep_performance composite), null until last night is scored (#516). */
    val restPct: Int? = null,
    /** Today's Effort 0–100 (the day's strain on the 0–100 scale), null until there's a HR window (#516). */
    val effortPct: Int? = null,
    /** Heart rate to show: the live sample when streaming, else the last-known reading carried over so a
     *  momentary quiet patch (5/MG HR-profile lull, a reconnect) doesn't blank the widget. Null only when
     *  there is no recent reading at all. See [HrDisplay]. */
    val heartRate: Int? = null,
    /** True when [heartRate] is a carried-over reading rather than a fresh live sample — the widget dims it. */
    val heartRateStale: Boolean = false,
    /** Strap battery 0–100, null until the strap reports it. */
    val batteryPct: Int? = null,
    val connected: Boolean = false,
    /** The last [HrTrace.WINDOW_SEC] of heart rate, one point per minute, for the trace widget (#1957).
     *  Maintained by the STORE rather than by producers: `save` folds each live sample in and `load`
     *  hands back the pruned series, so nothing that pushes a snapshot had to learn about it. Empty
     *  until a live sample lands, which is also what a fresh install and a quiet strap look like. */
    val hrSeries: List<HrPoint> = emptyList(),
    /** Today's hourly stress curve for the stress widget (#2040), earliest to latest.
     *
     *  Unlike [hrSeries] this is NOT folded by the store. It arrives complete from whichever producer
     *  scored the day, so a push either carries a whole day or says nothing about stress at all, and
     *  `save` leaves the stored curve alone in the second case. That matters because the background
     *  service pushes heart rate without ever scoring stress, and a naive write would blank the curve
     *  every time the strap reported a beat. */
    val stressSeries: List<StressPoint> = emptyList(),
    /** Local epoch-day [stressSeries] was scored for, or null when this push carries no curve.
     *
     *  The nullability is the write signal, and the value is the staleness one: `load` drops a curve
     *  from any day but today, so the widget cannot show yesterday's afternoon under today's date while
     *  waiting for the first scorable hour after midnight. */
    val stressDay: Long? = null,
    /** Wall-clock millis of the last push, so the widget can show honest staleness. */
    val updatedAtMs: Long = 0L,
    val scoreDay: String? = null,
    val heartSampleAtMs: Long = 0L,
    // A registry key in app-private storage. Never displayed or sent to the launcher.
    val source: String = "",
    val effortTenths21: Int? = null,
    val effortOn21: Boolean = false,
) {
    val effortMax: Int get() = if (effortOn21) 21 else 100
    val effortText: String? get() {
        if (!effortOn21) return effortPct?.takeIf { it in 0..100 }?.toString()
        val tenth = effortTenths21 ?: return null
        if (!WidgetScore.compatible(effortPct, tenth)) return null
        return "${tenth / 10}.${tenth % 10}"
    }
}

/**
 * Persists snapshots and tells Glance to recompose. Both producers funnel through [push]:
 * [com.noop.ble.WhoopConnectionService] (long-lived — the widget's heartbeat while the app UI is
 * closed) and [com.noop.ui.AppViewModel] (covers foreground use with the background service off).
 *
 * Throttled by [PushGate] (see its KDoc). CALLER CONTRACT (#82): collect with backpressure
 * (`conflate()` + `collect`), NEVER `collectLatest` — push suspends in Glance machinery longer than
 * the live-HR emission interval (~1/s), so collectLatest cancels every push mid-flight and the
 * widget starves on stale prefs forever while the strap streams.
 */
object WidgetSnapshotStore {
    private const val FILE = "noop_widget"
    private const val SOURCE = "source"
    private const val STRESS_SOURCE = "stressSource"
    private const val SCORE_DAY = "scoreDay"
    private const val LINK_AT = "linkAt"

    internal fun activeSource(app: NoopApplication): String =
        app.sourceCoordinator.activeDeviceId.value?.takeIf { it.isNotBlank() } ?: app.activeDeviceId

    private fun selected(context: Context): String =
        (context.applicationContext as? NoopApplication)?.let { activeSource(it) }.orEmpty()


    /** Prefs key for the encoded heart-rate trace (#1957). Its own key so an older build, or a wipe of
     *  the trace, leaves every scalar the other widgets read untouched. */
    private const val KEY_SERIES = "hrSeries"

    /** Prefs keys for the stress curve and the day it belongs to (#2040). Their own keys for the same
     *  reason the trace has one: an older build, or a day with nothing scored, must leave every scalar
     *  the other widgets read untouched. */
    private const val KEY_STRESS = "stressSeries"
    private const val KEY_STRESS_DAY = "stressDay"
    private const val SCORE_OWNER = "stressScoreOwner"
    private const val KEY_STRESS_SCORED_AT = "stressScoredAt"
    private const val KEY_STRESS_FINGERPRINT = "stressFingerprint"

    suspend fun push(context: Context, snap: WidgetSnapshot) {
        val app = context.applicationContext
        if (snap.source.isBlank() || snap.source != selected(app)) return
        // Cheap, non-suspending gate FIRST — at live-HR cadence (~1/s) almost every call ends here.
        if (!PushGate.admit(snap)) {
            WidgetTelemetry.notePushGated(snap.updatedAtMs)
            return
        }
        WidgetTelemetry.notePushAdmitted(snap.updatedAtMs)

        // The standard and compact widgets show when the visible data last changed.
        // Keep the pulse and link observation clocks independent of this label.
        val previousUpdatedAt = app.getSharedPreferences(FILE, Context.MODE_PRIVATE)
            .getLong("updatedAt", 0L)

        // Persist before anything suspending, and only THEN mark the gate (#82: marking before the
        // write let a cancelled push burn the refresh window — the widget starved on stale prefs).
        // Saving even with no widget placed means a widget added later renders fresh data instantly.
        synchronized(this) {
            if (snap.source != selected(app)) return
            save(app, snap)
            PushGate.markPushed(snap)
        }

        val standardIds = runCatching {
            GlanceAppWidgetManager(app).getGlanceIds(NoopGlanceWidget::class.java)
        }.getOrDefault(emptyList())
        val compactIds = runCatching {
            GlanceAppWidgetManager(app).getGlanceIds(NoopCompactGlanceWidget::class.java)
        }.getOrDefault(emptyList())
        val hrIds = runCatching {
            GlanceAppWidgetManager(app).getGlanceIds(HrGlanceWidget::class.java)
        }.getOrDefault(emptyList())
        val stressIds = runCatching {
            GlanceAppWidgetManager(app).getGlanceIds(StressGlanceWidget::class.java)
        }.getOrDefault(emptyList())
        if (standardIds.isEmpty() && compactIds.isEmpty() && hrIds.isEmpty() && stressIds.isEmpty()) {
            // Admitted, but there is nowhere for it to go. Recorded rather than returned silently: an
            // export taken with the widget removed is half of the comparison that answers whether it
            // costs anything, and counting this as a send would have made both halves look alike.
            WidgetTelemetry.notePushNoWidget()
            return
        }

        // Nothing the widgets DISPLAY changed, so there is nothing to send. Read back what they will
        // actually render rather than re-deriving it: `load` resolves staleness and prunes the trace,
        // and a guess at either would be the thing that drifts.
        val visible = runCatching { load(app) }.getOrNull()
        if (visible != null && !RenderedGate.changed(visible, WidgetTheme.isDark(app))) {
            // The stamp reads "Updated <time>", so it names when the data is FROM. A push that carried
            // nothing new must not advance it: doing so would tell the reader 14:47 while showing them
            // 14:32's reading. Putting it back also keeps what the prefs hold and what the widget shows
            // in agreement, so a recomposition for some unrelated reason — a launcher restart, a resize
            // — cannot surface a time this push declined to display.
            if (previousUpdatedAt in 1L..snap.updatedAtMs) {
                // A newer write might have arrived during the Glance lookups.
                synchronized(this) {
                    val prefs = app.getSharedPreferences(FILE, Context.MODE_PRIVATE)
                    if (prefs.getLong(LINK_AT, 0L) == snap.updatedAtMs &&
                        prefs.getString(SOURCE, null) == snap.source
                    ) prefs.edit().putLong("updatedAt", previousUpdatedAt).apply()
                }
            }
            WidgetTelemetry.notePushUnchanged()
            return
        }

        // Update only the providers that actually have a widget placed. The ids are already in hand, and
        // `updateAll` on a provider with none still crosses into GlanceAppWidgetManager to discover that
        // for itself. Someone running just the HR widget was paying for two of those on every push.
        if (standardIds.isNotEmpty()) runCatching { NoopGlanceWidget().updateAll(app) }
        if (compactIds.isNotEmpty()) runCatching { NoopCompactGlanceWidget().updateAll(app) }
        if (hrIds.isNotEmpty()) runCatching { HrGlanceWidget().updateAll(app) }
        if (stressIds.isNotEmpty()) runCatching { StressGlanceWidget().updateAll(app) }
    }

    /**
     * Whether a stress widget is actually on a home screen.
     *
     * Exposed so a producer can skip SCORING for a widget nobody has placed. [push] already declines to
     * send in that case, but by then the work is done, and stress is the one field whose production
     * costs a day of heart-rate rows rather than a field read.
     */
    suspend fun hasStressWidget(context: Context): Boolean = stressWidgetPlacement(context) ?: false

    /**
     * Whether a stress widget is placed, or NULL when that could not be determined (#2120).
     *
     * [hasStressWidget] collapses the failure into `false`, which is right for a caller deciding whether
     * to do work: no answer means do nothing. It is wrong for a caller deciding when to try AGAIN, because
     * "no widget is placed" and "the widget host did not answer" want opposite things. The first is a
     * settled no; the second is a transient miss that left a placed widget blank, and the wearer sees it
     * until something else fills it.
     *
     * Crossing into GlanceAppWidgetManager is what can fail here, which is exactly the crossing the
     * caller's early stamp exists to keep off a hot collector, so the two decisions are entangled and
     * the uncertainty has to survive the call to be acted on.
     */
    suspend fun stressWidgetPlacement(context: Context): Boolean? = runCatching {
        GlanceAppWidgetManager(context.applicationContext)
            .getGlanceIds(StressGlanceWidget::class.java).isNotEmpty()
    }.getOrNull()

    /**
     * When stress was last scored for the widget, by EITHER path (#2185).
     *
     * The BLE service and the periodic worker both rescore on the same fifteen minutes, and neither can
     * see the other's clock: the service keeps its stamp in a field, which dies with the process and is
     * invisible to a worker anyway. Left alone, an install with background connection on would pay two
     * full passes every quarter hour, each reading a day of heart-rate rows, for one curve. Sharing the
     * stamp through the prefs both already write makes them cooperate rather than race.
     *
     * Zero means "never scored in this install", which is far enough in the past to admit any caller.
     */
    fun lastStressScoredAtMs(context: Context, source: String): Long {
        val prefs = context.applicationContext.getSharedPreferences(FILE, Context.MODE_PRIVATE)
        return if (prefs.getString(SCORE_OWNER, null) == source) prefs.getLong(KEY_STRESS_SCORED_AT, 0L) else 0L
    }

    /**
     * The heart-rate fingerprint the last scoring pass saw, as text (#2185).
     *
     * [StressWidgetProducer] already refuses to re-read a day whose heart rate has not moved, but its
     * memo is a process field. A worker woken fifteen minutes after the app was killed starts with an
     * empty one and pays the full pass to rebuild a curve identical to the one on screen. That is the
     * COMMON case for the user this exists for: background connection off means no new rows arrive at
     * all between wakes, so every pass would be pure waste. Persisting the fingerprint gives the memo
     * something to survive on, at the cost of two indexed queries.
     *
     * Empty means "no idea", which admits the pass rather than skipping it.
     */
    fun lastStressFingerprint(context: Context, source: String): String {
        val prefs = context.applicationContext.getSharedPreferences(FILE, Context.MODE_PRIVATE)
        // The fingerprint already begins with the active ID. Only trust it if
        // that source still owns the saved curve (including an A-B-A switch).
        return if (source == prefs.getString(STRESS_SOURCE, null) && prefs.contains(KEY_STRESS)) {
            prefs.getString(KEY_STRESS_FINGERPRINT, "").orEmpty()
        } else ""
    }

    /** Record a scoring attempt's stamp for [lastStressScoredAtMs]. */
    fun noteStressScored(context: Context, atMs: Long, source: String) {
        if (source != selected(context)) return
        context.applicationContext.getSharedPreferences(FILE, Context.MODE_PRIVATE)
            .edit().putString(SCORE_OWNER, source).putLong(KEY_STRESS_SCORED_AT, atMs).apply()
    }

    /**
     * Write ONLY the stress fields, and refresh only the stress widget (#2185).
     *
     * [save] writes `recovery`, `rest`, `effort`, `battery` and `connected` unconditionally, because
     * every caller of it so far has been a push that knew all of them. A periodic rescore knows none:
     * it reads banked heart-rate rows and produces a curve, with no live link and therefore no battery,
     * no bpm and no connection state. Handing that through [push] would blank the other three widgets
     * every quarter of an hour, so the curve gets its own write instead of a fuller one being faked.
     *
     * `updatedAt` is deliberately untouched. That stamp is what the 2x2, compact and HR widgets render
     * as "Updated <time>" or "last seen", and it names when the READING is from; the stress widget does
     * not display it, so advancing it here would move a timestamp on three widgets whose data this call
     * did not refresh.
     */
    suspend fun pushStressOnly(
        context: Context, series: List<StressPoint>, epochDay: Long, source: String,
        atMs: Long, fingerprint: String?,
    ) {
        val app = context.applicationContext
        synchronized(this) {
            if (source != selected(app)) return
            // A restart must never see the new identity beside an older curve.
            app.getSharedPreferences(FILE, Context.MODE_PRIVATE).edit()
                .putString(KEY_STRESS, StressTrace.encode(series))
                .putLong(KEY_STRESS_DAY, epochDay)
                .putString(STRESS_SOURCE, source)
                .putString(SCORE_OWNER, source)
                .putLong(KEY_STRESS_SCORED_AT, atMs)
                .putString(KEY_STRESS_FINGERPRINT, fingerprint)
                .apply()
        }
        val ids = runCatching {
            GlanceAppWidgetManager(app).getGlanceIds(StressGlanceWidget::class.java)
        }.getOrDefault(emptyList())
        if (ids.isNotEmpty()) runCatching { StressGlanceWidget().updateAll(app) }
    }

    private fun save(context: Context, snap: WidgetSnapshot) {
        val prefs = context.getSharedPreferences(FILE, Context.MODE_PRIVATE)
        val sameSource = prefs.getString(SOURCE, null) == snap.source
        val e = prefs.edit()
            .putString(SOURCE, snap.source)
            .putString(SCORE_DAY, snap.scoreDay)
            .putLong(LINK_AT, snap.updatedAtMs)
            .putInt("recovery", snap.recoveryPct ?: -1)
            .putInt("rest", snap.restPct ?: -1)
            .putInt("effort", snap.effortPct ?: -1)
            .putInt("effortTenths21", snap.effortTenths21 ?: -1)
            .putInt("battery", snap.batteryPct ?: -1)
            .putBoolean("connected", snap.connected)
            .putLong("updatedAt", snap.updatedAtMs)
        // A push describes an observation. Never count the push itself as another heart beat.
        val previousAt = if (sameSource) prefs.getLong("hrAt", 0L) else 0L
        val keep = previousAt in 1L..snap.updatedAtMs
        if (!keep) e.remove("hr").remove("hrAt").remove(KEY_SERIES)
        val at = snap.heartSampleAtMs
        val bpm = snap.heartRate
        val observed = bpm != null && bpm in 30..220 && at in 1L..snap.updatedAtMs
        e.putBoolean("hrLive", observed && snap.connected)
        if (bpm != null && observed && (!keep || at > previousAt)) {
            e.putInt("hr", bpm).putLong("hrAt", at)
            val prior = if (keep) HrTrace.decode(prefs.getString(KEY_SERIES, null)) else emptyList()
            val folded = HrTrace.append(prior, ts = at / 1000L, bpm = bpm, nowSec = snap.updatedAtMs / 1000L)
            e.putString(KEY_SERIES, HrTrace.encode(folded))
        }
        // Only a scorer owns this curve. A pulse-only write leaves it alone.
        if (snap.stressDay != null) {
            val encoded = StressTrace.encode(snap.stressSeries)
            if (prefs.getString(STRESS_SOURCE, null) != snap.source ||
                prefs.getLong(KEY_STRESS_DAY, Long.MIN_VALUE) != snap.stressDay ||
                prefs.getString(KEY_STRESS, null) != encoded
            ) e.remove(KEY_STRESS_FINGERPRINT)
            e.putString(KEY_STRESS, encoded)
                .putLong(KEY_STRESS_DAY, snap.stressDay)
                .putString(STRESS_SOURCE, snap.source)
        }
        e.apply()
    }

    fun load(context: Context): WidgetSnapshot {
        val app = context.applicationContext
        val source = selected(app)
        if (source.isBlank()) return WidgetSnapshot()
        // One atomic preferences view for every value, including the two source tags.
        val p = app.getSharedPreferences(FILE, Context.MODE_PRIVATE).all
        val use21 = com.noop.ui.UnitPrefs.effortScale(app) == com.noop.ui.EffortScale.WHOOP
        return visible(p, source, System.currentTimeMillis(), effortOn21 = use21)
    }

    /** A setting change only redraws the two readers. It cannot refresh the stored observation clocks. */
    suspend fun refreshScoreWidgets(context: Context) {
        val app = context.applicationContext
        runCatching { NoopGlanceWidget().updateAll(app) }
        runCatching { NoopCompactGlanceWidget().updateAll(app) }
    }

    internal fun visible(
        p: Map<String, *>,
        source: String,
        now: Long,
        zone: java.time.ZoneId = java.time.ZoneId.systemDefault(),
        effortOn21: Boolean = false,
    ): WidgetSnapshot {
        if (source.isBlank()) return WidgetSnapshot()
        val clock = WidgetReadings(now, zone)
        val owned = source == p[SOURCE]
        val updated = (p["updatedAt"] as? Long)?.takeIf { owned && it in 1L..now } ?: 0L
        val linkAt = (p[LINK_AT] as? Long)?.takeIf { owned && it in 1L..now } ?: 0L
        val day = (p[SCORE_DAY] as? String)?.takeIf { clock.acceptsScore(it, linkAt) }
        val at = (p["hrAt"] as? Long)?.takeIf { it in 1L..linkAt } ?: 0L
        val (hr, stale) = HrDisplay.resolve(
            lastHr = p["hr"] as? Int, lastHrAtMs = at, live = p["hrLive"] == true, nowMs = now,
        )
        val stressDay = (p[KEY_STRESS_DAY] as? Long)?.takeIf { source == p[STRESS_SOURCE] }
            ?.let { clock.stressDay(it) }
        val points = if (stressDay != null) StressTrace.decode(p[KEY_STRESS] as? String) else emptyList()
        val whole = (p["effort"] as? Int)?.takeIf { day != null && it in 0..100 }
        val tenth = (p["effortTenths21"] as? Int)?.takeIf { effortOn21 && WidgetScore.compatible(whole, it) }
        return WidgetSnapshot(
            source = source,
            scoreDay = day,
            recoveryPct = (p["recovery"] as? Int)?.takeIf { day != null && it in 0..100 },
            restPct = (p["rest"] as? Int)?.takeIf { day != null && it in 0..100 },
            effortPct = whole,
            effortTenths21 = tenth,
            effortOn21 = effortOn21,
            heartRate = hr,
            heartRateStale = stale,
            heartSampleAtMs = at,
            batteryPct = (p["battery"] as? Int)?.takeIf { linkAt > 0 && it in 0..100 },
            connected = clock.acceptsLink(linkAt) && p["connected"] == true,
            hrSeries = if (at == 0L) emptyList() else HrTrace.prune(
                HrTrace.decode(p[KEY_SERIES] as? String), nowSec = now / 1000L,
            ),
            stressSeries = clock.stressPoints(points, stressDay),
            stressDay = stressDay,
            updatedAtMs = updated,
        )
    }
}

/**
 * Decides what live-HR the widget shows, extracted pure so it's unit-testable (WidgetHrDisplayTest).
 * The last reading is carried over so a brief quiet patch — the 5/MG HR-profile lull at rest, or a
 * reconnect that clears biometrics — doesn't blank the heart. It is DIMMED once it's a carry-over rather
 * than a fresh live sample, and DROPPED entirely once it's too old to stand for the wearer.
 */
internal object HrDisplay {
    /** A reading counts as a fresh live sample only if the last live push was within this window; past it
     *  (e.g. the app was killed mid-stream and never flipped `live` off) it's shown dimmed, not as live. */
    const val LIVE_MS = 2 * 60_000L

    /** Beyond this age the reading is dropped (widget shows "-") — too stale to represent HR at all. */
    const val STALE_CAP_MS = 15 * 60_000L

    /** @return (bpm to show or null, stale) — stale = shown but NOT a fresh live sample, so the widget dims it. */
    fun resolve(lastHr: Int?, lastHrAtMs: Long, live: Boolean, nowMs: Long): Pair<Int?, Boolean> {
        if (lastHr == null || lastHr <= 0 || lastHrAtMs !in 1L..nowMs) return null to false
        val age = nowMs - lastHrAtMs
        if (age > STALE_CAP_MS) return null to false          // too old regardless of the `live` flag
        val fresh = live && age <= LIVE_MS                    // a live push AND recent — not a stale carry-over
        return lastHr to !fresh
    }
}

/** Compare the whole bounded visible history. A late gap fill can change the
 * middle of either line with the same length and last point. A write time alone
 * must not force a redraw. The HR widget renders sample time to the minute. */
internal object RenderedGate {
    private var last: Pair<WidgetSnapshot, Boolean>? = null

    @Synchronized
    fun changed(visible: WidgetSnapshot, dark: Boolean): Boolean {
        val key = visible.copy(
            updatedAtMs = 0L,
            heartSampleAtMs = visible.heartSampleAtMs / 60_000L * 60_000L,
        ) to dark
        if (last == key) return false
        last = key
        return true
    }

    @Synchronized
    fun resetForTest() { last = null }
}

/**
 * The push-throttle decision, extracted pure so it's unit-testable (PushGateTests). Meaningful
 * changes (recovery, battery 5%-bucket, connection, and HR presence — so the FIRST heart-rate
 * sample shows immediately, #82) admit straight away; an unchanged key re-admits once per
 * [HR_REFRESH_MS] so the displayed HR still ticks. Glance re-inflation is far heavier than a
 * notification post, hence the gate.
 */
internal object PushGate {
    private const val HR_REFRESH_MS = 60_000L

    private var lastKey: String? = null
    private var lastSource: String? = null
    private var lastPushAtMs = 0L
    private var lastCurve: Pair<Long, List<StressPoint>>? = null

    private fun keyOf(snap: WidgetSnapshot): String =
        // Pulse-only pushes have no say about the last scored curve.
        "${snap.source}|${snap.scoreDay}|${snap.recoveryPct}|${snap.restPct}|${snap.effortPct}|${snap.effortTenths21}|" +
            "${snap.batteryPct?.div(5)}|${snap.connected}|${snap.heartRate != null}"

    @Synchronized
    fun admit(snap: WidgetSnapshot): Boolean =
        keyOf(snap) != lastKey || snap.updatedAtMs < lastPushAtMs ||
            snap.updatedAtMs - lastPushAtMs >= HR_REFRESH_MS ||
            (snap.stressDay != null && (snap.stressDay != lastCurve?.first || snap.stressSeries != lastCurve?.second))

    @Synchronized
    fun markPushed(snap: WidgetSnapshot) {
        if (lastSource != snap.source) lastCurve = null
        lastSource = snap.source
        snap.stressDay?.let { lastCurve = it to snap.stressSeries }
        lastKey = keyOf(snap)
        lastPushAtMs = snap.updatedAtMs
    }

    @Synchronized
    fun resetForTest() {
        lastCurve = null
        lastKey = null
        lastSource = null
        lastPushAtMs = 0L
    }
}
