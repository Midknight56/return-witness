package com.midknightltd.returnwitness.logic

data class KitChanges(val name: String? = null, val parts: List<Part>? = null)

private fun matchesVersion(kit: Kit, rental: Rental): Boolean =
    kit.kit_id == rental.kit_id && kit.version == rental.kit_version

fun kitForRental(kits: List<Kit>, rental: Rental): Kit? =
    kits.firstOrNull { matchesVersion(it, rental) }

fun editKit(kit: Kit, changes: KitChanges, rentals: List<Rental>, at: String): Kit {
    val parts = changes.parts ?: kit.parts
    val limits = ReturnRules
    require(parts.size in limits.returnLimit("part_count_min")..limits.returnLimit("part_count_max")) {
        "Kit part count is out of range"
    }
    val quantity = limits.returnLimit("part_qty_min")..limits.returnLimit("part_qty_max")
    for (part in parts) {
        require(part.qty in quantity) { "Part quantity is out of range" }
    }
    val name = changes.name ?: kit.name
    require(name.codePointLength() in limits.returnLimit("kit_name_min")..limits.returnLimit("kit_name_max")) {
        "Kit name length is out of range"
    }

    // A parts change always makes a new version: closed rentals keep the parts they were checked against, and the
    // Firestore rules refuse any parts change on an existing kit document. A name change is new only while in use.
    val partsChanged = parts != kit.parts
    val inUse = partsChanged || rentals.any { it.state != RentalState.CLOSED && matchesVersion(kit, it) }
    val version = if (inUse) kit.version + 1 else kit.version
    val revision = if (inUse) limits.returnLimit("kit_revision_min") else kit.revision + 1
    require(version <= limits.returnLimit("kit_version_max") && revision <= limits.returnLimit("kit_revision_max")) {
        "Kit version or revision is out of range"
    }

    return kit.copy(
        id = if (inUse) "${kit.kit_id}-v$version" else kit.id,
        version = version,
        name = name,
        parts = parts.map { it.copy(views = it.views.toList()) },
        created_at = if (inUse) at else kit.created_at,
        updated_at = at,
        revision = revision,
    )
}
