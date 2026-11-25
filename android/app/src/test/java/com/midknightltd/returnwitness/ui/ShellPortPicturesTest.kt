package com.midknightltd.returnwitness.ui

import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.LocalRippleConfiguration
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.ui.test.junit4.createComposeRule
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.performClick
import com.midknightltd.hybridkit.preview.Payload
import com.midknightltd.returnwitness.data.Core
import com.midknightltd.returnwitness.data.answerEligibility
import com.midknightltd.returnwitness.data.createShop
import com.midknightltd.returnwitness.data.latestKits
import com.midknightltd.returnwitness.data.openRental
import com.midknightltd.returnwitness.data.setCloudHelp
import com.midknightltd.returnwitness.debug.DebugWorld
import com.midknightltd.returnwitness.logic.TestShared
import kotlinx.coroutines.CompletableDeferred
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.cancel
import kotlinx.coroutines.runBlocking
import org.junit.After
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.RuntimeEnvironment
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode

@OptIn(ExperimentalMaterial3Api::class)
@RunWith(RobolectricTestRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
class ShellPortPicturesTest {
    @get:Rule val rule = createComposeRule()
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Main)

    @After fun tearDown() = scope.cancel()

    @Test
    @Config(qualifiers = "w320dp-h1500dp-notnight-xxhdpi")
    fun home320() = shoot("android-home-320-200", 2f)

    @Test
    @Config(qualifiers = "w320dp-h1500dp-notnight-xxhdpi")
    fun more320() = shoot("android-more-320-200", 2f) {
        rule.onNodeWithText(S("tab.more")).performClick()
    }

    @Test
    @Config(qualifiers = "w320dp-h1500dp-notnight-xxhdpi")
    fun sheet320() = shoot("android-sheet-320-200", 2f) { core ->
        rule.runOnIdle {
            core.answerEligibility(true, "US")
            core.setCloudHelp(true)
            core.sheetFlow.value = Core.SheetRequest(
                Payload("f4_compare_kit", "Compare the return notes for this kit."),
                CompletableDeferred(),
            )
        }
        rule.onNodeWithTag("up-payload").assertExists()
    }

    @Test
    @Config(qualifiers = "w320dp-h640dp-notnight-xxhdpi")
    fun tabBar320() = shoot("android-tabbar-320-200", 2f)

    @Test
    @Config(qualifiers = "w390dp-h844dp-notnight-xxhdpi")
    fun home390() = shoot("android-home-390", 1f)

    private fun shoot(
        name: String,
        fontScale: Float,
        openScreen: (Core) -> Unit = {},
    ) {
        TestShared.install()
        RuntimeEnvironment.setFontScale(fontScale)
        val core = DebugWorld(scope).core
        runBlocking { core.start() }
        check(core.createShop("Camera desk", "Camera kit", "Camera body"))
        val kit = core.workspace.value.latestKits().single()
        checkNotNull(core.openRental(kit.id, "2026-11-17"))
        checkNotNull(core.openRental(kit.id, "2026-11-20"))
        rule.setContent {
            CompositionLocalProvider(LocalRippleConfiguration provides null) {
                ReturnWitnessApp(core)
            }
        }
        openScreen(core)
        rule.waitForIdle()
        CaptureKit.save(rule, "shell-port/$name")
    }
}
