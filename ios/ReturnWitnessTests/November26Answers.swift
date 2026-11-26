// Individual RW model calls from AW-WATTS-DEVICE-COUNTS-2026-11-26.txt, in recorded order.
enum November26Answers {
  static let originalPictures = [
    #"{"object":"Black digital camera body","label_text": "", "marks": [{"text": "Small scratch on top left", "kind": "scratch"}, {"text": "Minor dent on the body", "kind": "dent"}, {"text": "Dusty area on the bottom", "kind": "dirt"}]}"#,
    #"{"object": "Flat metallic mounting plate", "label_text": "Flat plate", "marks": [{"text": "minor scratch", "kind": "scratch"}]}"#,
    #"{"object": "Black digital camera body", "label_text": "", "marks": [{"text": "Minor scratch on top right", "kind": "scratch"}, {"text": "Small dent on the bottom left", "kind": "dent"}, {"text": "Dust on lens mount", "kind": "dirt"}]}"#,
    #"{"object": "Metal flat plate", "label_text": "Flat plate", "marks": [{"text": "small scratch", "kind": "scratch"}, {"text": "small dent", "kind": "dent"}]}"#,
    #"{"object": "Black camera body", "label_text": "", "marks": [{"text": "Minor scratch on top", "kind": "scratch"}, {"text": "Small dent near lens mount", "kind": "dent"}, {"text": "Dust on lens", "kind": "dirt"}]}"#,
    #"{"object":"Mount plate","label_text":"Flat plate","marks":[{"text":"small scratch","kind":"scratch"},{"text":"dent","kind":"dent"},{"text":"crack","kind":"crack"}]}"#,
    #"{"object":"Black digital camera body", "label_text":"","marks":[{"text":"Small scratch on top right","kind":"scratch"}, {"text":"Minor dent near lens mount","kind":"dent"}, {"text":"Dust on body","kind":"dirt"}]}"#,
    #"{"object":"Metal flat plate","label_text":"Flat plate","marks":[{"text":"small scratch","kind":"scratch"}, {"text":"small dent","kind":"dent"}, {"text":"small imperfection","kind":"other"}]}"#,
    #"{"object": "Black digital camera body", "label_text": "", "marks": [{"text": "Minor scratch on left side", "kind": "scratch"}, {"text": "Small dent on top right", "kind": "dent"}, {"text": "Slight discoloration", "kind": "other"}]}"#,
    #"{"object":"Flat plate","label_text":"Flat plate","marks":[{"text":"scratch","kind":"scratch"}]}"#,
  ]

  static let checkedPictures = [
    #"{"object": "Black digital camera on table", "label_text": "", "marks": []}"#,
    #"{"object": "Flat plate", "label_text": "Flat plate", "marks": []}"#,
    #"{"object": "Black mirrorless camera on table", "label_text": "", "marks": []}"#,
    #"{"object": "Flat metal plate label.", "label_text": "Flat plate", "marks": []}"#,
    #"{"object": "Black mirrorless camera on table", "label_text": "", "marks": []}"#,
    #"{"object": "Metal flat plate with holes", "label_text": "Flat plate", "marks": []}"#,
    #"{"object": "Black mirrorless camera on table", "label_text": "", "marks": []}"#,
    #"{"object":"Metal flat plate with label","label_text":"Flat plate", "marks":[]}"#,
    #"{"object": "Black digital camera on wooden table", "label_text": "", "marks": []}"#,
    #"{"object": "Flat plate", "label_text": "Flat plate", "marks": []}"#,
  ]

  static let cloudPictures = [
    #"{"object":"black camera body","label_text":"","marks":[]}"#,
    #"{"object":"Camera body","label_text":"","marks":[]}"#,
    #"{"object":"Camera body","label_text":"","marks":[]}"#,
    #"{"object":"black mirrorless camera body","label_text":"","marks":[]}"#,
    #"{"object":"Camera body","label_text":"","marks":[]}"#,
    #"{"object":"Camera body","label_text":"","marks":[{"text":"crack on the right side","kind":"crack"}]}"#,
    #"{"object":"Camera body","label_text":"","marks":[{"text":"crack on body","kind":"crack"}]}"#,
    #"{"object":"Camera body","label_text":"","marks":[{"text":"White crack on the right side","kind":"crack"}]}"#,
    #"{"object":"Camera body","label_text":"","marks":[{"text":"White crack on the right side of the camera body","kind":"crack"}]}"#,
    #"{"object":"Camera body","label_text":"","marks":[{"text":"crack on the right side","kind":"crack"}]}"#,
  ]

  static let originalCompares = [
    #"{"same": true, "changes": [{"quote": "Small scratch by the grip", "kind": "scratch"}]}"#,
    #"{"same": false, "changes": [{"quote": "Small scratch by the grip", "kind": "scratch"}]}"#,
    #"{"same": false, "changes": [{"quote": "Small scratch by the grip", "kind": "scratch"}]}"#,
    #"{"same": false, "changes": [{"quote": "Small scratch by the grip", "kind": "scratch"}]}"#,
    #"{"same": false, "changes": [{"quote": "Small scratch by the grip", "kind": "scratch"}]}"#,
    #"{"same": false, "changes": [{"quote": "Small scratch by the grip", "kind": "scratch"}]}"#,
    #"{"same": false, "changes": [{"quote": "Small scratch by the grip", "kind": "scratch"}]}"#,
    #"{"same": false, "changes": [{"quote": "Small scratch by the grip", "kind": "scratch"}]}"#,
    #"{"same": false, "changes": [{"quote": "Small scratch by the grip", "kind": "scratch"}]}"#,
    #"{"same": false, "changes": [{"quote": "Small scratch by the grip", "kind": "scratch"}]}"#,
  ]

  static let checkedCompares = [
    #"{"same": false, "changes": [{"quote": "Small scratch by the grip", "kind": "scratch"}]}"#,
    #"{"same": false, "changes": [{"quote": "Small scratch by the grip", "kind": "scratch"}]}"#,
    #"{"same": false, "changes": [{"quote": "Small scratch by the grip", "kind": "scratch"}]}"#,
    #"{"same": false, "changes": [{"quote": "Small scratch by the grip", "kind": "scratch"}]}"#,
    #"{"same": false, "changes": [{"quote": "Small scratch by the grip", "kind": "scratch"}]}"#,
    #"{"same": false, "changes": [{"quote": "Small scratch by the grip", "kind": "scratch"}]}"#,
    #"{"same": false, "changes": [{"quote": "Small scratch by the grip", "kind": "scratch"}]}"#,
    #"{"same": false, "changes": [{"quote": "Small scratch by the grip", "kind": "scratch"}]}"#,
    #"{"same": true, "changes": [{"quote": "Small scratch by the grip", "kind": "scratch"}]}"#,
    #"{"same": true, "changes": [{"quote": "Small scratch by the grip", "kind": "scratch"}]}"#,
  ]

  static let originalPackets = [
    #"{"body": "The return summary for {{SHOP}} on {{DATE}} shows that 8 items were expected and 7 were returned. A {{label}}: \"Battery charger\" was missing. There is an unsure mark indicating a small scratch by the grip."}"#,
    #"{"body":"Return Summary:\n\n**Counts:** There were expected 8 items, and 8 items were returned. 7 items were back (presumably returned successfully).\n\n**Missing:** A Battery charger was missing (1 item).\n\n**Marks:** A small scratch was noted by the grip (status: unsure).\n\nThis return pertains to {{SHOP}} on {{DATE}}."}"#,
    #"{"body": "{{SHOP}} received {{expected}} items. The actual number of items received was {{out}}, with {{back}} items returning.  There was {{missing.missing}} missing items, specifically a Battery charger.  A small scratch was observed by the grip; its status is unsure. The date of this return is {{DATE}}."}"#,
    #"{"body": "Return Summary for {{SHOP}} on {{DATE}}\n\n**Counts:**\n* Expected items: 8\n* Received items: 8\n* Returned items: 7\n\n**Missing Items:**\n* 1 Battery charger\n\n**Marks:**\n* Small scratch by the grip - status unsure"}"#,
    #"{"body":"Return Summary for {{SHOP}} on {{DATE}}\n\n**Counts:**\n* Expected items: 8\n* Received items: 8\n* Items back: 7\n**Missing Items:**\n* Battery charger: 1\n**Marks:**\n* Small scratch by the grip: unsure"}"#,
    #"{"body":"Return summary for {{SHOP}} on {{DATE}}. \n\nExpected {{8}} items, {{8}} were present, and {{7}} were returned. \n\nA {{1}} \"Battery charger\" was missing.\n\nA {{unsure}} \"Small scratch by the grip\" was noted."}"#,
    #"{"body":"On {{DATE}}, {{SHOP}} had an expected count of 8 items, with an actual count of 8 items. 7 items were back. There was a missing \"Battery charger\" (1 missing). A \"Small scratch by the grip\" was marked as unsure."}"#,
    #"{"body":"Return summary for {{SHOP}} on {{DATE}}. \n\nExpected 8 items, 8 items were received, and 7 items were back. There is a missing \"Battery charger\" (1 missing). A small scratch was noted by the grip (status unsure)."}"#,
    #"{"body":"Return Summary for {{SHOP}} on {{DATE}}\n\nThe expected count was 8, and the actual count was 8, with 7 items back. There is a missing \"Battery charger\" (1 item).  A small scratch by the grip is noted (status: unsure)."}"#,
    #"{"body": "The return summary for {{SHOP}} on {{DATE}} indicates that 8 items were expected and 8 items were received, with 7 items returned. A {{label}}: Battery charger was missing. A small scratch was observed by the grip; status is unsure."}"#,
  ]

  static let checkedPackets = [
    #"{"body": "Thank you for renting with us."}"#,
    #"{"body": "Thank you for renting with us."}"#,
    #"{"body": "Thank you for renting with us."}"#,
    #"{"body": "Thank you for renting with us."}"#,
    #"{"body": "Thank you for renting with us."}"#,
    #"{"body": "Thank you for renting with us."}"#,
    #"{"body": "Thank you for renting with us."}"#,
    #"{"body": "Thank you for renting with us."}"#,
    #"{"body": "Thank you for renting with us."}"#,
    #"{"body": "Thank you for renting with us."}"#,
  ]
}
