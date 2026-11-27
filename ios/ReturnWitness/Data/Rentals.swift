import Foundation
import HybridKit
import ReturnWitnessLogic

struct RentalView {
  let rental: Rental
  let kit: Kit
  let observations: [PartObservation]
  let marks: [Mark]
  let skips: SkipHistory
  let counts: ReturnCounts

  var pairs: [ObservationPair] { pairObservations(rental.id, observations: observations, kit: kit) }

  var countedPairs: [ObservationPair] {
    pairObservations(rental.id, observations: observations.filter { !skips.isNotCounted($0) }, kit: kit)
  }

  var skippedParts: [SkippedPart] { skips.parts(in: kit, rental: rental, observations: observations) }

  var skippedLines: [String] {
    skippedParts.map { "\($0.part.label) (\(S.t("pair.\($0.phase.rawValue)"))): \(S.t("capture.skipped"))" }
  }

  func count(for partId: String, phase: Phase) -> Int? {
    observations.last { $0.partId == partId && $0.phase == phase && !skips.isNotCounted($0) }?.confirmed.count
  }
}

struct MarkDraft {
  var partId: String
  var text: String
  var kind: MarkKind
}

struct CaptureDraft {
  var confirmed: ConfirmedObservation
  var proposal: PictureProposal?
  var side: Side = .typed
  var photo: FilePart?
  var marks: [MarkDraft] = []
  var skipReason: String?
}

enum SigningParty: String, CaseIterable {
  case staff, renter

  func stamp(in signed: Signed, phase: Phase) -> String? {
    signed[keyPath: slot(phase)]
  }

  func slot(_ phase: Phase) -> WritableKeyPath<Signed, String?> {
    switch (phase, self) {
    case (.out, .staff): \.outStaff
    case (.out, .renter): \.outRenter
    case (.back, .staff): \.backStaff
    case (.back, .renter): \.backRenter
    }
  }
}

struct Evidence: Codable {
  static let maxBytes = 192 * 1024
  let type: String
  let base64: String

  init?(_ file: FilePart) {
    guard ["image/png", "image/jpeg"].contains(file.mimeType),
          (1...Self.maxBytes).contains(file.data.count) else { return nil }
    type = file.mimeType
    base64 = file.data.base64EncodedString()
  }

  var data: Data? { Data(base64Encoded: base64) }

  static func picture(_ id: String) -> String { "picture:\(id)" }

  static func signature(_ id: String, phase: Phase, party: SigningParty) -> String {
    "signature:\(id):\(phase.rawValue)_\(party.rawValue)"
  }

  static func validKey(_ key: String) -> Bool {
    key.range(of: #"\A(?:picture:[A-Za-z0-9_-]{1,64}|signature:[A-Za-z0-9_-]{1,64}:(?:out|back)_(?:staff|renter))\z"#,
              options: .regularExpression) != nil
  }
}

extension AppModel {
  typealias Row = (kind: String, id: String, value: any Encodable)

  var rentalWritesOpen: Bool { workspace != nil && !accountSwitching && !deletingData && !storeUnreadable }

  var partLabelLimit: Int {
    guards["domain_enums.json"]?.schema["$defs"]?["part"]?["properties"]?["label"]?["maxLength"]?.numberValue.map(Int.init) ?? 60
  }

  var assetTagLimit: Int {
    let tag = guards["domain_enums.json"]?.schema["$defs"]?["part"]?["properties"]?["asset_tag"]
    return tag?["anyOf"]?.arrayValue?.first?["maxLength"]?.numberValue.map(Int.init) ?? 40
  }

  var starterKits: [Kit] {
    struct Starter: Decodable { let kit: Kit }
    return ["r01", "r02"].compactMap { name in
      let url = shared.appending(path: "fixtures/returns/\(name).json")
      return (try? JSONDecoder().decode(Starter.self, from: Data(contentsOf: url)))?.kit
    }
  }

  var settings: Settings? { store.get("settings", "shop", as: Settings.self) }
  var allKits: [Kit] { store.all("kits", as: Kit.self) }
  var currentKits: [Kit] {
    Dictionary(grouping: allKits, by: \.kitId).values
      .compactMap { $0.max { $0.version < $1.version } }
      .sorted {
        let order = $0.name.localizedStandardCompare($1.name)
        return order == .orderedSame ? $0.id < $1.id : order == .orderedAscending
      }
  }

  var rentals: [Rental] {
    store.all("rentals", as: Rental.self).sorted { ($0.updatedAt, $0.id) > ($1.updatedAt, $1.id) }
  }

  var closedRentals: [Rental] { rentals.filter { $0.state == .closed } }

  func rentalView(_ id: String) -> RentalView? {
    guard let rental = store.get("rentals", id, as: Rental.self),
          let kit = kitForRental(allKits, rental: rental) else { return nil }
    let observations = store.all("rentals/\(id)/observations", as: PartObservation.self)
      .sorted { ($0.at, $0.id) < ($1.at, $1.id) }
    let revisions = store.all("rentals/\(id)/revisions", as: Revision.self)
      .filter { $0.rentalId == id }.sorted { ($0.at, $0.id) < ($1.at, $1.id) }
    let skips = SkipHistory(revisions)
    guard let counts = try? countReturn(kit, rental: rental, observations: observations, skips: skips,
                                        rules: returnRules) else { return nil }
    let marks = store.all("rentals/\(id)/marks", as: Mark.self)
      .sorted { ($0.createdAt, $0.id) < ($1.createdAt, $1.id) }
    return RentalView(rental: rental, kit: kit, observations: observations, marks: marks, skips: skips, counts: counts)
  }

  func startShop(name: String, starter: Kit) -> Bool {
    let name = name.trimmingCharacters(in: .whitespacesAndNewlines)
    guard workspace == nil, store.records["workspace/\(Self.workspaceId)"] == nil, !accountSwitching, !deletingData, !storeUnreadable,
          !name.isEmpty, starterKits.contains(starter) else { return false }
    let at = Dates.stamp()
    let shop = Workspace(id: Self.workspaceId, name: name, createdAt: at, updatedAt: at)
    let settings = Settings(id: .shop, shopName: name, createdAt: at, updatedAt: at, revision: 1)
    let kit = newKit(name: starter.name, parts: starter.parts, at: at)
    let saved = commit([("workspace", shop.id, shop), ("settings", settings.id.rawValue, settings), ("kits", kit.id, kit)])
    if saved { log("workspace_create") }
    return saved
  }

  private func newKit(name: String, parts: [Part], at: String) -> Kit {
    let id = Dates.newId()
    return Kit(id: "\(id)-v1", kitId: id, name: name, version: 1, parts: parts,
               createdAt: at, updatedAt: at, revision: returnRules[.kitRevisionMin])
  }

  func saveKit(name: String, parts: [Part], editing id: String?) -> Kit? {
    guard rentalWritesOpen else { return nil }
    let name = name.trimmingCharacters(in: .whitespacesAndNewlines)
    let parts = parts.map { part in
      var part = part
      part.label = part.label.trimmingCharacters(in: .whitespacesAndNewlines)
      let tag = part.assetTag?.trimmingCharacters(in: .whitespacesAndNewlines)
      part.assetTag = tag == "" ? nil : tag
      return part
    }
    guard !name.isEmpty, parts.allSatisfy({ !$0.label.isEmpty && Set($0.views).count == $0.views.count }),
          Set(parts.map(\.partId)).count == parts.count else { return nil }
    let at = Dates.stamp()
    let kit: Kit
    if let id {
      guard let old = currentKits.first(where: { $0.id == id }),
            let changed = try? editKit(old, name: name, parts: parts, rentals: rentals, at: at, rules: returnRules) else { return nil }
      kit = changed
    } else {
      let fresh = newKit(name: name, parts: parts, at: at)
      guard (try? editKit(fresh, rentals: [], at: at, rules: returnRules)) != nil else { return nil }
      kit = fresh
    }
    guard commit([("kits", kit.id, kit)]) else { return nil }
    log("kit_save")
    return kit
  }

  func openRental(_ kitId: String, due: Date) -> String? {
    guard rentalWritesOpen, let kit = currentKits.first(where: { $0.id == kitId }),
          let end = Calendar.current.date(bySettingHour: 23, minute: 59, second: 59, of: due) else { return nil }
    let at = Dates.stamp()
    let rental = Rental(id: Dates.newId(), kitId: kit.kitId, kitVersion: kit.version, outAt: at, dueAt: Dates.stamp(end),
                        state: .out, signed: Signed(), createdAt: at, updatedAt: at, revision: 1)
    guard commit([("rentals", rental.id, rental)]) else { return nil }
    log("rental_open")
    return rental.id
  }

  func startReturn(_ id: String) -> Bool {
    guard rentalWritesOpen, var rental = rentalView(id)?.rental, rental.state != .closed else { return false }
    if rental.state == .back { return true }
    rental.state = .back
    rental.backAt = Dates.stamp()
    return saveRental(rental)
  }

  private func saveRental(_ rental: Rental, evidence: (String, Evidence)? = nil) -> Bool {
    var rental = rental
    rental.revision += 1
    rental.updatedAt = Dates.stamp()
    var rows: [Row] = [("rentals", rental.id, rental)]
    if let (key, value) = evidence { rows.append(("blobs", key, value)) }
    return commit(rows)
  }

  func evidence(_ key: String) -> Data? { store.get("blobs", key, as: Evidence.self)?.data }

  func signRental(_ id: String, phase: Phase, party: SigningParty, drawing: Data) -> Bool {
    guard rentalWritesOpen, var rental = rentalView(id)?.rental, rental.state.rawValue == phase.rawValue,
          let image = Evidence(FilePart(mimeType: "image/png", data: drawing)) else { return false }
    rental.signed[keyPath: party.slot(phase)] = Dates.stamp()
    guard saveRental(rental, evidence: (Evidence.signature(id, phase: phase, party: party), image)) else { return false }
    log("sign")
    return true
  }

  func closeRental(_ id: String, reason: String) -> CloseResult? {
    guard rentalWritesOpen, var rental = rentalView(id)?.rental, rental.state == .back else { return nil }
    let reason = reason.trimmingCharacters(in: .whitespacesAndNewlines)
    let result = closeGuard(rental.signed, closeReason: reason, rules: returnRules)
    guard result.ok else { return result }
    rental.state = .closed
    rental.closeReason = result.reason == .reasonProvided ? reason : nil
    rental.backAt = rental.backAt ?? Dates.stamp()
    guard saveRental(rental) else { return nil }
    log("close", ["outcome": .word(result.reason == .signed ? "signed" : "reason")])
    return result
  }
}

struct TagHistoryRow {
  let mark: Mark
  let part: Part
  let rental: Rental
}

extension AppModel {
  func tagHistory(_ tag: String) -> [TagHistoryRow] {
    rentals.compactMap { rentalView($0.id) }.flatMap { view -> [TagHistoryRow] in
      let parts = view.kit.parts.filter { $0.assetTag?.localizedLowercase == tag.localizedLowercase }
      return view.marks.compactMap { mark in
        guard let part = parts.first(where: { $0.partId == mark.partId }) else { return nil }
        return TagHistoryRow(mark: mark, part: part, rental: view.rental)
      }
    }
    .sorted { ($0.mark.createdAt, $0.mark.id) < ($1.mark.createdAt, $1.mark.id) }
  }
}
