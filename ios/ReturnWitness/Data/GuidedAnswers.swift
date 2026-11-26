import FoundationModels

// Packet is still guided. The other device reads get a concrete JSON example and use the shared schemas to check their text.
@Generable struct PacketAnswer {
  var body: String
}

extension RentalFeature {
  var deviceAnswerExample: String? {
    switch self {
    case .picture: #"{"object":"black camera body","label_text":"EOS 90D","marks":[{"text":"none","kind":"other"}]}"#
    case .noteMarks: #"{"marks":[{"part_label":"Lens","text":"lens cap missing","kind":"missing_piece"}]}"#
    case .comparePart: #"{"same":false,"changes":[{"quote":"new dent","kind":"dent"}]}"#
    case .compareKit, .packet: nil
    }
  }
}
