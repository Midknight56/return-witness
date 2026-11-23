package com.midknightltd.returnwitness.logic

import kotlinx.serialization.Serializable

@Serializable
data class CloseResult(val ok: Boolean, val reason: String)

fun closeGuard(rental: Rental): CloseResult {
    val signed = rental.signed
    if (!signed.out_staff.isNullOrEmpty() && !signed.out_renter.isNullOrEmpty() &&
        !signed.back_staff.isNullOrEmpty() && !signed.back_renter.isNullOrEmpty()
    ) {
        return CloseResult(true, "signed")
    }

    val reason = rental.close_reason
    if (reason != null && returnWord.containsMatchIn(reason)) {
        val min = ReturnRules.returnLimit("close_reason_min")
        val max = ReturnRules.returnLimit("close_reason_max")
        if (reason.codePointLength() in min..max) return CloseResult(true, "reason_provided")
    }
    return CloseResult(false, "signatures_or_reason_required")
}
