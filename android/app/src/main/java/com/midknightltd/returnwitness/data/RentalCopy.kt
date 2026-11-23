package com.midknightltd.returnwitness.data

import java.security.MessageDigest
import java.util.Base64
import kotlinx.serialization.Serializable
import kotlinx.serialization.encodeToString
import kotlinx.serialization.json.JsonObject
import kotlinx.serialization.json.JsonPrimitive

internal const val RENTAL_COPY_MAX = 96 * 1024 * 1024

@Serializable
internal data class RentalCopy(
    val records: Map<String, JsonObject>,
    val evidence: Map<String, String>,
)

private val evidenceFields = setOf(
    "photo_local_id", "image", "picture", "signature", "signature_out_staff", "signature_out_renter",
    "signature_back_staff", "signature_back_renter",
)

private fun evidenceIds(rows: Map<String, JsonObject>) = rows.values.asSequence()
    .flatMap { it.asSequence() }
    .filter { (key, value) -> key in evidenceFields && value is JsonPrimitive && value.isString }
    .map { (_, value) -> (value as JsonPrimitive).content }
    .toSortedSet()

internal fun Core.makeRentalCopy(snapshot: Workspace): RentalCopy? {
    if (snapshot.domainRecords.isEmpty()) return null
    var rawSize = 0L
    val evidence = evidenceIds(snapshot.domainRecords).associateWith { id ->
        val bytes = checkNotNull(readEvidence(id))
        rawSize += bytes.size
        require(rawSize <= RENTAL_COPY_MAX * 3L / 4)
        Base64.getEncoder().encodeToString(bytes)
    }
    return RentalCopy(snapshot.domainRecords.toSortedMap(), evidence)
}

internal fun rentalCopyHash(record: WorkspaceRecord, madeOn: String, payload: RentalCopy): String {
    val body = listOf(madeOn, StoreJson.encodeToString(record), StoreJson.encodeToString(payload)).joinToString("\n")
    return MessageDigest.getInstance("SHA-256").digest(body.toByteArray()).joinToString("") { "%02x".format(it) }
}

internal fun RentalCopy.checkedEvidence(workspaceId: String): Map<String, ByteArray> {
    val domain = DomainSync.config()
    for ((key, row) in records) {
        val shape = requireNotNull(domain.target("users/device/workspaces/$workspaceId/$key"))
        require(shape.collection != null && domain.allows(shape, domain.body(shape, row)))
        require(key.substringAfterLast('/') == (row["id"] as JsonPrimitive).content)
        val parent = key.substringBeforeLast('/').substringBeforeLast('/', "")
        if (parent.isNotEmpty()) {
            require(parent in records)
            require(row["rental_id"] == JsonPrimitive(parent.substringAfterLast('/')))
        }
    }
    require(evidence.keys == evidenceIds(records))
    val decoder = Base64.getDecoder()
    return evidence.mapValues { (id, encoded) ->
        require(evidencePath(id) != null)
        require(encoded.length <= ((MAX_EVIDENCE_BYTES + 2) / 3) * 4)
        decoder.decode(encoded).also { require(it.size in 1..MAX_EVIDENCE_BYTES) }
    }
}

internal fun Core.importEvidence(evidence: Map<String, ByteArray>, archive: () -> String): String {
    val inserts = evidence.filter { (id, bytes) ->
        val existing = readEvidence(id)
        require(existing == null || existing.contentEquals(bytes))
        existing == null
    }
    val written = mutableListOf<String>()
    try {
        for ((id, bytes) in inserts) {
            env.store.putFile(checkNotNull(evidencePath(id)), bytes)
            written += id
        }
        return archive()
    } catch (error: Exception) {
        written.forEach(::removeEvidence)
        throw error
    }
}
