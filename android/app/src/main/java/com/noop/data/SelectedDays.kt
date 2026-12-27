package com.noop.data

import kotlinx.coroutines.ExperimentalCoroutinesApi
import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.catch
import kotlinx.coroutines.flow.distinctUntilChanged
import kotlinx.coroutines.flow.flatMapLatest
import kotlinx.coroutines.flow.map

/** Keep the source that opened this query with its rows through asynchronous widget reads.
 * Re-selecting a strap must not let yesterday's collector publish under a different owner. */
internal data class SelectedDays(val source: String, val days: List<DailyMetric>)

@OptIn(ExperimentalCoroutinesApi::class)
internal fun selectedDayReadings(
    devices: Flow<String>,
    read: (String) -> Flow<List<DailyMetric>>,
): Flow<SelectedDays> = devices.distinctUntilChanged().flatMapLatest { source ->
    read(source).map { days -> SelectedDays(source, days) }
        .catch { emit(SelectedDays(source, emptyList())) }
}
