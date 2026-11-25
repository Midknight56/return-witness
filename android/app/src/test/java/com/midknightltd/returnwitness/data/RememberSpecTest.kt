package com.midknightltd.returnwitness.data

import com.midknightltd.returnwitness.debug.DebugWorld
import com.midknightltd.returnwitness.logic.Shared
import com.midknightltd.returnwitness.logic.TestShared
import kotlinx.coroutines.test.runTest
import org.junit.Before
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import kotlin.test.assertEquals

// The build spec names no "do not ask again" for any feature, and F4 (compare the whole kit) is queued: a standing
// yes would let a queued job send without the sheet. So every feature asks each time.
@RunWith(RobolectricTestRunner::class)
class RememberSpecTest {
    @Before fun setUp() { TestShared.install(); Shared.clear() }

    @Test fun everyFeatureAsksEachTime() = runTest {
        val core = DebugWorld(backgroundScope, online = false).core
        val allowed = listOf(F1, F2, F3, F4, F5, MODEL_TEST).filter { core.whatGoesUp.canRemember(it) }
        assertEquals(emptyList(), allowed)
    }
}
