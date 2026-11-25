package com.midknightltd.returnwitness.ui

import androidx.compose.ui.test.junit4.createComposeRule
import androidx.compose.ui.test.onNodeWithTag
import com.midknightltd.returnwitness.data.F1
import com.midknightltd.returnwitness.data.F2
import com.midknightltd.returnwitness.data.F3
import com.midknightltd.returnwitness.data.F4
import com.midknightltd.returnwitness.data.F5
import com.midknightltd.returnwitness.data.MODEL_TEST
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

// The Ledger says which side answered, so it has a row for every feature the app can run. A release build showed only
// "Model test", so a cloud answer looked uncounted.
@RunWith(RobolectricTestRunner::class)
class LedgerRowsTest {
    @get:Rule val rule = createComposeRule()
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Main)

    @Before fun setUp() = TestShared.install()
    @After fun tearDown() = scope.cancel()

    @Test fun everyFeatureHasItsOwnRow() {
        val world = DebugWorld(scope)
        runBlocking { world.core.start() }
        rule.setContent { ProvideAppPalette { ScreensLedger(world.core, onBack = {}) } }
        for (id in listOf(MODEL_TEST, F1, F2, F3, F4, F5)) rule.onNodeWithTag("ledger-$id").assertExists()
    }
}
