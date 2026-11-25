# RW iPhone guided reads, part 2: brief (25 Nov 2026)

Work only in this worktree (`/Users/adrian/projects/rw-guided-more`, branch `ios-rw-guided-more`, off 705d803). Commit
locally. Do not push. Name no AI tool in commits. No attribution lines. No dashes in user facing text.

Commit 705d803 moved f2 note marks and f3 compare part to guided generation (`GuidedAnswers.swift`,
`readOnDevice<T: Generable>` in `ios/ReturnWitness/Data/RentalAI.swift`). Two device reads still ask for plain text
and parse JSON, which fails on a real iPhone (the model answers in a ```json fence or a bare array):
- f1_picture: `RentalAI.swift` near line 215 (`readOnDevice(spec, text: pictureText(label) + ...)`)
- f5_packet: `ios/ReturnWitness/Data/Packet.swift` line 51 (`readOnDevice(spec, text: text, check: check)`)

Do:
1. Add @Generable answer types for f1 and f5 whose JSON is what each `check` accepts (read the shared rules schemas).
2. Call the guided `readOnDevice(... generating:)` for both. Keep the checks.
3. RED FIRST: extend `ios/ReturnWitnessTests/DeviceAnswerShapeTests.swift` and `GuidedAnswerTests.swift` with f1 and f5
   cases (fenced, bare where it applies). Show the new guided tests fail before the change, then pass.
4. Build with xcodebuild into `/Users/adrian/projects/build-rw-guided-more`. The lane runs the simulator tests.
5. Write `docs/IOS-GUIDED-MORE-REPORT.md`: files changed, before and after, how red was shown.
