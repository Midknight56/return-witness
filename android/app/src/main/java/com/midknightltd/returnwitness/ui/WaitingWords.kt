package com.midknightltd.returnwitness.ui

import com.midknightltd.returnwitness.data.Format

private fun waitMessageKey(online: Boolean, hasUser: Boolean, lastError: String?): String = when {
    !online -> "wait.signal"
    !hasUser && (lastError == null || lastError == "offline") -> "wait.sign_in"
    lastError == "offline" -> "wait.cloud_pending"
    else -> "ledger.waiting"
}

internal fun ledgerJobErrorWords(error: String, online: Boolean, hasUser: Boolean, nextTryAt: Long, now: Long): String =
    when (error) {
        "rate_limited" -> S("wait.cloud", "time" to Format.clock(if (nextTryAt > 0) nextTryAt else now))
        "offline" -> S(waitMessageKey(online, hasUser, error))
        else -> S("err.cloud_refused")
    }

internal fun comparisonWaitingWords(online: Boolean, hasUser: Boolean, lastError: String?): String =
    S(waitMessageKey(online, hasUser, lastError))
