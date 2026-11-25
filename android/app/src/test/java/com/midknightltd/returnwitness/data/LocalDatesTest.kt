package com.midknightltd.returnwitness.data

import com.midknightltd.returnwitness.debug.DebugWorld
import com.midknightltd.returnwitness.logic.*
import kotlinx.coroutines.test.runTest
import org.junit.After
import org.junit.Before
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import java.io.File
import java.time.Instant
import java.time.ZoneId
import java.util.TimeZone
import kotlin.test.*

// Pixel walk, 24 Nov 2026 at 7:20 PM in UTC-5 (already 25 Nov in UTC): the rental showed "Out on 2026-11-25" and
// "Due back 2026-11-24", and the packet said "on 2026-11-25". Every day shown or kept as a day is the phone's own day.
@RunWith(RobolectricTestRunner::class)
class LocalDatesTest {
    private val before = TimeZone.getDefault()

    @Before fun setUp() {
        TestShared.install(); Shared.clear()
        TimeZone.setDefault(TimeZone.getTimeZone("America/Toronto"))
    }

    @After fun tearDown() = TimeZone.setDefault(before)

    @Test fun eveningInUtcMinusFiveKeepsTheLocalDayEverywhere() = runTest {
        val w = DebugWorld(backgroundScope, online = false, today = "2026-11-24")
        w.clock.ms = Instant.parse("2026-11-25T00:20:00Z").toEpochMilli()
        val c = w.core
        assertTrue(c.createShop("Gear shop", "Camera kit", "Camera"))
        val kit = assertNotNull(c.saveKit(null, "Camera kit", listOf(Part(c.newId(), "Charger", 1, null, listOf(View.FRONT)))))
        val rental = assertNotNull(c.openRental(kit.id, "2026-11-24"))
        assertEquals("2026-11-24", Format.day(rental.out_at))
        assertEquals("2026-11-24", Format.day(rental.due_at))
        // Kept the way the web app keeps it: the end of the chosen day on the phone's clock.
        assertEquals("2026-11-24", Instant.parse(rental.due_at).atZone(ZoneId.of("America/Toronto")).toLocalDate().toString())
        val part = assertNotNull(c.rentalKit(rental)).parts.single()
        assertNotNull(c.confirm(rental.id, Phase.OUT, part.part_id, View.FRONT, ConfirmedObservation("", "", true, 1)))
        for (staff in listOf(true, false)) assertTrue(c.sign(rental.id, Phase.OUT, staff, byteArrayOf(1)))
        assertTrue(c.beginReturn(rental.id))
        assertNotNull(c.confirm(rental.id, Phase.BACK, part.part_id, View.FRONT, ConfirmedObservation("", "", true, 1)))
        for (staff in listOf(true, false)) assertTrue(c.sign(rental.id, Phase.BACK, staff, byteArrayOf(2)))
        assertTrue(c.closeRental(rental.id, "").ok)
        val closed = assertNotNull(c.rental(rental.id))
        assertEquals("2026-11-24", Format.day(assertNotNull(closed.back_at)))
        assertContains(assertNotNull(c.builtinPacket(rental.id)).body, "on 2026-11-24")
    }

    @Test fun aDueDayKeptByAnOlderBuildStaysTheChosenDay() {
        assertEquals("2026-11-24", Format.day("2026-11-24T00:00:00.000Z"))
        assertEquals("2026-11-24", Format.day("2026-11-24"))
        assertEquals("2026-11-24", Format.day("2026-11-25T04:59:59.999Z"))
    }

    @Test fun noScreenCutsAStampToItsUtcDay() {
        val root = File("src/main/java")
        val hits = root.walkTopDown().filter { it.extension == "kt" }.flatMap { file ->
            file.readLines().withIndex().filter { (_, line) -> Regex("""(_at|signed\??)\)?\.take\(10\)""").containsMatchIn(line) }
                .map { (i, line) -> "${file.name}:${i + 1} ${line.trim()}" }
        }.toList()
        assertEquals(emptyList(), hits)
    }
}
