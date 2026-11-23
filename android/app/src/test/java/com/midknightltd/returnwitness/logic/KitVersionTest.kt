package com.midknightltd.returnwitness.logic

import kotlinx.serialization.json.*
import kotlin.test.*

class KitVersionTest {
    @BeforeTest fun install() = TestShared.install()

    @Test fun openRentalsKeepTheirKitVersion() {
        val records = domainRecords()
        val kit = records.record<Kit>("kits")
        val rental = records.record<Rental>("rentals")
        val golden = TestShared.fixture("logic/kit_version_cases.json")
        val expectedNew = golden.obj("new_version")
        for (state in listOf(RentalState.OUT, RentalState.BACK)) {
            val open = rental.copy(state = state)
            val newer = editKit(kit, KitChanges(name = expectedNew.text("name")), listOf(open), rental.due_at)
            assertEquals(JsonObject(records.obj("kits") + expectedNew), Json.encodeToJsonElement(newer))
            assertSame(kit, kitForRental(listOf(newer, kit), open))
            assertNull(kitForRental(listOf(newer), open))
        }
        val expectedSame = golden.obj("same_version")
        val same = editKit(kit, KitChanges(name = expectedSame.text("name")), listOf(
            rental.copy(state = RentalState.CLOSED), rental.copy(kit_id = "another-kit"),
            rental.copy(kit_version = 2),
        ), rental.due_at)
        assertEquals(JsonObject(records.obj("kits") + expectedSame), Json.encodeToJsonElement(same))
    }

    @Test fun anyPartsChangeMakesANewVersion() {
        val records = domainRecords()
        val kit = records.record<Kit>("kits")
        val rental = records.record<Rental>("rentals")
        val closed = rental.copy(state = RentalState.CLOSED)
        val parts = listOf(kit.parts[0].copy(asset_tag = "TAG-NEW")) + kit.parts.drop(1)
        for (rentals in listOf(emptyList(), listOf(closed))) {
            val newer = editKit(kit, KitChanges(parts = parts), rentals, rental.due_at)
            assertEquals(kit.version + 1, newer.version)
            assertEquals("${kit.kit_id}-v${kit.version + 1}", newer.id)
            assertEquals("TAG-NEW", newer.parts[0].asset_tag)
        }
        assertSame(kit, kitForRental(listOf(editKit(kit, KitChanges(parts = parts), listOf(closed), rental.due_at), kit), closed))
        val same = editKit(kit, KitChanges(parts = kit.parts.map { it.copy() }), emptyList(), rental.due_at)
        assertEquals(kit.version, same.version)
    }

    @Test fun invalidPartsAreRejected() {
        val kit = domainRecords().record<Kit>("kits")
        val part = kit.parts.first()
        val tooMany = List(61) { part.copy(part_id = "part-$it") }
        for (parts in listOf(emptyList(), tooMany, listOf(part.copy(qty = -1)), listOf(part.copy(qty = 100)))) {
            assertFailsWith<IllegalArgumentException> {
                editKit(kit, KitChanges(parts = parts), emptyList(), kit.updated_at)
            }
        }
    }
}
