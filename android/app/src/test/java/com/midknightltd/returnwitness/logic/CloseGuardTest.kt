package com.midknightltd.returnwitness.logic

import kotlin.test.*

class CloseGuardTest {
    @BeforeTest fun install() = TestShared.install()

    @Test fun closeNeedsSignaturesOrAReason() {
        val rental = domainRecords().record<Rental>("rentals")
        val signed = rental.signed.copy(back_staff = rental.due_at, back_renter = rental.due_at)
        val expected = TestShared.fixture("logic/close_cases.json")
        assertEquals(expected.record<CloseResult>("signed"), closeGuard(rental.copy(signed = signed)))
        val missing = expected.record<CloseResult>("missing")
        for (incomplete in listOf(signed.copy(out_staff = null), signed.copy(out_renter = null),
            signed.copy(back_staff = null), signed.copy(back_renter = null))) {
            assertEquals(missing, closeGuard(rental.copy(signed = incomplete)))
        }
        for (reason in listOf("x", "x".repeat(200), "\uD83D\uDCDD".repeat(200))) {
            assertEquals(expected.record<CloseResult>("reason"), closeGuard(rental.copy(close_reason = reason)))
        }
        for (reason in listOf("", "  ", "\uFEFF", "x".repeat(201))) {
            assertEquals(missing, closeGuard(rental.copy(close_reason = reason)))
        }
    }
}
