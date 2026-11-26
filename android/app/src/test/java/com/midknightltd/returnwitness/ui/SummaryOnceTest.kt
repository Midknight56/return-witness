package com.midknightltd.returnwitness.ui

import androidx.compose.ui.test.assertCountEquals
import androidx.compose.ui.test.hasClickAction
import androidx.compose.ui.test.hasText
import androidx.compose.ui.test.junit4.createComposeRule
import androidx.compose.ui.test.onAllNodesWithText
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performScrollTo
import com.midknightltd.hybridkit.fake.FakeAnswer
import com.midknightltd.hybridkit.fake.FakeWorld
import com.midknightltd.hybridkit.gate.DeviceStatus
import com.midknightltd.returnwitness.data.createShop
import com.midknightltd.returnwitness.data.openRental
import com.midknightltd.returnwitness.data.saveKit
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
import org.robolectric.annotation.Config
import kotlin.test.assertNotNull
import kotlin.test.assertTrue

@RunWith(RobolectricTestRunner::class)
@Config(qualifiers = "w390dp-h1500dp-xxhdpi")
class SummaryOnceTest {
    @get:Rule val rule = createComposeRule()
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Main)

    @After fun tearDown() = scope.cancel()
    @Before fun setUp() = TestShared.install()

    @Test fun aClosingSentenceFollowsTheBuiltInSummaryOnce() {
        val core = DebugWorld(
            scope, device = FakeDeviceControl(DeviceStatus.AVAILABLE),
            world = FakeWorld(online = false, deviceAvailable = true),
            answers = listOf(FakeAnswer(feature = "f5_packet", text = """{"body":"Thank you for renting with us."}""")),
            online = false,
        ).core
        runBlocking { core.start() }
        assertTrue(core.createShop("Gear shop", "Starter", "Part"))
        val kit = assertNotNull(core.saveKit(null, "Set", listOf(Part(core.newId(), "Charger", 1, null, listOf(View.FRONT)))))
        val id = assertNotNull(core.openRental(kit.id, "2026-12-01", "", "")).id
        rule.setContent { ReturnWitnessApp(core, initialScreen = Screen.Packet(id)) }
        fun heads() = rule.onAllNodesWithText("Return summary for Gear shop", substring = true)
        rule.waitUntil(20_000) { heads().fetchSemanticsNodes().isNotEmpty() }
        heads().assertCountEquals(1)
        val write = hasText(S("packet.on_device"), ignoreCase = true) and hasClickAction()
        rule.onNode(write).performScrollTo().performClick()
        rule.waitUntil(20_000) { rule.onAllNodesWithText("Thank you for renting with us.", substring = true).fetchSemanticsNodes().isNotEmpty() }
        heads().assertCountEquals(1)
        rule.onAllNodesWithText("Expected: 1. Out: 0. Back: 0.", substring = true).assertCountEquals(1)
        rule.onAllNodesWithText(S("chip.device")).assertCountEquals(1)
    }
}
