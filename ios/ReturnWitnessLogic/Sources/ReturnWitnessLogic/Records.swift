public enum Phase: String, Codable, CaseIterable, Sendable { case out, back }
public enum View: String, Codable, CaseIterable, Sendable { case front, back, label, other }
public enum RentalState: String, Codable, CaseIterable, Sendable { case out, back, closed }
public enum MarkKind: String, Codable, CaseIterable, Sendable {
  case scratch, dent, crack
  case missingPiece = "missing_piece"
  case dirt, other
}
public enum MarkStatus: String, Codable, CaseIterable, Sendable { case known, new, unsure }
public enum Side: String, Codable, CaseIterable, Sendable { case device, cloud, typed }
public enum RevisionActor: String, Codable, CaseIterable, Sendable { case staff }
public enum SettingsId: String, Codable, CaseIterable, Sendable { case shop }

public struct Part: Codable, Equatable, Sendable {
  public var partId: String
  public var label: String
  public var qty: Int
  public var assetTag: String?
  public var views: [View]

  public init(partId: String, label: String, qty: Int, assetTag: String? = nil, views: [View]) {
    self.partId = partId
    self.label = label
    self.qty = qty
    self.assetTag = assetTag
    self.views = views
  }

  enum CodingKeys: String, CodingKey {
    case label, qty, views
    case partId = "part_id"
    case assetTag = "asset_tag"
  }

  public init(from decoder: Decoder) throws {
    let c = try decoder.container(keyedBy: CodingKeys.self)
    partId = try c.decode(String.self, forKey: .partId)
    label = try c.decode(String.self, forKey: .label)
    qty = try c.decode(Int.self, forKey: .qty)
    assetTag = try c.decode(String?.self, forKey: .assetTag)
    views = try c.decode([View].self, forKey: .views)
  }

  public func encode(to encoder: Encoder) throws {
    var c = encoder.container(keyedBy: CodingKeys.self)
    try c.encode(partId, forKey: .partId)
    try c.encode(label, forKey: .label)
    try c.encode(qty, forKey: .qty)
    try c.encode(assetTag, forKey: .assetTag)
    try c.encode(views, forKey: .views)
  }
}

public struct Kit: Codable, Equatable, Sendable {
  public var id: String
  public var kitId: String
  public var name: String
  public var version: Int
  public var parts: [Part]
  public var createdAt: String
  public var updatedAt: String
  public var revision: Int

  public init(
    id: String, kitId: String, name: String, version: Int, parts: [Part], createdAt: String,
    updatedAt: String, revision: Int
  ) {
    self.id = id
    self.kitId = kitId
    self.name = name
    self.version = version
    self.parts = parts
    self.createdAt = createdAt
    self.updatedAt = updatedAt
    self.revision = revision
  }

  enum CodingKeys: String, CodingKey {
    case id, name, version, parts, revision
    case kitId = "kit_id"
    case createdAt = "created_at"
    case updatedAt = "updated_at"
  }
}

public struct Counts: Codable, Equatable, Sendable {
  public var expected: Int
  public var out: Int
  public var back: Int

  public init(expected: Int, out: Int, back: Int) {
    self.expected = expected
    self.out = out
    self.back = back
  }
}

public struct Signed: Codable, Equatable, Sendable {
  public var outStaff: String?
  public var outRenter: String?
  public var backStaff: String?
  public var backRenter: String?

  public init(
    outStaff: String? = nil, outRenter: String? = nil, backStaff: String? = nil,
    backRenter: String? = nil
  ) {
    self.outStaff = outStaff
    self.outRenter = outRenter
    self.backStaff = backStaff
    self.backRenter = backRenter
  }

  enum CodingKeys: String, CodingKey {
    case outStaff = "out_staff"
    case outRenter = "out_renter"
    case backStaff = "back_staff"
    case backRenter = "back_renter"
  }

  public init(from decoder: Decoder) throws {
    let c = try decoder.container(keyedBy: CodingKeys.self)
    outStaff = try c.decode(String?.self, forKey: .outStaff)
    outRenter = try c.decode(String?.self, forKey: .outRenter)
    backStaff = try c.decode(String?.self, forKey: .backStaff)
    backRenter = try c.decode(String?.self, forKey: .backRenter)
  }

  public func encode(to encoder: Encoder) throws {
    var c = encoder.container(keyedBy: CodingKeys.self)
    try c.encode(outStaff, forKey: .outStaff)
    try c.encode(outRenter, forKey: .outRenter)
    try c.encode(backStaff, forKey: .backStaff)
    try c.encode(backRenter, forKey: .backRenter)
  }
}

public struct Rental: Codable, Equatable, Sendable {
  public var id: String
  public var kitId: String
  public var kitVersion: Int
  public var outAt: String
  public var dueAt: String
  public var backAt: String?
  public var state: RentalState
  public var signed: Signed
  public var closeReason: String?
  public var counts: [String: LogicJSON]?
  public var createdAt: String
  public var updatedAt: String
  public var revision: Int
  public var renterName: String?
  public var renterContact: String?
  public var signature: String?
  public var signatureOutStaff: String?
  public var signatureOutRenter: String?
  public var signatureBackStaff: String?
  public var signatureBackRenter: String?

  private var explicitNulls: Set<CodingKeys> = []

  public init(
    id: String, kitId: String, kitVersion: Int, outAt: String, dueAt: String, backAt: String? = nil,
    state: RentalState, signed: Signed, closeReason: String? = nil, counts: [String: LogicJSON]? = nil,
    createdAt: String, updatedAt: String, revision: Int, renterName: String? = nil,
    renterContact: String? = nil, signature: String? = nil, signatureOutStaff: String? = nil,
    signatureOutRenter: String? = nil, signatureBackStaff: String? = nil,
    signatureBackRenter: String? = nil
  ) {
    self.id = id
    self.kitId = kitId
    self.kitVersion = kitVersion
    self.outAt = outAt
    self.dueAt = dueAt
    self.backAt = backAt
    self.state = state
    self.signed = signed
    self.closeReason = closeReason
    self.counts = counts
    self.createdAt = createdAt
    self.updatedAt = updatedAt
    self.revision = revision
    self.renterName = renterName
    self.renterContact = renterContact
    self.signature = signature
    self.signatureOutStaff = signatureOutStaff
    self.signatureOutRenter = signatureOutRenter
    self.signatureBackStaff = signatureBackStaff
    self.signatureBackRenter = signatureBackRenter
  }

  enum CodingKeys: String, CodingKey {
    case id, state, signed, counts, revision, signature
    case kitId = "kit_id"
    case kitVersion = "kit_version"
    case outAt = "out_at"
    case dueAt = "due_at"
    case backAt = "back_at"
    case closeReason = "close_reason"
    case createdAt = "created_at"
    case updatedAt = "updated_at"
    case renterName = "renter_name"
    case renterContact = "renter_contact"
    case signatureOutStaff = "signature_out_staff"
    case signatureOutRenter = "signature_out_renter"
    case signatureBackStaff = "signature_back_staff"
    case signatureBackRenter = "signature_back_renter"
  }

  public init(from decoder: Decoder) throws {
    let c = try decoder.container(keyedBy: CodingKeys.self)
    id = try c.decode(String.self, forKey: .id)
    kitId = try c.decode(String.self, forKey: .kitId)
    kitVersion = try c.decode(Int.self, forKey: .kitVersion)
    outAt = try c.decode(String.self, forKey: .outAt)
    dueAt = try c.decode(String.self, forKey: .dueAt)
    backAt = try c.decode(String?.self, forKey: .backAt)
    state = try c.decode(RentalState.self, forKey: .state)
    signed = try c.decode(Signed.self, forKey: .signed)
    closeReason = try c.decode(String?.self, forKey: .closeReason)
    counts = try c.decode([String: LogicJSON]?.self, forKey: .counts)
    createdAt = try c.decode(String.self, forKey: .createdAt)
    updatedAt = try c.decode(String.self, forKey: .updatedAt)
    revision = try c.decode(Int.self, forKey: .revision)
    renterName = try c.decodeIfPresent(String.self, forKey: .renterName)
    renterContact = try c.decodeIfPresent(String.self, forKey: .renterContact)
    signature = try c.decodeIfPresent(String.self, forKey: .signature)
    signatureOutStaff = try c.decodeIfPresent(String.self, forKey: .signatureOutStaff)
    signatureOutRenter = try c.decodeIfPresent(String.self, forKey: .signatureOutRenter)
    signatureBackStaff = try c.decodeIfPresent(String.self, forKey: .signatureBackStaff)
    signatureBackRenter = try c.decodeIfPresent(String.self, forKey: .signatureBackRenter)
    explicitNulls = try nullFields([
      .renterName, .renterContact, .signature,
      .signatureOutStaff, .signatureOutRenter, .signatureBackStaff, .signatureBackRenter,
    ], in: c)
  }

  public func encode(to encoder: Encoder) throws {
    var c = encoder.container(keyedBy: CodingKeys.self)
    try c.encode(id, forKey: .id)
    try c.encode(kitId, forKey: .kitId)
    try c.encode(kitVersion, forKey: .kitVersion)
    try c.encode(outAt, forKey: .outAt)
    try c.encode(dueAt, forKey: .dueAt)
    try c.encode(backAt, forKey: .backAt)
    try c.encode(state, forKey: .state)
    try c.encode(signed, forKey: .signed)
    try c.encode(closeReason, forKey: .closeReason)
    try c.encode(counts, forKey: .counts)
    try c.encode(createdAt, forKey: .createdAt)
    try c.encode(updatedAt, forKey: .updatedAt)
    try c.encode(revision, forKey: .revision)
    try c.encodeLocalText(renterName, forKey: .renterName, explicitNulls: explicitNulls)
    try c.encodeLocalText(renterContact, forKey: .renterContact, explicitNulls: explicitNulls)
    try c.encodeLocalText(signature, forKey: .signature, explicitNulls: explicitNulls)
    try c.encodeLocalText(signatureOutStaff, forKey: .signatureOutStaff, explicitNulls: explicitNulls)
    try c.encodeLocalText(signatureOutRenter, forKey: .signatureOutRenter, explicitNulls: explicitNulls)
    try c.encodeLocalText(signatureBackStaff, forKey: .signatureBackStaff, explicitNulls: explicitNulls)
    try c.encodeLocalText(signatureBackRenter, forKey: .signatureBackRenter, explicitNulls: explicitNulls)
  }
}

public struct ProposedMark: Codable, Equatable, Sendable {
  public var text: String
  public var kind: MarkKind

  public init(text: String, kind: MarkKind) {
    self.text = text
    self.kind = kind
  }
}

public struct PictureProposal: Codable, Equatable, Sendable {
  public var object: String
  public var labelText: String
  public var marks: [ProposedMark]

  public init(object: String, labelText: String, marks: [ProposedMark]) {
    self.object = object
    self.labelText = labelText
    self.marks = marks
  }

  enum CodingKeys: String, CodingKey {
    case object, marks
    case labelText = "label_text"
  }
}

public struct ConfirmedObservation: Codable, Equatable, Sendable {
  public var labelText: String
  public var note: String
  public var present: Bool
  public var count: Int

  public init(labelText: String, note: String, present: Bool, count: Int) {
    self.labelText = labelText
    self.note = note
    self.present = present
    self.count = count
  }

  enum CodingKeys: String, CodingKey {
    case note, present, count
    case labelText = "label_text"
  }
}

public struct PartObservation: Codable, Equatable, Sendable {
  public var id: String
  public var rentalId: String
  public var phase: Phase
  public var partId: String
  public var view: View
  public var proposed: PictureProposal?
  public var confirmed: ConfirmedObservation
  public var side: Side
  public var model: String?
  public var at: String
  public var createdAt: String
  public var updatedAt: String
  public var revision: Int
  public var photoLocalId: String?
  public var image: String?
  public var picture: String?

  private var explicitNulls: Set<CodingKeys> = []

  public init(
    id: String, rentalId: String, phase: Phase, partId: String, view: View,
    proposed: PictureProposal? = nil, confirmed: ConfirmedObservation, side: Side, model: String? = nil,
    at: String, createdAt: String, updatedAt: String, revision: Int, photoLocalId: String? = nil,
    image: String? = nil, picture: String? = nil
  ) {
    self.id = id
    self.rentalId = rentalId
    self.phase = phase
    self.partId = partId
    self.view = view
    self.proposed = proposed
    self.confirmed = confirmed
    self.side = side
    self.model = model
    self.at = at
    self.createdAt = createdAt
    self.updatedAt = updatedAt
    self.revision = revision
    self.photoLocalId = photoLocalId
    self.image = image
    self.picture = picture
  }

  enum CodingKeys: String, CodingKey {
    case id, phase, view, proposed, confirmed, side, model, at, revision, image, picture
    case rentalId = "rental_id"
    case partId = "part_id"
    case createdAt = "created_at"
    case updatedAt = "updated_at"
    case photoLocalId = "photo_local_id"
  }

  public init(from decoder: Decoder) throws {
    let c = try decoder.container(keyedBy: CodingKeys.self)
    id = try c.decode(String.self, forKey: .id)
    rentalId = try c.decode(String.self, forKey: .rentalId)
    phase = try c.decode(Phase.self, forKey: .phase)
    partId = try c.decode(String.self, forKey: .partId)
    view = try c.decode(View.self, forKey: .view)
    proposed = try c.decode(PictureProposal?.self, forKey: .proposed)
    confirmed = try c.decode(ConfirmedObservation.self, forKey: .confirmed)
    side = try c.decode(Side.self, forKey: .side)
    model = try c.decode(String?.self, forKey: .model)
    at = try c.decode(String.self, forKey: .at)
    createdAt = try c.decode(String.self, forKey: .createdAt)
    updatedAt = try c.decode(String.self, forKey: .updatedAt)
    revision = try c.decode(Int.self, forKey: .revision)
    photoLocalId = try c.decodeIfPresent(String.self, forKey: .photoLocalId)
    image = try c.decodeIfPresent(String.self, forKey: .image)
    picture = try c.decodeIfPresent(String.self, forKey: .picture)
    explicitNulls = try nullFields([.photoLocalId, .image, .picture], in: c)
  }

  public func encode(to encoder: Encoder) throws {
    var c = encoder.container(keyedBy: CodingKeys.self)
    try c.encode(id, forKey: .id)
    try c.encode(rentalId, forKey: .rentalId)
    try c.encode(phase, forKey: .phase)
    try c.encode(partId, forKey: .partId)
    try c.encode(view, forKey: .view)
    try c.encode(proposed, forKey: .proposed)
    try c.encode(confirmed, forKey: .confirmed)
    try c.encode(side, forKey: .side)
    try c.encode(model, forKey: .model)
    try c.encode(at, forKey: .at)
    try c.encode(createdAt, forKey: .createdAt)
    try c.encode(updatedAt, forKey: .updatedAt)
    try c.encode(revision, forKey: .revision)
    try c.encodeLocalText(photoLocalId, forKey: .photoLocalId, explicitNulls: explicitNulls)
    try c.encodeLocalText(image, forKey: .image, explicitNulls: explicitNulls)
    try c.encodeLocalText(picture, forKey: .picture, explicitNulls: explicitNulls)
  }
}

public struct Revision: Codable, Equatable, Sendable {
  public var id: String
  public var rentalId: String
  public var target: String
  public var field: String
  public var old: String
  public var new: String
  public var by: RevisionActor
  public var at: String

  public init(
    id: String, rentalId: String, target: String, field: String, old: String, new: String,
    by: RevisionActor, at: String
  ) {
    self.id = id
    self.rentalId = rentalId
    self.target = target
    self.field = field
    self.old = old
    self.new = new
    self.by = by
    self.at = at
  }

  enum CodingKeys: String, CodingKey {
    case id, target, field, old, new, by, at
    case rentalId = "rental_id"
  }
}

public struct Settings: Codable, Equatable, Sendable {
  public var id: SettingsId
  public var shopName: String
  public var createdAt: String
  public var updatedAt: String
  public var revision: Int

  public init(id: SettingsId, shopName: String, createdAt: String, updatedAt: String, revision: Int) {
    self.id = id
    self.shopName = shopName
    self.createdAt = createdAt
    self.updatedAt = updatedAt
    self.revision = revision
  }

  enum CodingKeys: String, CodingKey {
    case id, revision
    case shopName = "shop_name"
    case createdAt = "created_at"
    case updatedAt = "updated_at"
  }
}

// A device only field may be absent or explicitly null in a shared record.
private func nullFields<Key: CodingKey & Hashable>(
  _ keys: [Key], in container: KeyedDecodingContainer<Key>
) throws -> Set<Key> {
  try Set(keys.filter { container.contains($0) ? try container.decodeNil(forKey: $0) : false })
}

private extension KeyedEncodingContainer where Key: Hashable {
  mutating func encodeLocalText(_ value: String?, forKey key: Key, explicitNulls: Set<Key>) throws {
    if let value {
      try encode(value, forKey: key)
    } else if explicitNulls.contains(key) {
      try encodeNil(forKey: key)
    }
  }
}
