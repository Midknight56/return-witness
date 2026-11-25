# iOS skip report

## Capture and readers

| Area | Files | Change |
| --- | --- | --- |
| Capture | `Data/Captures.swift`, `Screens/S06Out.swift` | Each skip saves the reason in a staff revision with the observation. A real capture of that view clears the reason with another revision. The capture screen still stores the prior count, or zero when there is no prior count. |
| Counts | `ReturnWitnessLogic/Counts.swift`, `Data/Rentals.swift` | The latest skip revision and a stored zero identify an uncounted observation. Totals use the newest counted observation for each part and phase. The expected total still comes from the kit. |
| Missing | `Screens/S09Missing.swift`, `UI/RentalControls.swift` | A part whose return views were all uncounted stays out of the missing list. The screen uses neutral tray slots for those units and shows a localized line such as “Plate (Back): Skipped”. |
| Pair board | `Screens/S08Pair.swift`, `UI/RentalPrint.swift`, `Data/KitComparison.swift` | The board, zoom view, and print show the localized Skipped text alone for an uncounted side. Part and kit comparisons skip the uncounted evidence. |
| Next default count | `Data/Rentals.swift`, `Screens/S06Out.swift` | Capture uses the current counted view, the last counted view for the part and phase, or the kit quantity. Reopening an uncounted view restores its skip reason. |
| Packet | `Data/Packet.swift`, `Screens/S12Packet.swift`, `UI/RentalPrint.swift` | The preview, share text, and PDF use the filtered totals and missing list. Localized skip lines are added on the phone. The packet evidence view and PDF use the pair board's skip treatment. |
| Tests | `ios/ReturnWitnessTests/SkipTests.swift`, `ios/ReturnWitnessUITests/SkipPairTests.swift` | Unit coverage includes imported skip revisions, a carried count, repeated skips, and a real zero capture after a skip. The UI test skips a return view, checks the pair board, and keeps a screenshot attachment in the test result. |

App file paths in the table are relative to `ios/ReturnWitness`. The logic file is under `ios/ReturnWitnessLogic/Sources`.

## Red and green evidence

Before editing production code, the six new regression tests ran in a macOS harness that compiled the relevant app sources against an in memory store. All six failed with 13 expectation failures. The newest skipped zero replaced earlier counts, Missing listed the skipped return, pair print showed the reason and “Missing 0”, the next count became zero, the packet lacked both skip lines, and skip followed by capture produced no skip revisions. The assertions are recorded in `red-host.log` in the build directory.

After the fix, all seven regression tests passed in the same harness. All 35 tests in the Swift logic package passed. See `green-host-final.log` and `logic.log`.

The Xcode commands used `/Users/adrian/projects/build-rw-skip` for derived data. The session could not connect to CoreSimulator or write SwiftPM manifest diagnostics in the user cache, so the standard Xcode build and simulator run remain for the lane. The UI test creates the screenshot when it runs on the simulator.

The Swift compiler checked the app, unit tests, and UI tests against the iOS Simulator SDK using cached dependencies. This verified the source without starting a simulator.

Git could write objects through an alternate index. The linked worktree denied writes to its index directory, so the commit is preserved in `ios-rw-skip.bundle` in the build directory.
