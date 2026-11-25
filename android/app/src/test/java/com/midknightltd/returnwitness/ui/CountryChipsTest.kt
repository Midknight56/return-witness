package com.midknightltd.returnwitness.ui

import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.ui.Modifier
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.SemanticsProperties
import androidx.compose.ui.test.assertIsNotSelected
import androidx.compose.ui.test.assertIsSelected
import androidx.compose.ui.test.junit4.createComposeRule
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performScrollTo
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
import kotlin.test.assertEquals

// The countries are one choice out of many, so they are the app's chips: bordered, ticked when chosen, and read as "selected".
@RunWith(RobolectricTestRunner::class)
class CountryChipsTest {
    @get:Rule val rule = createComposeRule()
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Main)

    @After fun tearDown() = scope.cancel()
    @Before fun setUp() = TestShared.install()

    @Test fun theChosenCountryIsReadAsSelectedAndTheOthersAreNot() {
        val core = DebugWorld(scope).core
        runBlocking { core.start() }
        rule.setContent { Column(Modifier.verticalScroll(rememberScrollState())) { CloudQuestions(core) {} } }

        rule.onNodeWithTag("country-JM").performScrollTo().performClick()

        rule.onNodeWithTag("country-JM").assertIsSelected()
        rule.onNodeWithTag("country-US").assertIsNotSelected()
        assertEquals(Role.RadioButton, rule.onNodeWithTag("country-JM").fetchSemanticsNode().config[SemanticsProperties.Role])
    }
}
