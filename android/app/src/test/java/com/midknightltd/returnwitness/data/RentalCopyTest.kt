package com.midknightltd.returnwitness.data

import com.midknightltd.returnwitness.debug.DebugWorld
import com.midknightltd.returnwitness.logic.*
import kotlinx.coroutines.test.runTest
import org.junit.Before
import org.junit.Test
import kotlin.test.*

class RentalCopyTest {
    @Before fun setUp() { TestShared.install(); Shared.clear() }

    @Test fun copyCarriesRecordsPicturesAndSignaturesToFreshCore() = runTest {
        val source = DebugWorld(backgroundScope, online = false).core
        val rental = source.testRental()
        val part = assertNotNull(source.rentalKit(rental)).parts.single()
        val pixels = byteArrayOf(1, 2, 3)
        val drawing = byteArrayOf(4, 5, 6)
        val photo = assertNotNull(source.saveEvidence(pixels))
        assertNotNull(source.confirm(rental.id, Phase.OUT, part.part_id, View.FRONT,
            ConfirmedObservation("Tag", "Scratch", true, 1), photo = photo,
            marks = listOf(ProposedMark("Scratch", MarkKind.SCRATCH))))
        assertNotNull(source.confirm(rental.id, Phase.OUT, part.part_id, View.FRONT,
            ConfirmedObservation("Tag", "Scratch on back", true, 1)))
        assertTrue(source.sign(rental.id, Phase.OUT, true, drawing))
        val copy = source.buildCopy()

        val target = DebugWorld(backgroundScope, online = false).core
        val changed = copy.decodeToString().replace("Gear shop", "Other shop").toByteArray()
        assertEquals(RestoreOut.Bad, target.restoreCopy(changed.size.toLong()) { changed.inputStream() })
        val ready = assertIs<RestoreOut.Ready>(target.restoreCopy(copy.size.toLong()) { copy.inputStream() })
        assertTrue(target.openOlderWorkspace(ready.name))
        assertEquals(source.workspace.value.domainRecords, target.workspace.value.domainRecords)
        assertContentEquals(pixels, target.readEvidence(photo))
        assertContentEquals(drawing, target.readEvidence(assertNotNull(target.rental(rental.id)?.signature_out_staff)))
        assertTrue(target.workspace.value.domainRecords.keys.any { "/revisions/" in it })
    }
}
