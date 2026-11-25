package com.midknightltd.returnwitness.data

import com.midknightltd.hybridkit.ai.FirebaseEngine
import com.midknightltd.hybridkit.ai.InstanceSpec
import com.midknightltd.hybridkit.core.DeviceOption
import com.midknightltd.hybridkit.core.Mode
import com.midknightltd.returnwitness.debug.DebugWorld
import com.midknightltd.returnwitness.logic.Shared
import com.midknightltd.returnwitness.logic.TestShared
import kotlinx.coroutines.test.runTest
import org.junit.Before
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import kotlin.test.assertEquals

// Every JSON feature's answer schema reaches the cloud as a schema. The engine builds this config for every call,
// device ones too: on 25 Nov 2026 a $ref to ../domain_enums.json threw there, so F1 to F4 failed before any answer.
@RunWith(RobolectricTestRunner::class)
class CloudConfigTest {
    @Before fun setUp() { TestShared.install(); Shared.clear() }

    @Test fun everyJsonFeatureBuildsItsCloudSchema() = runTest {
        val core = DebugWorld(backgroundScope, online = false).core
        val missing = listOf(F1, F2, F3, F4, F5).mapNotNull { id ->
            val schema = core.router.feature(id).answerSchema ?: return@mapNotNull null
            val spec = InstanceSpec(id, Mode.ONLY_IN_CLOUD, "cloud-model", DeviceOption.STABLE, answerSchema = schema)
            val built = runCatching { FirebaseEngine.cloudConfig(spec).toBuilder().responseJsonSchema }
            if (built.getOrNull() == null) "$id: ${built.exceptionOrNull()?.message ?: "no cloud schema"}" else null
        }
        assertEquals(emptyList(), missing)
    }
}
