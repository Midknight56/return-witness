package com.midknightltd.returnwitness.logic

import kotlinx.serialization.SerialName
import kotlinx.serialization.Serializable

@Serializable
enum class Phase {
    @SerialName("out") OUT,
    @SerialName("back") BACK,
}

@Serializable
enum class View {
    @SerialName("front") FRONT,
    @SerialName("back") BACK,
    @SerialName("label") LABEL,
    @SerialName("other") OTHER,
}

@Serializable
enum class RentalState {
    @SerialName("out") OUT,
    @SerialName("back") BACK,
    @SerialName("closed") CLOSED,
}

@Serializable
enum class MarkKind {
    @SerialName("scratch") SCRATCH,
    @SerialName("dent") DENT,
    @SerialName("crack") CRACK,
    @SerialName("missing_piece") MISSING_PIECE,
    @SerialName("dirt") DIRT,
    @SerialName("other") OTHER,
}

@Serializable
enum class Side {
    @SerialName("device") DEVICE,
    @SerialName("cloud") CLOUD,
    @SerialName("typed") TYPED,
}

@Serializable
data class Part(
    val part_id: String,
    val label: String,
    val qty: Int,
    val asset_tag: String?,
    val views: List<View>,
)

@Serializable
data class Kit(
    val id: String,
    val kit_id: String,
    val name: String,
    val version: Int,
    val parts: List<Part>,
    val created_at: String,
    val updated_at: String,
    val revision: Int,
)

@Serializable
data class Counts(val expected: Int, val out: Int, val back: Int)

@Serializable
data class Signed(
    val out_staff: String?,
    val out_renter: String?,
    val back_staff: String?,
    val back_renter: String?,
)

@Serializable
data class Rental(
    val id: String,
    val kit_id: String,
    val kit_version: Int,
    val out_at: String,
    val due_at: String,
    val back_at: String?,
    val state: RentalState,
    val signed: Signed,
    val close_reason: String?,
    val counts: Counts?,
    val created_at: String,
    val updated_at: String,
    val revision: Int,
    val renter_name: String? = null,
    val renter_contact: String? = null,
    val signature: String? = null,
    val signature_out_staff: String? = null,
    val signature_out_renter: String? = null,
    val signature_back_staff: String? = null,
    val signature_back_renter: String? = null,
)

@Serializable
data class ProposedMark(val text: String, val kind: MarkKind)

@Serializable
data class ProposedObservation(
    val `object`: String,
    val label_text: String,
    val marks: List<ProposedMark>,
)

@Serializable
data class ConfirmedObservation(
    val label_text: String,
    val note: String,
    val present: Boolean,
    val count: Int,
)

@Serializable
data class Observation(
    val id: String,
    val rental_id: String,
    val phase: Phase,
    val part_id: String,
    val view: View,
    val proposed: ProposedObservation?,
    val confirmed: ConfirmedObservation?,
    val side: Side,
    val model: String?,
    val at: String,
    val created_at: String,
    val updated_at: String,
    val revision: Int,
    val photo_local_id: String? = null,
    val image: String? = null,
    val picture: String? = null,
)

@Serializable
enum class MarkStatus { known, new, unsure }

@Serializable
data class MarkFields(
    val id: String,
    val rental_id: String,
    val part_id: String,
    val text: String,
    val kind: MarkKind,
    val first_seen: Phase,
    val quote_from: String,
    val created_at: String,
    val updated_at: String,
    val revision: Int,
)

@Serializable
@ConsistentCopyVisibility
data class Mark private constructor(
    val id: String,
    val rental_id: String,
    val part_id: String,
    val text: String,
    val kind: MarkKind,
    val first_seen: Phase,
    val status: MarkStatus,
    val quote_from: String,
    val created_at: String,
    val updated_at: String,
    val revision: Int,
) {
    companion object {
        internal fun create(fields: MarkFields): Mark = with(fields) {
            Mark(id, rental_id, part_id, text, kind, first_seen, MarkStatus.unsure,
                quote_from, created_at, updated_at, revision)
        }
    }

    internal fun setMarkStatus(status: MarkStatus, actor: String): Mark {
        require(actor == "person") { "Mark status requires a person" }
        return copy(status = status)
    }
}

@Serializable
enum class RevisionAuthor {
    @SerialName("staff") STAFF,
}

@Serializable
data class Revision(
    val id: String,
    val rental_id: String,
    val target: String,
    val field: String,
    val old: String,
    val new: String,
    val by: RevisionAuthor,
    val at: String,
)

@Serializable
data class Settings(
    val id: String,
    val shop_name: String,
    val created_at: String,
    val updated_at: String,
    val revision: Int,
)
