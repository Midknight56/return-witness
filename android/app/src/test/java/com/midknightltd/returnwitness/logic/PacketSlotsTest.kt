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

    @Test fun allSharedCases() {
        for (row in TestShared.cases(fixture, "cases")) {
            val name = row.getValue("name").jsonPrimitive.content
            val packet = checkF5(row["answer"], fixture.getValue("facts").jsonObject, fixture.getValue("slots").jsonObject)
            assertEquals(row["source"]?.jsonPrimitive?.content, packet.source, name)
            assertEquals(row["reason"]?.jsonPrimitive?.content, packet.reason, name)
            row["body"]?.let { assertEquals(it.jsonPrimitive.content, packet.body, name) }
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
