package com.noop.analytics

import java.util.Locale
import kotlin.math.abs

/** Display only. Convert units before rounding. Never feed this string back into the stored reading. */
object ReadingNumber {
    /** Swift twin `ReadingNumber.tenths`. Match Charge, including negative half steps. */
    fun tenths(value: Double): Long? {
        val magnitude = abs(value)
        val scaled = magnitude * 10
        if (!scaled.isFinite() || scaled >= Long.MAX_VALUE.toDouble()) return null
        val base = scaled.toLong()
        val fraction = scaled - base.toDouble()
        val roundUp = fraction > 0.5 || (fraction == 0.5 && magnitude >= scaled / 10)
        val n = base + if (roundUp) 1 else 0
        return if (value < 0) -n else n
    }

    /** Swift twin `ReadingNumber.oneDecimal`. Keep the caller's locale where specified. */
    fun oneDecimal(value: Double, signed: Boolean = false, locale: Locale? = null): String {
        val n = tenths(value) ?: return "—"
        if (locale != null) {
            return String.format(locale, if (signed) "%+.1f" else "%.1f", n.toDouble() / 10)
        }
        val prefix = if (n < 0) "-" else if (signed) "+" else ""
        return "$prefix${abs(n) / 10}.${abs(n) % 10}"
    }
}
