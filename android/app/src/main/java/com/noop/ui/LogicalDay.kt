package com.noop.ui

import com.noop.analytics.Baselines
import com.noop.data.DailyMetric
import java.time.LocalDate
import java.time.LocalTime
import java.time.ZoneId
import java.time.ZonedDateTime

/**
 * The "logical day" key the dashboard treats as Today.
 *
 * A naive `LocalDate.now()` rolls the moment the clock passes midnight, so between 00:00 and the
 * morning the dashboard would look up a brand-new calendar day that has no banked row yet and blank
 * out — even though the user is still in the same wear/sleep cycle as the previous evening (#144).
 *
 * Select by the local wall clock, including in shorter and longer days. Elapsed hours
 * can move this boundary by the size of an offset change. The result is only used for
 * presentation. All stored rows keep their original dates.
 *
 * Pure + injectable so [LogicalDayTest] can pin the boundaries:
 *  - 23:59 → same calendar day (still the evening's logical day)
 *  - 01:00 → previous calendar day (the night still belongs to yesterday)
 *  - 04:01 → the new calendar day (a fresh logical day has begun)
 */
internal fun logicalDay(
    now: ZonedDateTime,
    rolloverHour: Int = LOGICAL_DAY_ROLLOVER_HOUR,
): LocalDate = if (now.hour >= rolloverHour) now.toLocalDate()
    else now.toLocalDate().atStartOfDay(now.zone).minusNanos(1).toLocalDate()

/** Match resolveTodayRow when a finished sleep has already been recorded before 04:00. */
internal fun readingDayKey(
    days: List<DailyMetric>,
    now: ZonedDateTime = ZonedDateTime.now(),
): String {
    val logical = logicalDay(now).toString()
    val local = now.toLocalDate().toString()
    return if (logical != local && days.lastOrNull { it.day == local && it.totalSleepMin != null } != null)
        local else logical
}

/** Convenience overload for the live call sites: the logical day for the current instant in [zone]. */
internal fun logicalDayNow(
    zone: ZoneId = ZoneId.systemDefault(),
    rolloverHour: Int = LOGICAL_DAY_ROLLOVER_HOUR,
): LocalDate = logicalDay(ZonedDateTime.now(zone), rolloverHour)

/** ISO `yyyy-MM-dd` key for the current logical day — matches how [DailyMetric.day] is stored. */
internal fun logicalDayKeyNow(
    zone: ZoneId = ZoneId.systemDefault(),
    rolloverHour: Int = LOGICAL_DAY_ROLLOVER_HOUR,
): String = logicalDayNow(zone, rolloverHour).toString()

/**
 * Start-of-logical-day as an epoch second in [zone] — the anchor for the Today HR-trend window so it
 * spans from the logical day's 00:00 (its real calendar midnight) rather than restarting at the new
 * calendar midnight while we're still showing yesterday's logical day in the small hours. (#144)
 */
internal fun logicalDayStartEpochSecond(
    now: ZonedDateTime,
    zone: ZoneId = now.zone,
    rolloverHour: Int = LOGICAL_DAY_ROLLOVER_HOUR,
): Long = logicalDay(now, rolloverHour).atStartOfDay(zone).toEpochSecond()

/**
 * Pure resolver behind the dashboard's "today" row (#304), extracted so the boundary is testable
 * without a live clock. Prefer the LOCAL-calendar-day row when it differs from the logical day AND has a
 * banked night (totalSleepMin != null) — the non-UTC pre-04:00 case, where the just-finished night is
 * banked under the new local calendar day while [logicalKey] still points at yesterday. Otherwise fall
 * back to the logical-day row, preserving the #144 anti-blank guard (never blank when a night isn't
 * banked yet). [localKey] == [logicalKey] (the common daytime case) collapses to the plain logical
 * lookup. Mirrors Swift Repository.resolveToday.
 */
internal fun resolveTodayRow(days: List<DailyMetric>, logicalKey: String, localKey: String): DailyMetric? {
    if (localKey != logicalKey) {
        days.lastOrNull { it.day == localKey && it.totalSleepMin != null }?.let { return it }
    }
    return days.lastOrNull { it.day == logicalKey }
}

/**
 * The freshest STRICTLY-PRIOR row that carries a real overnight VITAL (HRV / resting-HR / respiratory),
 * regardless of whether that night was recovery-scored. This is the carry-over the overnight-vitals
 * read-outs use, kept separate from [lastScoredRecoveryDay] (which is recovery-gated).
 *
 * HRV / resting-HR / respiratory exist independently of a recovery score: a post-update re-analysis can
 * null last night's recovery while PRESERVING its real avgHrv/restingHr. A recovery-gated whole-row carry
 * then skips that night and surfaces an OLDER scored day's numbers (or "No Data" if the older row lacks
 * the vital), which is wrong. Selecting the last row with ANY of the three vitals, bounded strictly before
 * [todayKey], keeps last night's OWN vitals in view. Pure + testable; days is oldest→newest. The
 * `it.day < todayKey` bound excludes the selected day and the future, so a stray future-dated row (a
 * bad strap clock) can never surface. Mirrors Swift Repository.lastVitalsDay.
 */
internal fun lastVitalsRow(days: List<DailyMetric>, todayKey: String): DailyMetric? =
    days.lastOrNull { (it.avgHrv != null || it.restingHr != null || it.respRateBpm != null) && it.day < todayKey }

/**
 * PER-FIELD twin of [lastVitalsRow] for SpO₂: the freshest strictly-prior row with a non-null [DailyMetric.spo2Pct].
 * [lastVitalsRow]'s predicate only checks HRV/resting-HR/respiratory, so it can select a row whose spo2Pct is
 * null (the on-device engine writes spo2Pct = null; only imported rows carry it) while an OLDER imported row
 * has a real reading. Resolving SpO₂ per field keeps the Blood Oxygen card honest instead of "No Data".
 * Same `it.day < todayKey` future-clock guard. Mirrors Swift `DailyMetric.lastSpo2Day` / `lastSkinTempDay`.
 */
internal fun lastSpo2Row(days: List<DailyMetric>, todayKey: String): DailyMetric? =
    days.lastOrNull { it.spo2Pct != null && it.day < todayKey }

/**
 * PER-FIELD twin of [lastVitalsRow] for HRV. [lastVitalsRow]'s predicate is an OR across HRV /
 * resting-HR / respiratory, so it can select a row that has respRateBpm and a NULL avgHrv while an older
 * row holds a real HRV — the card then reads null and prints "No Data" beside a tile showing a value
 * (#1842). Same `it.day < todayKey` future-clock guard as its siblings.
 */
internal fun lastHrvRow(days: List<DailyMetric>, todayKey: String): DailyMetric? =
    days.lastOrNull { it.avgHrv != null && it.day < todayKey }

/** PER-FIELD twin of [lastVitalsRow] for resting heart rate. See [lastHrvRow]. */
internal fun lastRestingHrRow(days: List<DailyMetric>, todayKey: String): DailyMetric? =
    days.lastOrNull { it.restingHr != null && it.day < todayKey }

/**
 * The freshest strictly-prior row carrying EITHER skin-temp number (#1844), so a surface can lead with
 * the absolute and fall back to the deviation from ONE night rather than mixing two.
 *
 * The OR here is deliberate and is NOT the #1842 defect. That bug read field X off a row selected on
 * (X or Y), so a row holding only Y blanked X. This selects a row for a value that is "whichever of the
 * two this night has", and the caller reads both fields off THAT row and lets
 * [com.noop.analytics.SkinTempDisplay.leadReading] pick — so the chosen row always supplies the number
 * shown, and the absolute and its deviation note always describe the same night.
 *
 * [lastSkinTempRow] stays as-is for the deviation-only surfaces. Twin of the Swift
 * `DailyMetric.lastSkinTempReadingDay`.
 */
internal fun lastSkinTempReadingRow(days: List<DailyMetric>, todayKey: String): DailyMetric? =
    days.lastOrNull { (it.skinTempC != null || it.skinTempDevC != null) && it.day < todayKey }

/** PER-FIELD twin of [lastVitalsRow] for skin temperature deviation. See [lastSpo2Row]. */
internal fun lastSkinTempRow(days: List<DailyMetric>, todayKey: String): DailyMetric? =
    days.lastOrNull { it.skinTempDevC != null && it.day < todayKey }

/** PER-FIELD twin of [lastVitalsRow] for respiratory rate. [lastVitalsRow]'s predicate is satisfied by a
 *  row that has HRV/resting-HR but a null respRateBpm — respiratory needs a longer clean sleep R-R segment
 *  than HRV, so a night can carry HRV yet no breaths/min, leaving the Respiratory card "No Data" while an
 *  older row holds a real reading. Resolving it per field keeps the card honest. See [lastSpo2Row]. */
internal fun lastRespRow(days: List<DailyMetric>, todayKey: String): DailyMetric? {
    // STALENESS-BOUNDED, unlike lastSpo2Row/lastSkinTempRow. SpO₂/skin-temp are sparse/imported, so
    // last-known-of-any-age is the expected reading. Respiratory is NIGHTLY, so a weeks-old value shown as
    // the current card number is the "Respiratory 15.6 a fortnight later, no date beside it" bug
    // Baselines.vitalCarryDays exists to prevent (see freshestCarried). Carry only within that window;
    // past it the card honestly shows "No Data" (respiratory has genuinely stopped, not just hiccuped).
    val newest = days.lastOrNull { it.respRateBpm != null && it.day < todayKey } ?: return null
    return if (newest.day >= Baselines.cutoffKey(todayKey)) newest else null
}

/** 04:00 local — the hour the logical day rolls. Between midnight and this hour, Today stays put. */
internal const val LOGICAL_DAY_ROLLOVER_HOUR: Int = 4

/** Exposed for symmetry / call-site readability (start of the rollover window). */
internal val LOGICAL_DAY_ROLLOVER_TIME: LocalTime = LocalTime.of(LOGICAL_DAY_ROLLOVER_HOUR, 0)

/** The stored current row can lag a rollover. Apply the same calendar rule to both sources. */
internal fun dashboardDay(days: List<DailyMetric>, stored: DailyMetric?, logical: String, local: String): DailyMetric? =
    resolveTodayRow(days, logical, local) ?: resolveTodayRow(listOfNotNull(stored), logical, local)

/** Twin of MorningReadout.chargeForAdvice. A carried score is display-only. */
internal fun chargeForAdvice(row: DailyMetric?, selected: String, isToday: Boolean, pending: Boolean): Double? {
    if (!isToday || pending || row?.day != selected) return null
    return row.recovery?.takeIf { it in 0.0..100.0 }
}
