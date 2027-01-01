package com.noop.data

import com.noop.protocol.BatterySample
import com.noop.protocol.HrSample
import com.noop.protocol.RespSample
import com.noop.protocol.RrInterval
import com.noop.protocol.SkinTempSample
import com.noop.protocol.Spo2Sample
import com.noop.protocol.Streams
import com.noop.protocol.WhoopEvent
import org.junit.Assert.assertEquals
import org.junit.Test

class StreamPersistenceTimestampTest {
    @Test fun timestampBitsSurviveTheSignedBoundaryAcrossEveryLiveChannel() {
        for (epoch in listOf(2_147_483_647L, 2_147_483_648L, 2_208_988_800L)) {
            val ts = epoch.toInt()
            val rows = StreamPersistence.toBatch(Streams(
                hr = mutableListOf(HrSample(ts, 62)),
                rr = mutableListOf(RrInterval(ts, 887)),
                battery = mutableListOf(BatterySample(ts, 77.0, 3800)),
                events = mutableListOf(WhoopEvent(ts, "BOOT", emptyMap())),
                spo2 = mutableListOf(Spo2Sample(ts, 97, 0)),
                skinTemp = mutableListOf(SkinTempSample(ts, 3327)),
                resp = mutableListOf(RespSample(ts, 14000)),
            ))
            assertEquals(List(7) { epoch }, listOf(
                rows.hr.single().ts, rows.rr.single().ts, rows.battery.single().ts,
                rows.events.single().ts, rows.spo2.single().ts, rows.skinTemp.single().ts,
                rows.resp.single().ts,
            ))
        }
    }
}
