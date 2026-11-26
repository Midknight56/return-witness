package com.midknightltd.returnwitness.data

import android.graphics.Bitmap
import com.midknightltd.hybridkit.fake.FakeAnswer
import com.midknightltd.hybridkit.fake.FakeWorld
import com.midknightltd.hybridkit.gate.DeviceStatus
import com.midknightltd.returnwitness.debug.DebugWorld
import com.midknightltd.returnwitness.debug.FakeDeviceControl
import com.midknightltd.returnwitness.logic.*
import kotlinx.coroutines.test.runTest
import kotlinx.serialization.json.*
import org.junit.Before
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import kotlin.test.*

@RunWith(RobolectricTestRunner::class)
class RecordedDeviceAnswersTest {
    @Before fun setUp() { TestShared.install(); Shared.clear() }

    private val recorded = TestShared.fixture("ai/recorded_device_answers.json")
    private val facts = recorded.getValue("facts").jsonObject
    private val slots = recorded.getValue("slots").jsonObject

    @Test fun recordedPictureMarksDoNotReachTheCaptureProposal() = runTest {
        for (raw in recorded.getValue("pictures").jsonArray) {
            val picture = raw.jsonObject
            val core = DebugWorld(backgroundScope, device = FakeDeviceControl(DeviceStatus.AVAILABLE),
                world = FakeWorld(online = false, deviceAvailable = true),
                answers = listOf(FakeAnswer(F1, text = picture.toString())), online = false).core
            val bitmap = Bitmap.createBitmap(4, 4, Bitmap.Config.ARGB_8888)
            val read = assertNotNull(core.pictureProposal("Part", bitmap, bitmap.byteCount)).value
            assertEquals(picture.getValue("object").jsonPrimitive.content, read.`object`)
            assertEquals(picture.getValue("label_text").jsonPrimitive.content, read.label_text)
            assertTrue(read.marks.isEmpty(), "${read.marks}")
        }
    }

    @Test fun recordedCountClaimsLeaveTheBasicSummary() {
        val basic = checkF5(null, facts, slots).body
        assertContains(basic, "Expected: 8. Out: 8. Back: 7.")
        assertContains(basic, "Battery charger: 1 missing.")
        assertContains(basic, "Mark (unsure): Small scratch by the grip")
        for (body in recorded.getValue("bodies").jsonArray) {
            assertEquals(basic, checkF5(buildJsonObject { put("body", body) }, facts, slots).body)
        }
    }

    @Test fun acceptedClosingFollowsTheBasicSummary() {
        val sentence = "Thank you for renting with us."
        val basic = checkF5(null, facts, slots).body
        val packet = checkF5(buildJsonObject { put("body", sentence) }, facts, slots)
        assertEquals("model", packet.source)
        assertEquals("$basic\n$sentence", packet.body)
    }

    @Test fun recordedPartComparisonWithACheckedChangeIsDifferent() {
        val checked = assertNotNull(checkF3(recorded.getValue("compare"), "Small scratch by the grip"))
        assertFalse(checked.getValue("same").jsonPrimitive.boolean)
        assertEquals("unsure", checked.getValue("changes").jsonArray.single().jsonObject
            .getValue("status").jsonPrimitive.content)
    }
}
