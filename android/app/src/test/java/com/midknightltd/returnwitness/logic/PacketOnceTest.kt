package com.midknightltd.returnwitness.logic

import org.junit.Test
import kotlin.test.assertEquals

// The shared packet (the PDF) holds the heading once: the code's heading and facts, then the model's summary without
// its own copy of the heading.
class PacketOnceTest {
    private val facts = "Return summary for Gear shop on 2026-11-17.\nExpected: 1. Out: 0. Back: 0.\nCharger: 1 missing."

    @Test fun theModelSummaryDoesNotRepeatTheHeading() {
        assertEquals(listOf(facts, "One charger is out."),
            packetText(facts, "Return summary for Gear shop on 2026-11-17. One charger is out."))
    }

    @Test fun aSummaryThatOnlyRepeatsTheHeadingAddsNothing() {
        assertEquals(listOf(facts), packetText(facts, "Return summary for Gear shop on 2026-11-17."))
    }

    @Test fun anotherOpeningIsKeptAsWritten() {
        assertEquals(listOf(facts, "The kit came back."), packetText(facts, "The kit came back."))
    }

    @Test fun noModelSummaryLeavesTheFacts() {
        assertEquals(listOf(facts), packetText(facts, null))
    }
}
