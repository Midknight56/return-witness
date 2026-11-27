import FoundationModels

@Generable enum MarkKindAnswer: String {
  case scratch, dent, crack, missing_piece, dirt, other
}

@Generable struct PictureMarkAnswer {
  var text: String
  var kind: MarkKindAnswer
}

@Generable struct PictureAnswer {
  var object: String
  var label_text: String
  var marks: [PictureMarkAnswer]
}

@Generable struct NoteMarkAnswer {
  var part_label: String
  var text: String
  var kind: MarkKindAnswer
}

@Generable struct NoteMarksAnswer {
  var marks: [NoteMarkAnswer]
}

@Generable struct ChangeAnswer {
  var quote: String
  var kind: MarkKindAnswer
}

@Generable struct ComparePartAnswer {
  var same: Bool
  var changes: [ChangeAnswer]
}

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
