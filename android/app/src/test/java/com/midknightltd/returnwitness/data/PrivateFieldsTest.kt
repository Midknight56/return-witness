package com.midknightltd.returnwitness.data

import android.graphics.Bitmap
import com.midknightltd.hybridkit.fake.FakeAnswer
import com.midknightltd.hybridkit.preview.Decision
import com.midknightltd.hybridkit.queue.JobStatus
import com.midknightltd.returnwitness.debug.DebugWorld
import com.midknightltd.returnwitness.logic.*
import kotlinx.coroutines.async
import kotlinx.coroutines.test.runCurrent
import kotlinx.coroutines.test.runTest
import org.junit.Before
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import kotlin.test.*

@RunWith(RobolectricTestRunner::class)
class PrivateFieldsTest {
    @Before fun setUp() { TestShared.install(); Shared.clear() }

    @Test fun privateFieldsStayOffSyncAndCloudAndKitCompareRunsFromQueue() = runTest {
        val w = DebugWorld(backgroundScope, signedIn = true,
            answers = listOf(FakeAnswer("f4_compare_kit", text = """{"parts":[]}""")))
        val c = w.core
        val rental = c.testRental()
        val part = assertNotNull(c.rentalKit(rental)).parts.single()
        val photo = assertNotNull(c.saveEvidence(byteArrayOf(2, 5, 7)))
        assertNotNull(c.confirm(rental.id, Phase.OUT, part.part_id, View.FRONT,
            ConfirmedObservation("", "All here", true, 1), photo = photo))
        assertTrue(c.sign(rental.id, Phase.OUT, true, byteArrayOf(9)))
        val records = c.workspace.value.domainRecords.keys.map { key ->
            assertIs<Core.CloudRecord.Ok>(c.cloudRecord("uid-test", key)).data.toString()
        }.joinToString()
        for (value in listOf("renter_name", "renter_contact", "signature", "photo_local_id", photo, "Private Renter", "Private Contact")) {
            assertFalse(value in records, value)
        }
        assertContains(records, "\"counts\":null")

        c.start()
        c.setSync(true)
        c.syncNow()
        assertTrue(w.account.written.keys.any { "/observations/" in it })
        val written = w.account.written.values.joinToString()
        for (value in listOf("renter_name", "renter_contact", "signature", "photo_local_id", photo, "Private Renter", "Private Contact")) {
            assertFalse(value in written, value)
        }
        c.answerEligibility(true, "US")
        c.setCloudHelp(true)
        w.setOnline(false)
        val pending = async { c.compareKit(rental.id) }
        runCurrent()
        val sheet = assertNotNull(c.sheetFlow.value)
        assertFalse(sheet.payload.text.contains("Private Renter"))
        assertFalse(sheet.payload.text.contains("Private Contact"))
        assertFalse(sheet.payload.text.contains(photo))
        assertTrue(sheet.payload.attachments.isEmpty())
        sheet.answer.complete(Decision.SEND)
        val job = assertNotNull(pending.await())
        assertEquals(JobStatus.WAITING, c.env.jobStore.all().single { it.id == job }.status)
        assertTrue(w.engine.calls.isEmpty())
        w.setOnline(true)
        c.onSignal()
        assertEquals(JobStatus.DONE, c.env.jobStore.all().single { it.id == job }.status)
        val call = w.engine.calls.single()
        assertEquals("f4_compare_kit", call.spec.feature)
        assertEquals(sheet.payload.text, call.prompt)
        assertFalse(call.hadImage)
    }

    @Test fun photoCloudCallNeedsAnExplicitYesEachTime() = runTest {
        val w = DebugWorld(backgroundScope,
            answers = listOf(FakeAnswer("f1_picture", text = """{"object":"Camera","label_text":"","marks":[{"text":"Small dent","kind":"dent"}]}""")))
        val c = w.core
        c.start()
        c.answerEligibility(true, "US")
        c.setCloudHelp(true)
        val image = Bitmap.createBitmap(2, 2, Bitmap.Config.ARGB_8888)
        val declined = async { c.pictureProposal("Camera", image, 12) }
        runCurrent()
        assertEquals("image", assertNotNull(c.sheetFlow.value).payload.attachments.single().kind)
        assertTrue(w.engine.calls.isEmpty())
        c.sheetFlow.value!!.answer.complete(Decision.NOT_NOW)
        assertNull(declined.await())
        assertTrue(w.engine.calls.isEmpty())
        val accepted = async { c.pictureProposal("Camera", image, 12) }
        runCurrent()
        assertNotNull(c.sheetFlow.value).answer.complete(Decision.SEND)
        assertEquals("Small dent", assertNotNull(accepted.await()).value.marks.single().text)
        assertEquals("f1_picture", w.engine.calls.single().spec.feature)
        assertTrue(w.engine.calls.single().hadImage)
    }
}
