package com.midknightltd.returnwitness.ui

import android.graphics.Bitmap
import androidx.compose.ui.test.assertTextEquals
import androidx.compose.ui.test.junit4.createComposeRule
import androidx.compose.ui.test.onAllNodesWithTag
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performScrollTo
import com.midknightltd.hybridkit.fake.FakeAnswer
import com.midknightltd.hybridkit.fake.FakeWorld
import com.midknightltd.hybridkit.gate.DeviceStatus
import com.midknightltd.returnwitness.data.Core
import com.midknightltd.returnwitness.data.MODEL_TEST
import com.midknightltd.returnwitness.data.createShop
import com.midknightltd.returnwitness.data.openRental
import com.midknightltd.returnwitness.data.pictureProposal
import com.midknightltd.returnwitness.data.saveKit
import com.midknightltd.returnwitness.data.writePacket
import com.midknightltd.returnwitness.debug.DebugWorld
import com.midknightltd.returnwitness.debug.FakeDeviceControl
import com.midknightltd.returnwitness.logic.Part
import com.midknightltd.returnwitness.logic.TestShared
import com.midknightltd.returnwitness.logic.View
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.cancel
import kotlinx.coroutines.runBlocking
import org.junit.After
import org.junit.Before
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import kotlin.test.assertEquals
import kotlin.test.assertNotNull
import kotlin.test.assertTrue

// A phone model answered "1. **Circle**" and the screen showed the asterisks (Pixel, 25 Nov 2026). A model's own words
// are shown as plain text: on Try it, in a picture reading and in a written summary.
@RunWith(RobolectricTestRunner::class)
class PlainAnswerShownTest {
    @get:Rule val rule = createComposeRule()
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Main)
    @After fun tearDown() = scope.cancel()
    @Before fun setUp() = TestShared.install()

    private fun world(feature: String, text: String): Core = DebugWorld(
        scope,
        device = FakeDeviceControl(DeviceStatus.AVAILABLE),
        world = FakeWorld(online = false, deviceAvailable = true),
        answers = listOf(FakeAnswer(feature = feature, text = text)),
        online = false,
    ).core

    @Test fun tryItShowsTheAnswerWithoutMarkdownMarks() {
        val core = world(MODEL_TEST, "1. **Circle**\n2. *Square*")
        rule.setContent { ProvideAppPalette { ProvideHead { ScreensModel(core, onBack = {}) } } }
        rule.waitUntil(5_000) { rule.onAllNodesWithTag("gate-try").fetchSemanticsNodes().isNotEmpty() }
        rule.onNodeWithTag("gate-try").performScrollTo().performClick()
        rule.waitUntil(5_000) { rule.onAllNodesWithTag("try-answer").fetchSemanticsNodes().isNotEmpty() }
        rule.onNodeWithTag("try-answer").assertTextEquals("1. Circle\n2. Square")
    }

    @Test fun aPictureReadingHoldsTheWordsWithoutMarkdownMarks() = runBlocking {
        val core = world("f1_picture", """{"object":"**Camera body**","label_text":"`AC`","marks":[{"text":"*Scratch on the grip*","kind":"scratch"}]}""")
        core.start()
        val read = assertNotNull(core.pictureProposal("Camera body", Bitmap.createBitmap(8, 8, Bitmap.Config.ARGB_8888), 3)).value
        assertEquals("Camera body", read.`object`)
        assertEquals("AC", read.label_text)
        assertEquals(listOf("Scratch on the grip"), read.marks.map { it.text })
    }

    @Test fun aWrittenSummaryHasNoMarkdownMarksAndKeepsTheShopsOwnName() = runBlocking {
        val core = world("f5_packet", """{"body":"**Return** summary for {{SHOP}} on {{DATE}}."}""")
        core.start()
        assertTrue(core.createShop("Pine *Camera* Co", "Starter", "Part"))
        val kit = assertNotNull(core.saveKit(null, "Set", listOf(Part(core.newId(), "Charger", 1, null, listOf(View.FRONT)))))
        val id = assertNotNull(core.openRental(kit.id, "2026-12-01", "", "")).id
        val summary = assertNotNull(core.writePacket(id, deviceOnly = true))
        assertEquals("model", summary.source)
        assertTrue(summary.body.startsWith("Return summary for Pine *Camera* Co on "), summary.body)
    }
}
