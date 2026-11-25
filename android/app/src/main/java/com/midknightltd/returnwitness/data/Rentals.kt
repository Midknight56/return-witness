package com.midknightltd.returnwitness.data

import com.midknightltd.returnwitness.logic.*
import java.time.LocalDate
import kotlinx.serialization.json.*

private inline fun <reified T> jsonRow(value: T): JsonObject =
    StoreJson.encodeToJsonElement(value).jsonObject

private inline fun <reified T> Workspace.row(key: String): T? =
    domainRecords[key]?.let { runCatching { StoreJson.decodeFromJsonElement<T>(it) }.getOrNull() }

private inline fun <reified T> Workspace.rows(prefix: String): List<T> =
    domainRecords.keys.filter { it.startsWith(prefix) && '/' !in it.removePrefix(prefix) }.mapNotNull(::row)

private const val SHOP = "settings/shop"
private fun rentalKey(rental: String) = "rentals/$rental"
private fun childKey(rental: String, type: String, child: String = "") = "${rentalKey(rental)}/$type/$child"

internal fun Workspace.shopSettings(): Settings? = row(SHOP)
internal fun Workspace.allKits(): List<Kit> = rows("kits/")
internal fun Workspace.latestKits(): List<Kit> =
    allKits().groupBy(Kit::kit_id).values.map { versions -> versions.maxBy { it.version } }.sortedBy { it.name.lowercase() }

internal fun Workspace.rentals(): List<Rental> = rows("rentals/")
private fun Workspace.rental(id: String): Rental? = row(rentalKey(id))
internal fun Workspace.observations(id: String): List<Observation> = rows(childKey(id, "observations"))
internal fun Workspace.marks(id: String): List<Mark> = rows(childKey(id, "marks"))
internal fun Workspace.revisions(id: String): List<Revision> = rows(childKey(id, "revisions"))

internal fun Core.rental(id: String) = workspace.value.rental(id)
internal fun Core.rentalKit(rental: Rental): Kit? = kitForRental(workspace.value.allKits(), rental)
internal fun Core.rentalMarks(id: String) = workspace.value.marks(id)
internal fun Core.returnCount(id: String): ReturnCount? {
    val snapshot = workspace.value
    val rental = snapshot.rental(id) ?: return null
    val kit = kitForRental(snapshot.allKits(), rental) ?: return null
    return countReturn(kit, rental, snapshot.observations(id), snapshot.revisions(id))
}

private fun Core.storeRows(snapshot: Workspace, rows: Map<String, JsonObject>): Boolean = save({ current ->
    if (current.record?.id != snapshot.record?.id || current.domainRecords != snapshot.domainRecords) null
    else current.copy(domainRecords = current.domainRecords + rows)
}, *rows.keys.toTypedArray())

internal fun Core.createShop(name: String, kitName: String, partLabel: String): Boolean =
    logged("workspace_create", result = { if (it) "success" else "failed" }) {
        val clean = name.trim()
        if (clean.codePointLength() !in 1..60) return@logged false
        val at = now()
        val kit = newKit(kitName.trim(), listOf(Part(newId(), partLabel.trim(), 1, null,
            listOf(View.FRONT, View.BACK, View.LABEL))), at)
        val settings = Settings("shop", clean, at, at, 1)
        val records = mapOf(SHOP to jsonRow(settings), "kits/${kit.id}" to jsonRow(kit))
        val saved = save({ current ->
            if (current.record != null) null else current.copy(
                record = WorkspaceRecord(newId(), name = clean, createdAt = at, updatedAt = at),
                tourDone = true,
                domainRecords = records,
            )
        }, "workspace", *records.keys.toTypedArray())
        if (saved) telemetry.log("workspace_create")
        saved
    }

private fun Core.newKit(name: String, parts: List<Part>, at: String): Kit {
    val id = newId()
    return Kit("$id-v1", id, name, 1, parts, at, at, 1)
}

internal fun Core.saveKit(id: String?, name: String, parts: List<Part>): Kit? {
    val snapshot = workspace.value
    val clean = name.trim()
    if (clean.isEmpty() || parts.map { it.part_id }.distinct().size != parts.size) return null
    val old = id?.let { chosen -> snapshot.latestKits().find { it.id == chosen } }
    if (id != null && old == null) return null
    val at = now()
    val next = when {
        old == null -> newKit(clean, parts, at)
        old.name == clean && old.parts == parts -> return old
        else -> runCatching { editKit(old, KitChanges(clean, parts), snapshot.rentals(), at) }.getOrNull() ?: return null
    }
    if (!storeRows(snapshot, mapOf("kits/${next.id}" to jsonRow(next)))) return null
    telemetry.log("kit_save")
    return next
}

internal fun Core.openRental(kitId: String, due: String, name: String? = null, contact: String? = null): Rental? {
    val snapshot = workspace.value
    val kit = snapshot.latestKits().find { it.id == kitId } ?: return null
    val date = runCatching { LocalDate.parse(due.trim()) }.getOrNull() ?: return null
    if (date.toString() < today()) return null
    val at = now()
    val rental = Rental(newId(), kit.kit_id, kit.version, at, stampFormatter.format(date.atTime(23, 59, 59).atZone(java.time.ZoneId.systemDefault()).toInstant()), null,
        RentalState.OUT, Signed(null, null, null, null), null, null, at, at, 1,
        name?.trim()?.takeIf { it.isNotEmpty() }?.take(80), contact?.trim()?.takeIf { it.isNotEmpty() }?.take(120))
    if (!storeRows(snapshot, mapOf(rentalKey(rental.id) to jsonRow(rental)))) return null
    telemetry.log("rental_open")
    return rental
}

private fun Core.saveRental(snapshot: Workspace, next: Rental): Boolean =
    storeRows(snapshot, mapOf(rentalKey(next.id) to jsonRow(next)))

internal fun Core.beginReturn(id: String): Boolean {
    val snapshot = workspace.value
    val rental = snapshot.rental(id) ?: return false
    return when (rental.state) {
        RentalState.BACK -> true
        RentalState.CLOSED -> false
        RentalState.OUT -> {
            val at = now()
            saveRental(snapshot, rental.copy(state = RentalState.BACK, back_at = at, updated_at = at, revision = rental.revision + 1))
        }
    }
}

internal fun Core.closeRental(id: String, reason: String): CloseResult {
    val rejected = CloseResult(false, "signatures_or_reason_required")
    val snapshot = workspace.value
    val rental = snapshot.rental(id) ?: return rejected
    if (rental.state == RentalState.CLOSED) return closeGuard(rental)
    if (rental.state != RentalState.BACK) return rejected
    val candidate = rental.copy(close_reason = reason.trim().ifEmpty { null })
    val check = closeGuard(candidate)
    if (!check.ok) return check
    val next = candidate.copy(state = RentalState.CLOSED, updated_at = now(), revision = rental.revision + 1)
    if (!saveRental(snapshot, next)) return rejected
    telemetry.log("close", mapOf("outcome" to if (check.reason == "signed") "signed" else "reason"))
    return check
}

internal fun Core.sign(id: String, phase: Phase, staff: Boolean, strokes: ByteArray): Boolean {
    val snapshot = workspace.value
    val rental = snapshot.rental(id) ?: return false
    if (rental.state == RentalState.CLOSED || (phase == Phase.BACK && rental.state != RentalState.BACK)) return false
    val drawing = saveEvidence(strokes) ?: return false
    val at = now()
    val next = when (phase) {
        Phase.OUT -> if (staff) rental.copy(signed = rental.signed.copy(out_staff = at), signature_out_staff = drawing)
            else rental.copy(signed = rental.signed.copy(out_renter = at), signature_out_renter = drawing)
        Phase.BACK -> if (staff) rental.copy(signed = rental.signed.copy(back_staff = at), signature_back_staff = drawing)
            else rental.copy(signed = rental.signed.copy(back_renter = at), signature_back_renter = drawing)
    }
    if (!saveRental(snapshot, next.copy(updated_at = at, revision = rental.revision + 1))) {
        removeEvidence(drawing)
        return false
    }
    telemetry.log("sign")
    return true
}

internal data class CapturedMark(val partId: String, val mark: ProposedMark)

internal fun Core.confirm(
    id: String,
    phase: Phase,
    partId: String,
    view: View,
    fields: ConfirmedObservation,
    marks: List<ProposedMark> = emptyList(),
    photo: String? = null,
    proposal: PictureProposal? = null,
    pickedMarks: List<CapturedMark> = emptyList(),
    skipped: Boolean = false,
    observed: Observation? = null,
): Observation? {
    val snapshot = workspace.value
    val rental = snapshot.rental(id) ?: return null
    if ((phase == Phase.OUT && rental.state != RentalState.OUT) ||
        (phase == Phase.BACK && rental.state != RentalState.BACK)) return null
    val kit = kitForRental(snapshot.allKits(), rental) ?: return null
    if (kit.parts.none { it.part_id == partId && view in it.views }) return null
    if (photo != null && readEvidence(photo) == null) return null
    val at = now()
    val observations = snapshot.observations(id)
    val previous = observations.filter {
        it.phase == phase && it.part_id == partId && it.view == view
    }.maxByOrNull { it.at }
    if (observed != null && observed != previous) return null
    val changes = linkedMapOf<String, JsonObject>()
    val record = runCatching {
        validateConfirmedCount(fields)
        if (previous == null || previous.confirmed == null) {
            Observation(previous?.id ?: newId(), id, phase, partId, view, proposal?.value, fields,
                proposal?.side ?: Side.TYPED, proposal?.model, at, previous?.created_at ?: at, at,
                (previous?.revision ?: 0) + 1, photo ?: previous?.photo_local_id)
        } else {
            var next: Observation = previous
            fun edit(field: String, value: Any) {
                val result = editConfirmedField(next, emptyList(), field, value, newId(), at)
                next = result.record
                for (rev in result.revisions) changes[childKey(id, "revisions", rev.id)] = jsonRow(rev)
            }
            edit("label_text", fields.label_text)
            edit("note", fields.note)
            // Keep each intermediate value valid when present and count both change.
            if (fields.present) edit("present", true)
            edit("count", fields.count)
            if (!fields.present) edit("present", false)
            next.copy(
                photo_local_id = photo ?: previous.photo_local_id,
                proposed = proposal?.value ?: previous.proposed,
                side = proposal?.side ?: previous.side,
                model = proposal?.model ?: previous.model,
                at = at,
                updated_at = at,
                revision = previous.revision + 1,
            )
        }
    }.getOrNull() ?: return null
    changes[childKey(id, "observations", record.id)] = jsonRow(record)
    val wasSkipped = previous?.let(snapshot::skipReason).orEmpty()
    val skipReason = if (skipped) fields.note else ""
    if (wasSkipped != skipReason) {
        val rev = Revision(newId(), id, record.id, "skipped", wasSkipped, skipReason, RevisionAuthor.STAFF, at)
        changes[childKey(id, "revisions", rev.id)] = jsonRow(rev)
    }
    val candidates = marks.map { CapturedMark(partId, it) } + pickedMarks
    val existing = snapshot.marks(id).map { Triple(it.part_id, it.text, it.first_seen) }.toMutableSet()
    for ((markPart, mark) in candidates) {
        val clean = mark.text.trim()
        if (clean.isEmpty() || kit.parts.none { it.part_id == markPart } || !existing.add(Triple(markPart, clean, phase))) continue
        val row = createMark(MarkFields(newId(), id, markPart, clean, mark.kind, phase, record.id, at, at, 1))
        changes[childKey(id, "marks", row.id)] = jsonRow(row)
    }
    if (!storeRows(snapshot, changes)) return null
    telemetry.log("capture", mapOf("phase" to phase.name.lowercase(), "source" to if (record.photo_local_id == null) "typed" else "photo",
        "outcome" to if (skipped) "skipped" else "confirmed"))
    return record
}

internal fun Workspace.skipReason(observation: Observation): String =
    revisions(observation.rental_id).filter { it.target == observation.id && it.field == "skipped" }
        .maxByOrNull { it.at }?.new.orEmpty()

internal fun Core.markFound(id: String, part: Part, note: String): Boolean {
    if (note.isBlank()) return false
    val latest = workspace.value.observations(id).filter { it.part_id == part.part_id && it.phase == Phase.BACK && it.confirmed != null }
        .maxByOrNull { it.at }
    val count = (latest?.confirmed?.count ?: 0) + 1
    if (count > part.qty) return false
    return confirm(id, Phase.BACK, part.part_id, latest?.view ?: part.views.first(),
        ConfirmedObservation(latest?.confirmed?.label_text.orEmpty(), note.trim(), true, count), observed = latest) != null
}

internal fun Workspace.markReviewNote(mark: Mark): String =
    revisions(mark.rental_id).filter { it.target == mark.id && it.field == "note" }.maxByOrNull { it.at }?.new.orEmpty()

internal fun Core.reviewMark(id: String, markId: String, status: MarkStatus, note: String): Boolean {
    val snapshot = workspace.value
    val rental = snapshot.rental(id) ?: return false
    val mark = snapshot.marks(id).find { it.id == markId } ?: return false
    if (rental.state != RentalState.BACK || mark.first_seen != Phase.BACK) return false
    val before = snapshot.markReviewNote(mark)
    val after = note.trim()
    val at = now()
    val changes = linkedMapOf<String, JsonObject>()
    if (status != mark.status) {
        val next = JsonObject(jsonRow(setMarkStatus(mark, status, "person")) +
            ("revision" to JsonPrimitive(mark.revision + 1)) + ("updated_at" to JsonPrimitive(at)))
        changes[childKey(id, "marks", markId)] = next
        val rev = Revision(newId(), id, markId, "status", mark.status.name, status.name, RevisionAuthor.STAFF, at)
        changes[childKey(id, "revisions", rev.id)] = jsonRow(rev)
    }
    if (before != after) {
        val rev = Revision(newId(), id, markId, "note", before, after, RevisionAuthor.STAFF, at)
        changes[childKey(id, "revisions", rev.id)] = jsonRow(rev)
    }
    if (changes.isEmpty()) return true
    if (!storeRows(snapshot, changes)) return false
    telemetry.log("mark_set", mapOf("status" to status.name))
    return true
}

internal fun Core.addComparisonMarks(rentalId: String, suggestions: List<ComparedMark>): Boolean {
    val snapshot = workspace.value
    val rental = snapshot.rental(rentalId) ?: return false
    if (rental.state != RentalState.BACK) return false
    val at = now()
    val revisions = snapshot.observations(rentalId).associateBy { it.id }
    val seen = snapshot.marks(rentalId).filter { it.first_seen == Phase.BACK }
        .map { it.part_id to it.text }.toMutableSet()
    val rows = buildMap {
        for ((observation, proposed) in suggestions) {
            if (observation.phase != Phase.BACK || observation != revisions[observation.id] ||
                !seen.add(observation.part_id to proposed.text)) continue
            val mark = createMark(MarkFields(newId(), rentalId, observation.part_id, proposed.text,
                proposed.kind, Phase.BACK, observation.id, at, at, 1))
            put(childKey(rentalId, "marks", mark.id), jsonRow(mark))
        }
    }
    return rows.isEmpty() || storeRows(snapshot, rows)
}
