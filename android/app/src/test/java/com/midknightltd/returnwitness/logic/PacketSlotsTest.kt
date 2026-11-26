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

    @Test fun thePromptAsksForBothSlots() {
        // A draft without {{SHOP}} and {{DATE}} is thrown away for the basic summary.
        assertContains(Shared.text("prompts/f5_packet.txt"), "Keep {{SHOP}} and {{DATE}} as slots in the body.")
    }

    @Test fun allSharedCases() {
        for (row in TestShared.cases(fixture, "cases")) {
            val name = row.getValue("name").jsonPrimitive.content
            val packet = checkF5(row["answer"], fixture.getValue("facts").jsonObject, fixture.getValue("slots").jsonObject)
            assertEquals(row["source"]?.jsonPrimitive?.content, packet.source, name)
            assertEquals(row["reason"]?.jsonPrimitive?.content, packet.reason, name)
            row["body"]?.let { assertEquals(it.jsonPrimitive.content, packet.body, name) }
        }
    }

    /** A sentence that repeats a mark may name only the mark's own part: the model put a mark on the missing part. */
    @Test fun aMarkStaysWithItsOwnPart() {
        for (group in TestShared.cases(fixture, "markCases")) {
            for (row in TestShared.cases(group, "cases")) {
                val packet = checkF5(row["answer"], group.getValue("facts").jsonObject, group.getValue("slots").jsonObject)
                val name = row.getValue("name").jsonPrimitive.content
                assertEquals(row["source"]?.jsonPrimitive?.content, packet.source, name)
                assertEquals(row["reason"]?.jsonPrimitive?.content, packet.reason, name)
            }
        }
    }

    @Test fun starterKitDrafts() {
        val failures = mutableListOf<String>()
        for (group in TestShared.cases(fixture, "returnCases")) {
            val facts = group.getValue("facts").jsonObject
            val slots = group.getValue("slots").jsonObject
            for (row in TestShared.cases(group, "cases")) {
                val answer = row.getValue("answer")
                val source = row.getValue("source").jsonPrimitive.content
                val reason = row["reason"]?.jsonPrimitive?.content
                val body = row["body"]?.jsonPrimitive?.content
                val packet = checkF5(answer, facts, slots)
                if (packet.source != source || packet.reason != reason || (body != null && packet.body != body)) {
                    val details = "${row["name"]}: facts=$facts slots=$slots draft=$answer expected=$source/$reason actual=$packet"
                    if (source == "model" && packet.source != "model") System.err.println(details)
                    failures.add(details)
                }
            }
        }
        assertTrue(failures.isEmpty(), failures.joinToString("\n"))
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
