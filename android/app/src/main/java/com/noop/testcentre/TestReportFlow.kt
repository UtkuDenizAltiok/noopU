package com.noop.testcentre

import android.content.Context
import android.widget.Toast
import com.noop.ui.LogExport

/** Share the reviewed diagnostic ZIP through the system chooser. Copy is a separate review action. */
object TestReportFlow {

    object Plan {
        /** noop-<profile>-<platform>-v<version>-<yyMMdd-HHmm>.zip. Stamp via LogExport so the filename
         *  matches the export layer exactly (LogExport.timestamp is the Android FileExport twin). */
        fun bundleName(profile: TestDomain, platform: String, version: String,
                       nowMs: Long = System.currentTimeMillis()): String {
            val stamp = java.text.SimpleDateFormat("yyMMdd-HHmm", java.util.Locale.US).format(nowMs)
            return "noop-${profile.id}-$platform-v$version-$stamp.zip"
        }

        fun attachToast(savedName: String, template: String): String =
            String.format(java.util.Locale.getDefault(), template, savedName)

        /** Mobile devices can copy the previewed report independently. */
        fun offersCopyFallback(platform: String): Boolean =
            platform.lowercase() == "android" || platform.lowercase() == "ios"
    }

    /** The review gate is mandatory and not skippable (spec section 12). */
    fun shouldProceed(gate: ReportReviewGate): Boolean = gate.isCleared

    suspend fun run(context: Context, profile: TestDomain, version: String, platform: String,
                    gate: ReportReviewGate) {
        if (!shouldProceed(gate)) return
        val entries = gate.reviewedEntries() ?: return
        val name = Plan.bundleName(profile, platform, version)
        LogExport.exportBundle(context, entries, name) ?: return
        val ready = Plan.attachToast(name, context.getString(com.noop.R.string.private_report_ready))
        Toast.makeText(context, ready, Toast.LENGTH_LONG).show()
    }
}
