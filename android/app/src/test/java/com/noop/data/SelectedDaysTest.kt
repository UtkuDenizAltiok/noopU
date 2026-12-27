package com.noop.data

import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.flow
import kotlinx.coroutines.flow.flowOf
import kotlinx.coroutines.flow.onEach
import kotlinx.coroutines.flow.take
import kotlinx.coroutines.flow.toList
import kotlinx.coroutines.runBlocking
import kotlinx.coroutines.withTimeout
import org.junit.Assert.assertEquals
import org.junit.Test

class SelectedDaysTest {
    @Test
    fun changingTheDeviceWithIdenticalRowsStillPublishesItsIdentity() = runBlocking {
        val rows = listOf(DailyMetric(deviceId = "shared", day = "2026-12-12", recovery = 43.0))
        val devices = MutableStateFlow("first")
        val results = withTimeout(5_000L) {
            selectedDayReadings(devices) { flowOf(rows) }.onEach {
                if (it.source == "first") devices.value = "second"
            }.take(2).toList()
        }
        assertEquals(listOf(SelectedDays("first", rows), SelectedDays("second", rows)), results)
    }

    @Test
    fun aReadErrorCannotShowScoresFromAnotherSource() = runBlocking {
        val result = selectedDayReadings(flowOf("new")) { flow { error("fixture") } }.toList()
        assertEquals(listOf(SelectedDays("new", emptyList())), result)
    }
}
