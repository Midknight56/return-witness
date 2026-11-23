public struct Mark: Codable, Equatable, Sendable {
  public var id: String
  public var rentalId: String
  public var partId: String
  public var text: String
  public var kind: MarkKind
  public var firstSeen: Phase
  public fileprivate(set) var status: MarkStatus
  public var quoteFrom: String
  public var createdAt: String
  public var updatedAt: String
  public var revision: Int

  public init(
    id: String, rentalId: String, partId: String, text: String, kind: MarkKind, firstSeen: Phase,
    quoteFrom: String, createdAt: String, updatedAt: String, revision: Int
  ) {
    self.id = id
    self.rentalId = rentalId
    self.partId = partId
    self.text = text
    self.kind = kind
    self.firstSeen = firstSeen
    self.status = .unsure
    self.quoteFrom = quoteFrom
    self.createdAt = createdAt
    self.updatedAt = updatedAt
    self.revision = revision
  }

  enum CodingKeys: String, CodingKey {
    case id, text, kind, status, revision
    case rentalId = "rental_id"
    case partId = "part_id"
    case firstSeen = "first_seen"
    case quoteFrom = "quote_from"
    case createdAt = "created_at"
    case updatedAt = "updated_at"
  }
}

public func createMark(_ fields: Mark) -> Mark {
  var mark = fields
  mark.status = .unsure
  return mark
}

public func setMarkStatus(_ mark: Mark, status: MarkStatus, actor: String) throws -> Mark {
  guard actor == "person" else { throw LogicError.markNeedsPerson }
  var updated = mark
  updated.status = status
  return updated
}
