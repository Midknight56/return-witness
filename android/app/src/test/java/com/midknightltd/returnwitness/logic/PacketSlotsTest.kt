package com.midknightltd.returnwitness.logic

import kotlinx.serialization.json.*
import org.junit.After
import org.junit.Before
import org.junit.Test
import kotlin.test.*

class PacketSlotsTest {
    @Before fun setUp() { TestShared.install(); Shared.clear() }
    @After fun tearDown() { TestShared.install(); Shared.clear() }

    private val fixture = TestShared.fixture("ai/f5_facts.json")

    @Test fun theOldDraftsLeaveTheBasicSummary() {
        val groups = listOf(fixture) + TestShared.cases(fixture, "markCases") + TestShared.cases(fixture, "returnCases")
        for (group in groups) {
            val facts = group.getValue("facts").jsonObject
            val slots = group.getValue("slots").jsonObject
            val basic = checkF5(null, facts, slots).body
            for (row in TestShared.cases(group, "cases")) {
                val packet = checkF5(row["answer"], facts, slots)
                assertEquals("builtin", packet.source, row["name"].toString())
                assertEquals(basic, packet.body, row["name"].toString())
            }
        }
    }

    @Test fun invalidClosingSentencesLeaveTheBasicSummary() {
        val facts = fixture.getValue("facts").jsonObject
        val slots = fixture.getValue("slots").jsonObject
        val basic = checkF5(null, facts, slots)
        val invalid = listOf(
            "Thank you for renting with us. Thank you.",
            "Thank you for renting with us!",
            "Thank you for renting with 8.",
            "Thank you from {{SHOP}}.",
            "Thank you [today].",
            "Thank you from Pine Camera.",
            "Thank you for renting with us from your return kit today today today.",
            "**Thank you for renting with us.**",
            "Thank you for renting with us\n today.",
            "Thankyou for renting with us.",
        )
        for (body in invalid) {
            assertEquals(basic.copy(reason = "wording"), checkF5(buildJsonObject { put("body", body) }, facts, slots))
        }
    }

    @Test fun builtInPacketReadsChangedSharedWords() {
        val read = Shared.reader
        Shared.reader = { path ->
            if (path == "tables/strings.domain.en.json") JsonObject(
                Json.parseToJsonElement(read(path)).jsonObject + ("packet.counts" to JsonPrimitive("Counts from table: {back}"))
            ).toString() else read(path)
        }
        val packet = checkF5(null, fixture.getValue("facts").jsonObject, fixture.getValue("slots").jsonObject)
        assertContains(packet.body, "Counts from table: 11")
        assertContains(packet.body, "Cap: 1 missing.")
        assertContains(packet.body, "Mark (unsure): Dent on tray 24")
    }
}
