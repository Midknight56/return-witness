package com.midknightltd.returnwitness.data

import java.time.Instant
import java.time.LocalDate
import java.time.ZoneId
import java.time.format.DateTimeFormatter
import java.util.Locale

object Format {
    private val dateOnlyFormat = DateTimeFormatter.ofPattern("EEE d MMM", Locale.US)
    private val dateTimeFormat = DateTimeFormatter.ofPattern("EEE d MMM, h:mm a", Locale.US)
    private val zone get() = ZoneId.systemDefault()

    /** The phone's own day of a stamp, as YYYY-MM-DD. A plain day stays as it is. A due day kept by an older build
     *  (the chosen day at 00:00:00.000Z) stays the chosen day. */
    fun day(iso: String): String = runCatching {
        if (iso.length <= 10 || iso.endsWith("T00:00:00.000Z")) LocalDate.parse(iso.take(10)).toString()
        else Instant.parse(iso).atZone(ZoneId.systemDefault()).toLocalDate().toString()
    }.getOrDefault(iso.take(10))

    fun date(isoDate: String): String {
        return runCatching {
            val d = LocalDate.parse(day(isoDate))
            dateOnlyFormat.format(d)
        }.getOrDefault(isoDate)
    }

    fun dateTime(isoTimestamp: String): String {
        return runCatching {
            val instant = Instant.parse(isoTimestamp)
            val zdt = instant.atZone(zone)
            dateTimeFormat.format(zdt)
        }.getOrElse { date(isoTimestamp) }
    }

    fun clock(epochMs: Long): String {
        val instant = Instant.ofEpochMilli(epochMs)
        val zdt = instant.atZone(zone)
        return DateTimeFormatter.ofPattern("h:mm a", Locale.US).format(zdt)
    }
}
