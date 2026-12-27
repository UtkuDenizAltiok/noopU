package com.noop.ui

import android.content.Context
import android.content.SharedPreferences
import com.noop.data.HrSample
import java.util.Base64

/**
 * Durable persistence for an in-flight MANUALLY-STARTED workout that is NOT GPS-tracked (#529).
 *
 * The GPS path already survives the screen turning off because the route lives in the process-level
 * [com.noop.location.GpsSession] fed by the foreground service, and the ViewModel rebuilds the active
 * card from it on relaunch ([AppViewModel.rehydrateActiveGpsWorkout]). A non-GPS session, by contrast,
 * lived ONLY in the ViewModel's in-memory `_activeWorkout`, so if Android killed the process mid-session
 * the whole thing was lost — you could never End + save it.
 *
 * This is the lighter, non-GPS analogue of that durability: a tiny snapshot (start time, sport, and the
 * accumulated HR samples + running stats) is written to its own SharedPreferences file on start and on
 * every sample update, and read back on launch so an interrupted session can still be ended and saved.
 * Mirrors the [com.noop.alarm.SmartAlarmStore] SharedPreferences pattern (own prefs file, simple keys).
 *
 * On-device only; nothing leaves the phone. The encode/decode is factored into the pure
 * [ActiveWorkoutPersistence] so the round-trip is unit-testable without a Context.
 */
class ActiveWorkoutStore(private val prefs: SharedPreferences) {

    /** Persist (overwrite) the active non-GPS workout snapshot. Cheap; called on start + each sample. */
    fun save(snapshot: ActiveWorkoutPersistence.Snapshot) {
        prefs.edit().putString(KEY_SNAPSHOT, ActiveWorkoutPersistence.encode(snapshot)).apply()
    }

    /** Read the persisted snapshot, or null if none is stored (or it was corrupt). */
    fun load(): ActiveWorkoutPersistence.Snapshot? =
        ActiveWorkoutPersistence.decode(prefs.getString(KEY_SNAPSHOT, null))

    /** Clear the snapshot — called the instant a session ends (saved or discarded). */
    fun clear() {
        prefs.edit().remove(KEY_SNAPSHOT).apply()
    }

    companion object {
        private const val PREFS = "noop_active_workout"
        private const val KEY_SNAPSHOT = "activeWorkout.snapshot"

        fun from(context: Context): ActiveWorkoutStore =
            ActiveWorkoutStore(context.getSharedPreferences(PREFS, Context.MODE_PRIVATE))
    }
}

/**
 * Pure (Context-free) codec for the durable non-GPS active-workout snapshot. Kept separate from the
 * SharedPreferences wrapper so the persist/rehydrate round-trip can be unit-tested on the JVM.
 *
 * The v2 snapshot stores a compact pulse stream in one preferences entry.
 * A v1 workout active at upgrade still resumes with its original fields.
 */
object ActiveWorkoutPersistence {

    /** The minimal durable shape of an in-flight non-GPS workout. Distinct from
     *  [AppViewModel.ActiveWorkout] (which also carries GPS-only fields) — this only persists the
     *  non-GPS state, and the ViewModel maps between the two. */
    data class Snapshot(
        val startMs: Long,
        val sportName: String,
        val deviceId: String,
        val samples: List<HrSample>,
        val avgHr: Int,
        val peakHr: Int,
        val liveStrain: Double,
        val pausedAtMs: Long? = null,
        val pausedDurationMs: Long = 0L,
    )

    /** Same pulse bytes as Swift. A count precedes consecutive one-second
     * values. Zero escapes to a full timestamp and bpm, both big endian. */
    internal fun packedPulses(samples: List<HrSample>): ByteArray {
        var bytes = ByteArray(samples.size + 14)
        var count = 0
        var offset = 4
        var last = 0L
        for (sample in samples) {
            if (sample.ts <= 0L || sample.bpm !in 1..300) continue
            if (bytes.size - offset < 11) bytes = bytes.copyOf(bytes.size * 2)
            if (last > 0L && sample.ts - 1 == last && sample.bpm < 255) {
                bytes[offset++] = sample.bpm.toByte()
            } else {
                bytes[offset++] = 0
                for (shift in 56 downTo 0 step 8) bytes[offset++] = (sample.ts ushr shift).toByte()
                bytes[offset++] = (sample.bpm ushr 8).toByte()
                bytes[offset++] = sample.bpm.toByte()
            }
            last = sample.ts
            count++
        }
        for (i in 0 until 4) bytes[i] = (count ushr (24 - 8 * i)).toByte()
        return bytes.copyOf(offset)
    }

    internal fun unpackedPulses(bytes: ByteArray, deviceId: String): List<HrSample>? {
        if (bytes.size < 4) return null
        var count = 0
        for (i in 0 until 4) count = (count shl 8) or (bytes[i].toInt() and 255)
        if (count !in 0..(bytes.size - 4)) return null
        val rows = ArrayList<HrSample>(count)
        var offset = 4
        var last = 0L
        while (offset < bytes.size) {
            val code = bytes[offset++].toInt() and 255
            val bpm: Int
            if (code == 0) {
                if (bytes.size - offset < 10) return null
                last = 0L
                repeat(8) { last = (last shl 8) or (bytes[offset++].toLong() and 255L) }
                bpm = ((bytes[offset++].toInt() and 255) shl 8) or (bytes[offset++].toInt() and 255)
                if (last <= 0L || bpm !in 1..300) return null
            } else {
                if (code >= 255 || last <= 0L || last == Long.MAX_VALUE) return null
                last++
                bpm = code
            }
            rows.add(HrSample(deviceId, last, bpm))
        }
        return rows.takeIf { it.size == count }
    }

    /** Encode a snapshot to the compact line format. */
    fun encode(s: Snapshot): String {
        val sb = StringBuilder()
        sb.append("v2").append(FIELD)
            .append(s.startMs).append(FIELD)
            .append(s.avgHr).append(FIELD)
            .append(s.peakHr).append(FIELD)
            .append(s.liveStrain).append(FIELD)
            .append(sanitize(s.sportName)).append(FIELD)
            .append(sanitize(s.deviceId)).append(FIELD)
            .append(s.pausedAtMs ?: 0L).append(FIELD)
            .append(s.pausedDurationMs)
        sb.append(LINE).append(Base64.getEncoder().encodeToString(packedPulses(s.samples)))
        return sb.toString()
    }

    /** Decode the line format back to a snapshot. Returns null for null/blank/malformed input so a
     *  corrupt write is treated as "no session" rather than reviving a broken card. */
    fun decode(raw: String?): Snapshot? {
        if (raw.isNullOrBlank()) return null
        val lines = raw.split(LINE)
        val header = lines.firstOrNull()?.split(FIELD) ?: return null
        // version | startMs | avgHr | peakHr | liveStrain | sportName | deviceId
        if (header.size < 7 || (header[0] != "v1" && header[0] != "v2")) return null
        val startMs = header[1].toLongOrNull() ?: return null
        if (startMs <= 0L) return null
        val avgHr = header[2].toIntOrNull() ?: return null
        val peakHr = header[3].toIntOrNull() ?: return null
        val liveStrain = header[4].toDoubleOrNull() ?: return null
        val sportName = header[5]
        val deviceId = header[6]
        if (deviceId.isBlank()) return null
        val samples = if (header[0] == "v2") {
            if (header.size != 9 || lines.size != 2) return null
            val bytes = try { Base64.getDecoder().decode(lines[1]) } catch (_: IllegalArgumentException) { return null }
            unpackedPulses(bytes, deviceId) ?: return null
        } else {
            val samples = ArrayList<HrSample>(lines.size - 1)
            for (i in 1 until lines.size) {
                val parts = lines[i].split(',')
                if (parts.size != 2) continue   // tolerate a torn final line — skip it, don't fail
                val ts = parts[0].toLongOrNull() ?: continue
                val bpm = parts[1].toIntOrNull() ?: continue
                // Bound-check untrusted persisted values: a plausible epoch-seconds ts and a real bpm only.
                if (ts <= 0L) continue
                if (bpm !in 1..300) continue
                samples.add(HrSample(deviceId = deviceId, ts = ts, bpm = bpm))
            }
            samples
        }
        return Snapshot(
            startMs = startMs,
            sportName = sportName,
            deviceId = deviceId,
            samples = samples,
            avgHr = avgHr.coerceAtLeast(0),
            peakHr = peakHr.coerceAtLeast(0),
            liveStrain = if (liveStrain.isFinite()) liveStrain.coerceAtLeast(0.0) else 0.0,
            pausedAtMs = header.getOrNull(7)?.toLongOrNull()?.takeIf { it > 0L },
            pausedDurationMs = header.getOrNull(8)?.toLongOrNull()?.coerceAtLeast(0L) ?: 0L,
        )
    }

    /** Strip the two structural delimiters from a free-text field so it can't corrupt the framing. */
    private fun sanitize(s: String): String = s.replace(FIELD, " ").replace(LINE, " ")

    // Delimiters chosen to never appear in a sport name or device id: a unit/record separator pair.
    private const val FIELD = "\u001F"   // field separator (ASCII unit separator) within the header
    private const val LINE = "\u001E"    // record separator (ASCII record separator) between header and each sample
}
