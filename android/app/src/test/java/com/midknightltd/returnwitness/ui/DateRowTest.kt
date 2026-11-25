package com.midknightltd.returnwitness.ui

import androidx.compose.ui.semantics.SemanticsActions
import androidx.compose.ui.test.hasText
import androidx.compose.ui.test.junit4.createComposeRule
import androidx.compose.ui.test.performSemanticsAction
import androidx.compose.ui.text.TextLayoutResult
import com.midknightltd.returnwitness.data.*
import com.midknightltd.returnwitness.debug.DebugWorld
import com.midknightltd.returnwitness.logic.*
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.cancel
import kotlinx.coroutines.runBlocking
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Before
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode
import java.time.LocalDate

// A date on the rental desk stays on one line at 200% text on a small phone: "Tue 17" with "Nov" under it reads badly.
@RunWith(RobolectricTestRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(qualifiers = "w320dp-h640dp-xxhdpi", fontScale = 2f)
class DateRowTest {
    @get:Rule val rule = createComposeRule()
    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.Main)

    @Before fun setUp() {
        com.midknightltd.returnwitness.logic.TestShared.install()
        LinearFont.on(2f)
    }

    @After fun tearDown() {
        LinearFont.off()
        scope.cancel()
    }

    @Test fun theDueDateIsOneLine() {
        val core = DebugWorld(scope).core
        runBlocking { core.start() }
        Seed.workspace(core, "Pine Camera")
        val kit = checkNotNull(core.saveKit(null, "Camera field kit",
            listOf(Part(core.newId(), "Camera body", 1, "CAM-1", listOf(View.FRONT)))))
        val due = LocalDate.parse(core.today()).plusDays(2).toString()
        val rental = checkNotNull(core.openRental(kit.id, due)).id
        rule.setContent { ReturnWitnessApp(core, Screen.RentalDesk(rental)) }
        rule.waitForIdle()
        CaptureKit.save(rule, "rw-date-row-200")
        val layouts = mutableListOf<TextLayoutResult>()
        rule.onNode(hasText(Format.date(due)), useUnmergedTree = true)
            .performSemanticsAction(SemanticsActions.GetTextLayoutResult) { it(layouts) }
        assertEquals("lines of ${Format.date(due)}", 1, layouts.single().lineCount)
    }
}
