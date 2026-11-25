# Guided picture reads and return summaries on iPhone

## Before and after

Both device reads requested text and tried to parse it as JSON. The parser can unwrap a fenced object. An array alone cannot supply the picture's object and label fields or the packet's body.

The picture read now generates an object description, label text and a list of marks. It still checks the shared schema, requires a description, accepts only label text observed by Vision and rejects device proposals containing marks. The packet read now generates a body string. It still checks the shared schema, fills the shop and date locally, rejects unsupported numbers and screens for language about money or blame.

## Files changed

* `GuidedAnswers.swift` defines the picture and packet answers, with the existing mark kind enum reused for picture marks.
* `RentalAI.swift` and `Packet.swift` use the guided overload for the two device reads. The unused text overload was removed.
* `DeviceAnswerShapeTests.swift` checks fenced objects and rejection of fenced and bare arrays for both schemas.
* `GuidedAnswerTests.swift` exercises both device entry points. `TestSupport.swift` lets the workspace fixture accept the scripted backend.

## Verification

Before editing the app, I ran the two test suites in a macOS harness using the app's picture and packet code, HybridKit router, shared schemas and Swift Testing cases. The harness supplied a minimal workspace and rental fixture. The backend returned a fenced array to text requests and supplied typed answers to guided requests. Both new guided tests failed because the original calls returned no answer.

After the change, all nine tests in the harness passed. The picture test first supplies an unobserved label and then the observed label. The packet test first supplies a number outside the facts and then a grounded body with shop and date slots. The accepted results show that both paths still reject invalid content and retry.

The build output and logs are under `/Users/adrian/projects/build-rw-guided-more`. The harness logs are `probe-red.log` and `probe-green.log`. A direct Swift compiler invocation emitted the app and unit test modules for the iOS Simulator SDK using cached dependencies. Xcode 27.2 could not complete `build-for-testing` because this session could not write Swift package manifest diagnostics to the user cache. CoreSimulator also refused the connection, so the simulator run remains for the lane.
