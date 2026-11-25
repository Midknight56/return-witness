package com.midknightltd.returnwitness.ui

import androidx.compose.ui.graphics.asAndroidBitmap
import androidx.compose.ui.graphics.toArgb
import androidx.compose.ui.test.captureToImage
import androidx.compose.ui.test.hasClickAction
import androidx.compose.ui.test.hasText
import androidx.compose.ui.test.junit4.createComposeRule
import com.midknightltd.returnwitness.data.createShop
import com.midknightltd.returnwitness.data.openRental
import com.midknightltd.returnwitness.data.saveKit
import com.midknightltd.returnwitness.data.sign
import com.midknightltd.returnwitness.debug.DebugWorld
import com.midknightltd.returnwitness.logic.Part
import com.midknightltd.returnwitness.logic.Phase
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
import org.robolectric.annotation.GraphicsMode
import kotlin.test.assertEquals
import kotlin.test.assertNotNull
import kotlin.test.assertTrue

// On the rental screen the one filled button is the next step: Check out until both have signed, then Check back in.
@RunWith(RobolectricTestRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(qualifiers = "w390dp-h844dp-xxhdpi")
class CheckoutNextTest {
    @get:Rule val rule = createComposeRule()
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Main)

    @After fun tearDown() = scope.cancel()
    @Before fun setUp() = TestShared.install()

    private fun fill(key: String): Int {
        val node = hasText(S(key), ignoreCase = true) and hasClickAction()
        rule.waitUntil(20_000) { rule.onAllNodes(node).fetchSemanticsNodes().isNotEmpty() }
        val b = rule.onNode(node).captureToImage().asAndroidBitmap()
        return (0 until b.height step 2).flatMap { y -> (0 until b.width step 2).map { x -> b.getPixel(x, y) } }
            .groupingBy { it }.eachCount().maxBy { it.value }.key
    }

    @Test fun beforeTheSignaturesCheckOutIsFilled() = desk(signed = false, filled = "capture.out_title", outlined = "capture.back_title")

    @Test fun afterBothSignaturesCheckBackInIsFilled() = desk(signed = true, filled = "capture.back_title", outlined = "capture.out_title")

    private fun desk(signed: Boolean, filled: String, outlined: String) {
        val core = DebugWorld(scope, online = false).core
        runBlocking { core.start() }
        assertTrue(core.createShop("Gear shop", "Starter", "Part"))
        val kit = assertNotNull(core.saveKit(null, "Set", listOf(Part(core.newId(), "Charger", 1, null, listOf(View.FRONT)))))
        val id = assertNotNull(core.openRental(kit.id, "2026-12-01", "", "")).id
        if (signed) listOf(true, false).forEach { assertTrue(core.sign(id, Phase.OUT, it, byteArrayOf(1))) }
        rule.setContent { ReturnWitnessApp(core, initialScreen = Screen.RentalDesk(id)) }
        val main = Palette.default.main.toArgb()
        assertEquals(main, fill(filled), "$filled is not the filled button")
        assertTrue(fill(outlined) != main, "$outlined is filled too")
    }
}
