package com.midknightltd.returnwitness.logic

import kotlin.test.*

class RevisionsTest {
    @BeforeTest fun install() = TestShared.install()

    @Test fun confirmedEditsAppendWithoutOverwriting() {
        val sample = domainRecords()
        val original = sample.record<Observation>("observations")
        val confirmed = original.confirmed!!
        val history = listOf(sample.record<Revision>("revisions"))
        val expected = TestShared.fixture("logic/revision_cases.json")
        val cases = listOf(
            Triple("note", original, expected.obj("note").text("new")),
            Triple("count", original, 0),
            Triple("present", original.copy(confirmed = confirmed.copy(count = 0)), false),
        )
        for ((field, observation, value) in cases) {
            val revision = expected.record<Revision>(field)
            val result = editConfirmedField(observation, history, field, value, revision.id, revision.at)
            val changed = when (value) {
                is String -> confirmed.copy(note = value)
                is Int -> confirmed.copy(count = value)
                else -> observation.confirmed!!.copy(present = false)
            }
            assertEquals(observation.copy(confirmed = changed, updated_at = revision.at, revision = 2), result.record)
            assertEquals(history + revision, result.revisions)
        }
        val noChange = editConfirmedField(original, history, "present", true, "ignored", original.at)
        assertSame(original, noChange.record)
        assertSame(history, noChange.revisions)
        assertEquals(expected.obj("note").text("old"), original.confirmed!!.note)
        assertEquals(1, history.size)
    }

    @Test fun invalidEditsAreRejected() {
        val original = domainRecords().record<Observation>("observations")
        for ((field, value) in listOf("count" to 100, "present" to false, "note" to "x".repeat(501))) {
            assertFailsWith<IllegalArgumentException>(field) {
                editConfirmedField(original, emptyList(), field, value, "rev", original.at)
            }
        }
    }
}
