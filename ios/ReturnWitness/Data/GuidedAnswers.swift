import FoundationModels

// The device answers as guided values (the kit's `generating:` call, as Highwater List and Chalk Ticket do), so the model
// must fill these shapes. Asked as plain text, the device model sent a bare array in a code fence. The names and words
// match shared/schemas/ai/f2_note_marks and f3_compare_part, and the app's checks still run on the result.

@Generable enum MarkKindAnswer: String {
  case scratch, dent, crack, missing_piece, dirt, other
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
