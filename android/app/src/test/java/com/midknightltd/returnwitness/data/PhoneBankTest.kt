package com.midknightltd.returnwitness.data

import android.graphics.Bitmap
import com.midknightltd.hybridkit.core.Mode
import com.midknightltd.hybridkit.fake.FakeAnswer
import com.midknightltd.hybridkit.fake.FakeWorld
import com.midknightltd.hybridkit.gate.DeviceStatus
import com.midknightltd.returnwitness.debug.DebugWorld
import com.midknightltd.returnwitness.debug.FakeDeviceControl
import com.midknightltd.returnwitness.logic.*
import kotlinx.coroutines.test.runTest
import kotlinx.serialization.json.*
import org.junit.Before
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.ParameterizedRobolectricTestRunner
import kotlin.test.*

@RunWith(ParameterizedRobolectricTestRunner::class)
class PhoneBankTest(private val name: String, private val read: String, private val row: JsonObject) {
    @Before fun install() { TestShared.install(); Shared.clear() }

    @Test fun replaysPhoneAnswer() = runTest {
        val feature = reads.getValue(read)
        val raw = row.getValue("raw").jsonArray
        val world = DebugWorld(backgroundScope, device = FakeDeviceControl(DeviceStatus.AVAILABLE),
            world = FakeWorld(online = false, deviceAvailable = true), online = false,
            answers = raw.map { FakeAnswer(feature, text = it.jsonPrimitive.content, times = 1, onSide = "device") })
        val core = world.core
        core.gate.refresh()
        val input = row.getValue("input").jsonObject
        val result = when (read) {
            "notemarks" -> replayNote(core, input)
            "compare" -> replayCompare(core, input)
            "picture" -> replayPicture(core, input)
            "closing" -> replayClosing(core, raw.size)
            else -> error("Unknown read: $read")
        }
        assertEquals(List(raw.size) { feature }, world.engine.calls.map { it.spec.feature }, name)
        assertTrue(world.engine.calls.all { it.spec.mode == Mode.ONLY_ON_DEVICE }, name)
        assertEquals(row.getValue("expect"), result, name)
    }

    private suspend fun replayNote(core: Core, input: JsonObject): JsonObject {
        val parts = input.getValue("parts").jsonArray.map { it.jsonPrimitive.content }
        val notices = mutableListOf<String>()
        val marks = core.noteMarks(input.text("note"), parts, input["current"]?.jsonPrimitive?.content) {
            notices.addAll(it)
        }
        return buildJsonObject {
            put("marks", buildJsonArray {
                for (row in marks) {
                    assertEquals(Side.DEVICE, row.side)
                    add(buildJsonObject {
                        put("part_label", row.partLabel)
                        put("text", row.mark.text)
                        put("kind", StoreJson.encodeToJsonElement(row.mark.kind))
                        put("needs_pick", row.needsPick)
                    })
                }
            })
            put("notices", StoreJson.encodeToJsonElement(notices))
        }
    }

    private suspend fun replayCompare(core: Core, input: JsonObject): JsonObject {
        val rental = core.testRental()
        val part = assertNotNull(core.rentalKit(rental)).parts.single()
        fun confirm(phase: Phase, field: String) = assertNotNull(core.confirm(rental.id,
            phase, part.part_id, View.FRONT, ConfirmedObservation("", input.text(field), true, 1)))
        val out = confirm(Phase.OUT, "out")
        assertTrue(core.beginReturn(rental.id))
        val back = confirm(Phase.BACK, "back")
        val notices = mutableListOf<String>()
        var side: Side? = null
        val saved = core.comparePart(rental.id, ObservationPair(part.part_id, View.FRONT, out, back),
            report = { notices.addAll(it) }, answered = { side = it })
        if (side != null) {
            assertEquals(Side.DEVICE, side)
            assertTrue(saved, "The checked comparison could not save its result")
        }
        return buildJsonObject {
            put("answered", side != null)
            put("changes", buildJsonArray {
                for (mark in core.rentalMarks(rental.id)) {
                    add(buildJsonObject {
                        put("quote", mark.text)
                        put("kind", StoreJson.encodeToJsonElement(mark.kind))
                        put("status", mark.status.name)
                    })
                }
            })
            put("notices", StoreJson.encodeToJsonElement(notices))
        }
    }

    private suspend fun replayPicture(core: Core, input: JsonObject): JsonObject {
        val bitmap = Bitmap.createBitmap(4, 4, Bitmap.Config.ARGB_8888)
        val got = try {
            core.pictureProposal(input.text("part_label"), bitmap, bitmap.byteCount)
        } finally {
            bitmap.recycle()
        }
        if (got != null) assertEquals(Side.DEVICE, got.side)
        val proposal = got?.takeIf { it.hasProposal }?.value
        return buildJsonObject {
            put("proposal", proposal?.let { StoreJson.encodeToJsonElement(it) } ?: JsonNull)
            put("notices", StoreJson.encodeToJsonElement(got?.notices.orEmpty()))
            put("blank_label", got?.blankLabel ?: false)
        }
    }

    private suspend fun replayClosing(core: Core, calls: Int): JsonArray {
        val rental = core.testRental()
        val basic = assertNotNull(core.builtinPacket(rental.id)).body
        return buildJsonArray {
            repeat(calls) {
                val packet = assertNotNull(core.writePacket(rental.id, deviceOnly = true))
                val closing = if (packet.source == "model") {
                    assertEquals(Side.DEVICE, packet.side)
                    assertTrue(packet.body.startsWith("$basic\n"))
                    packet.body.removePrefix("$basic\n")
                } else {
                    assertEquals(basic, packet.body)
                    null
                }
                add(buildJsonObject {
                    put("closing", closing?.let(::JsonPrimitive) ?: JsonNull)
                    put("reason", packet.reason?.let(::JsonPrimitive) ?: JsonNull)
                })
            }
        }
    }

    private fun JsonObject.text(key: String) = getValue(key).jsonPrimitive.content

    companion object {
        private val reads = mapOf("notemarks" to F2, "compare" to F3, "picture" to F1, "closing" to F5)

        @JvmStatic
        @ParameterizedRobolectricTestRunner.Parameters(name = "{0}")
        fun cases(): List<Array<Any>> = reads.keys.flatMap { read ->
            TestShared.cases(TestShared.fixture("phone-bank/$read.json"), "cases").mapIndexed { index, row ->
                arrayOf("$read ${row.getValue("id").jsonPrimitive.content} (bank row ${index + 1})", read, row)
            }
        }
    }
}
