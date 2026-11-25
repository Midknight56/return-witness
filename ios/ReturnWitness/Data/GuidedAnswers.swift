import FoundationModels

// The device answers as guided values (the kit's `generating:` call, as other kit apps do), so the model
// must fill these shapes. Asked as plain text, the device model sent a bare array in a code fence. The names and words
// match the shared answer schemas, and the app's checks still run on the result.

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
