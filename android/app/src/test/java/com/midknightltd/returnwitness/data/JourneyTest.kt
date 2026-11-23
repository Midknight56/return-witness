package com.midknightltd.returnwitness.data

import android.graphics.Bitmap
import com.midknightltd.hybridkit.fake.FakeAnswer
import com.midknightltd.hybridkit.fake.FakeWorld
import com.midknightltd.hybridkit.gate.DeviceStatus
import com.midknightltd.returnwitness.debug.DebugWorld
import com.midknightltd.returnwitness.debug.FakeDeviceControl
import com.midknightltd.returnwitness.logic.*
import kotlinx.coroutines.test.runTest
import org.junit.Before
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import kotlin.test.*

internal fun Core.testRental(size: Int = 1): Rental {
    assertTrue(createShop("Gear shop", "Camera kit", "Camera"))
    val parts = List(size) { i ->
        Part(newId(), if (i == size - 1) "Charger" else "Part ${i + 1}", 1, null, listOf(View.FRONT))
    }
    val kit = assertNotNull(saveKit(null, "Camera kit", parts))
    return assertNotNull(openRental(kit.id, "2026-12-01", "Private Renter", "Private Contact"))
}

@RunWith(RobolectricTestRunner::class)
class JourneyTest {
    @Before fun setUp() { TestShared.install(); Shared.clear() }

    @Test fun eightPartsMissingChargerUnsureMarkAndFourSignatures() = runTest {
        val w = DebugWorld(backgroundScope, online = false)
        val c = w.core
        val rental = c.testRental(8)
        val parts = assertNotNull(c.rentalKit(rental)).parts
        for (part in parts) {
            assertNotNull(c.confirm(rental.id, Phase.OUT, part.part_id, View.FRONT, ConfirmedObservation("", "", true, 1)))
        }
        for (staff in listOf(true, false)) assertTrue(c.sign(rental.id, Phase.OUT, staff, byteArrayOf(1)))
        assertTrue(c.beginReturn(rental.id))
        for ((i, part) in parts.withIndex()) {
            val count = if (i == 7) 0 else 1
            val marks = if (i == 0) listOf(ProposedMark("Dent", MarkKind.DENT)) else emptyList()
            assertNotNull(c.confirm(rental.id, Phase.BACK, part.part_id, View.FRONT,
                ConfirmedObservation("", "", count > 0, count), marks = marks))
        }
        assertEquals(Counts(8, 8, 7), c.returnCount(rental.id)?.counts)
        assertEquals("Charger", c.returnCount(rental.id)?.missing?.single()?.label)
        assertEquals(MarkStatus.unsure, c.rentalMarks(rental.id).single().status)
        for (staff in listOf(true, false)) assertTrue(c.sign(rental.id, Phase.BACK, staff, byteArrayOf(2)))
        assertTrue(c.closeRental(rental.id, "").ok)
        assertEquals(RentalState.CLOSED, c.rental(rental.id)?.state)
        val packet = assertNotNull(c.writePacket(rental.id))
        assertContains(packet.body, "Charger: 1 missing.")
        assertContains(packet.body, "Mark (unsure): Dent")
    }

    @Test fun offlineEmptyProposalKeepsTypedPathAndRefusalNeedsAReason() = runTest {
        val w = DebugWorld(backgroundScope, online = false, world = FakeWorld(online = false),
            device = FakeDeviceControl(DeviceStatus.UNAVAILABLE),
            answers = listOf(
                FakeAnswer("f1_picture", text = """{"object":"","label_text":"","marks":[]}"""),
                FakeAnswer("f2_note_marks", text = """{"marks":[]}"""),
            ))
        val c = w.core
        val rental = c.testRental()
        val part = assertNotNull(c.rentalKit(rental)).parts.single()
        val picture = Bitmap.createBitmap(2, 2, Bitmap.Config.ARGB_8888)
        c.start()
        assertNull(c.pictureProposal(part.label, picture, 16))
        assertTrue(w.engine.calls.isEmpty())
        w.device.status = DeviceStatus.AVAILABLE
        w.world.deviceAvailable = true
        c.gate.refresh()
        assertNull(c.pictureProposal(part.label, picture, 16))
        assertEquals("f1_picture", w.engine.calls.single().spec.feature)
        assertTrue(c.noteMarks("A blurred label", listOf(part.label)).isEmpty())
        assertNotNull(c.confirm(rental.id, Phase.OUT, part.part_id, View.FRONT, ConfirmedObservation("", "A blurred label", true, 1)))
        assertTrue(c.beginReturn(rental.id))
        assertFalse(c.closeRental(rental.id, "   ").ok)
        assertTrue(c.closeRental(rental.id, "Renter declined to sign").ok)
        assertEquals("Renter declined to sign", c.rental(rental.id)?.close_reason)
        assertEquals("builtin", c.writePacket(rental.id)?.source)
    }
}
