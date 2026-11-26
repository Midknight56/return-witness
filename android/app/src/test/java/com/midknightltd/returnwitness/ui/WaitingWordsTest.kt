package com.midknightltd.returnwitness.ui

import com.midknightltd.returnwitness.logic.TestShared
import kotlin.test.assertEquals
import kotlin.test.assertTrue
import org.junit.Before
import org.junit.Test

class WaitingWordsTest {
    @Before fun setUp() = TestShared.install()

    @Test fun ledgerUsesSignalAndSignInForOfflineErrorsAndKeepsQuotaTime() {
        assertEquals("Waiting for signal", ledgerJobErrorWords("offline", false, true, 0, 0))
        assertEquals("Still waiting for sign in.", ledgerJobErrorWords("offline", true, false, 0, 0))
        assertEquals("Waiting for the cloud.", ledgerJobErrorWords("offline", true, true, 0, 0))
        assertTrue(ledgerJobErrorWords("rate_limited", true, false, 1_000, 0).contains("Next try"))
    }

    @Test fun kitComparisonUsesSignalAndSignInForWaitingJobs() {
        assertEquals("Waiting for signal", comparisonWaitingWords(false, true, null))
        assertEquals("Still waiting for sign in.", comparisonWaitingWords(true, false, "offline"))
        assertEquals("Waiting for the cloud.", comparisonWaitingWords(true, true, "offline"))
        assertEquals("Waiting", comparisonWaitingWords(true, true, null))
    }
}
