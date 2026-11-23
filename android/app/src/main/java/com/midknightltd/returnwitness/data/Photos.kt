package com.midknightltd.returnwitness.data

internal const val MAX_EVIDENCE_BYTES = 4 * 1024 * 1024
private val evidenceKey = Regex("[a-f0-9]{8}-[a-f0-9]{4}-[a-f0-9]{4}-[a-f0-9]{4}-[a-f0-9]{12}")

internal fun evidencePath(id: String): String? =
    if (evidenceKey.matches(id)) "work/evidence/$id" else null

internal fun Core.saveEvidence(bytes: ByteArray): String? {
    if (bytes.isEmpty() || bytes.size > MAX_EVIDENCE_BYTES) return null
    val id = newId()
    return runCatching {
        env.store.putFile(checkNotNull(evidencePath(id)), bytes)
        id
    }.getOrNull()
}

internal fun Core.readEvidence(id: String?): ByteArray? =
    id?.let(::evidencePath)?.let(env.store::getFile)

internal fun Core.removeEvidence(id: String) {
    evidencePath(id)?.let(env.store::deleteFile)
}
