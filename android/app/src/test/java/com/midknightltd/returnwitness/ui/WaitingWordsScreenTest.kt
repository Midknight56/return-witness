package com.midknightltd.returnwitness.ui

import androidx.compose.ui.test.assertIsDisplayed
import androidx.compose.ui.test.junit4.createComposeRule
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.performScrollTo
import com.midknightltd.hybridkit.queue.CloudJob
import com.midknightltd.hybridkit.queue.JobStatus
import com.midknightltd.returnwitness.data.F4
import com.midknightltd.returnwitness.debug.DebugWorld
import com.midknightltd.returnwitness.logic.TestShared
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

@RunWith(RobolectricTestRunner::class)
class WaitingWordsScreenTest {
    @get:Rule val rule = createComposeRule()
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Main)
    private val rentalId = "waiting-rental"

    @Before fun setUp() = TestShared.install()
    @After fun tearDown() = scope.cancel()

    @Test fun ledgerShowsSignInOnlineAndSignalOffline() {
        val world = waitingWorld()
        rule.setContent {
            ProvideAppPalette { ProvideHead { ScreensLedger(world.core, onBack = {}) } }
        }
        assertWaitingWords(world)
    }

    @Test fun pairsShowsSignInOnlineAndSignalOffline() {
        val world = waitingWorld()
        val nav = NavState(Screen.Pairs(rentalId))
        rule.setContent {
            ProvideAppPalette { ProvideHead { PairsScreen(world.core, nav, rentalId) } }
        }
        assertWaitingWords(world)
    }

    private fun waitingWorld(): DebugWorld {
        val world = DebugWorld(scope, online = true, signedIn = false)
        runBlocking {
            world.env.jobStore.put(
                CloudJob(
                    id = "waiting-comparison",
                    kind = F4,
                    status = JobStatus.WAITING,
                    lastError = "offline",
                    target = rentalId,
                ),
            )
        }
        return world
    }

    private fun assertWaitingWords(world: DebugWorld) {
        rule.onNodeWithText("Still waiting for sign in.").performScrollTo().assertIsDisplayed()
        rule.onNodeWithText("Waiting for signal").assertDoesNotExist()

        rule.runOnIdle { world.setOnline(false) }

        rule.onNodeWithText("Waiting for signal").performScrollTo().assertIsDisplayed()
        rule.onNodeWithText("Still waiting for sign in.").assertDoesNotExist()
    }
}
