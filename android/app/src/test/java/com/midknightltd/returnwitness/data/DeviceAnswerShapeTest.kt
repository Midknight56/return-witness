package com.midknightltd.returnwitness.data

import com.midknightltd.hybridkit.fake.FakeAnswer
import com.midknightltd.returnwitness.debug.FakeDeviceControl
import com.midknightltd.hybridkit.gate.DeviceStatus
import com.midknightltd.hybridkit.fake.FakeWorld
import com.midknightltd.returnwitness.debug.DebugWorld
import com.midknightltd.returnwitness.logic.*
import kotlinx.coroutines.test.TestScope
import kotlinx.coroutines.test.runTest
import org.junit.Before
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import kotlin.test.*

// A phone model often wraps its answer in a code fence, and answers the marks question with a bare list.
// Both are read; the schema and the exact quote checks still come after.
@RunWith(RobolectricTestRunner::class)
class DeviceAnswerShapeTest {
    @Before fun setUp() { TestShared.install(); Shared.clear() }

    private val row = """{"part_label": "Camera body", "text": "scratch on the lens hood", "kind": "scratch"}"""
    private val note = "There is a scratch on the lens hood."

    private fun TestScope.core(feature: String, text: String) =
        DebugWorld(backgroundScope, device = FakeDeviceControl(DeviceStatus.AVAILABLE),
            world = FakeWorld(online = false, deviceAvailable = true),
            answers = listOf(FakeAnswer(feature, text = text)), online = false).core

    private fun reads(text: String) = runTest {
        val marks = core("f2_note_marks", text).noteMarks(note, listOf("Camera body"))
        assertEquals(listOf("scratch on the lens hood"), marks.map { it.mark.text }, text)
        assertEquals(MarkKind.SCRATCH, marks.single().mark.kind)
    }

    @Test fun aBareList() = reads("[$row]")
    @Test fun aBareListInAFence() = reads("```json\n[$row]\n```")
    @Test fun theObjectInAFence() = reads("```json\n{\"marks\": [$row]}\n```")
    @Test fun wordsBeforeTheFence() = reads("Here are the marks:\n\n```\n[$row]\n```\n")
    @Test fun wordsBeforeAndAfterTheFence() = reads("Here it is:\n```json\n[$row]\n```\nDone.")
    @Test fun theBareObjectStillReads() = reads("{\"marks\": [$row]}")

    @Test fun aListThatBreaksTheSchemaIsStillRefused() = runTest {
        val core = core("f2_note_marks", "```json\n[{\"part_label\": \"Camera body\", \"text\": \"scratch on the lens hood\"}]\n```")
        assertEquals(emptyList(), core.noteMarks(note, listOf("Camera body")))
    }

    @Test fun wordsThatAreNotInTheNoteAreStillRefused() = runTest {
        val core = core("f2_note_marks", "[{\"part_label\": \"Camera body\", \"text\": \"cracked screen\", \"kind\": \"crack\"}]")
        assertEquals(emptyList(), core.noteMarks(note, listOf("Camera body")))
    }

    @Test fun aFencedPartComparisonIsRead() = runTest {
        val core = core("f3_compare_part", "```json\n{\"same\": false, \"changes\": [{\"quote\": \"new dent\", \"kind\": \"dent\"}]}\n```")
        val rental = core.testRental()
        val part = assertNotNull(core.rentalKit(rental)).parts.single()
        assertNotNull(core.confirm(rental.id, Phase.OUT, part.part_id, View.FRONT, ConfirmedObservation("", "clean", true, 1)))
        assertTrue(core.beginReturn(rental.id))
        assertNotNull(core.confirm(rental.id, Phase.BACK, part.part_id, View.FRONT, ConfirmedObservation("", "a new dent", true, 1)))
        val pair = pairObservations(rental.id, core.workspace.value.observations(rental.id)).single()
        assertTrue(core.comparePart(rental.id, pair))
        assertEquals(listOf("new dent"), core.rentalMarks(rental.id).map { it.text })
    }
}
