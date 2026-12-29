package com.noop.analytics.agreement

import java.io.File
import org.json.JSONArray
import org.json.JSONObject

/** Generated controls are mandatory. Optional research windows run separately, never pooled. */
internal object AgreementControls {
    private val generated: JSONObject by lazy {
        val stream = requireNotNull(javaClass.classLoader!!.getResourceAsStream("agreement_controls.json"))
        JSONObject(stream.bufferedReader().use { it.readText() }).also {
            require(it.getString("source") == "synthetic")
            require(it.getJSONArray("windows").length() == 14 && it.getJSONArray("recovery").length() == 50)
        }
    }

    private val directory = (System.getProperty("noop.hrvGoldFixtures")
        ?: System.getenv("NOOP_HRV_FIXTURES"))?.let {
        require(it.isNotBlank() && File(it).isDirectory) { "Invalid external comparison directory" }
        File(it)
    }

    fun windows(compare: (List<JSONObject>) -> Unit) {
        compare(listOf(generated))
        val dir = directory ?: return
        val data = requireNotNull(dir.listFiles()).filter { it.extension == "json" }
            .sortedBy { it.name }.mapNotNull { file ->
                val text = file.readText().trimStart()
                if (text.startsWith("{")) JSONObject(text).takeIf { it.has("windows") } else null
            }
        if (data.isNotEmpty()) compare(data)
    }

    fun isGeneratedWindows(cases: JSONArray): Boolean = cases === generated.getJSONArray("windows")

    fun cases(key: String, filename: String, compare: (JSONArray) -> Unit) {
        compare(generated.getJSONArray(key))
        val file = directory?.resolve(filename) ?: return
        if (file.exists()) compare(JSONArray(file.readText()))
    }
}
