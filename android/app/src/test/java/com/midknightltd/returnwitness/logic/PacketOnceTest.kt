package com.midknightltd.returnwitness.logic

import kotlinx.serialization.json.*
import org.junit.Before
import org.junit.Test
import kotlin.test.assertEquals

class PacketOnceTest {
    @Before fun setUp() { TestShared.install(); Shared.clear() }

    @Test fun thePacketHasOneHeadingAndOneClosing() {
        val fixture = TestShared.fixture("ai/recorded_device_answers.json")
        val facts = fixture.getValue("facts").jsonObject
        val slots = fixture.getValue("slots").jsonObject
        val answer = buildJsonObject { put("body", "Thank you for renting with us.") }
        val packet = checkF5(answer, facts, slots).body
        assertEquals(listOf(
            "Return summary for Gear shop on Today.",
            "Expected: 8. Out: 8. Back: 7.",
            "Battery charger: 1 missing.",
            "Mark (unsure): Small scratch by the grip",
            "Thank you for renting with us.",
        ), packet.lines())
    }
}
