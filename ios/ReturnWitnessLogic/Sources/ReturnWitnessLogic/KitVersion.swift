func matchesVersion(_ kit: Kit, _ rental: Rental) -> Bool {
  kit.kitId == rental.kitId && kit.version == rental.kitVersion
}

public func kitForRental(_ kits: [Kit], rental: Rental) -> Kit? {
  kits.first { matchesVersion($0, rental) }
}

public func editKit(
  _ kit: Kit, name: String? = nil, parts: [Part]? = nil, rentals: [Rental], at: String, rules: ReturnRules
) throws -> Kit {
  let parts = parts ?? kit.parts
  guard (rules[.partCountMin]...rules[.partCountMax]).contains(parts.count) else {
    throw LogicError.invalidPartCount
  }
  let quantity = rules[.partQtyMin]...rules[.partQtyMax]
  guard parts.allSatisfy({ quantity.contains($0.qty) }) else { throw LogicError.invalidPartQuantity }

  let name = name ?? kit.name
  guard (rules[.kitNameMin]...rules[.kitNameMax]).contains(name.unicodeScalars.count) else {
    throw LogicError.invalidKitName
  }

  // Closed rentals retain their parts. A name change needs a new version only while the kit is in use.
  let partsChanged = !parts.elementsEqual(kit.parts, by: samePart)
  let inUse = partsChanged || rentals.contains { $0.state != .closed && matchesVersion(kit, $0) }
  guard inUse ? kit.version < rules[.kitVersionMax] : kit.revision < rules[.kitRevisionMax],
        kit.version <= rules[.kitVersionMax] else { throw LogicError.invalidKitVersionOrRevision }

  var updated = kit
  updated.name = name
  updated.parts = parts
  updated.updatedAt = at
  if inUse {
    updated.version += 1
    updated.id = "\(kit.kitId)-v\(updated.version)"
    updated.createdAt = at
    updated.revision = rules[.kitRevisionMin]
  } else {
    updated.revision += 1
  }
  return updated
}

private func samePart(_ left: Part, _ right: Part) -> Bool {
  left.partId.utf8.elementsEqual(right.partId.utf8)
    && left.label.utf8.elementsEqual(right.label.utf8)
    && left.qty == right.qty
    && left.assetTag?.utf8.map { $0 } == right.assetTag?.utf8.map { $0 }
    && left.views == right.views
}
