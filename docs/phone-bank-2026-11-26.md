# Phone reply bank, November 26, 2026

The bank replays 54 distinct input and reply sequences from 82 Return Witness probe runs. It uses the initial, recount-1, top-level and sweep-pick logs. The recount-2 folder has no Return Witness log. The first-try rerun is for Count My Hours.

| Read | Right | Safe | Wrong, fixed | Known wrong |
| --- | ---: | ---: | ---: | ---: |
| Note marks | 18 | 5 | 0 | 0 |
| Part comparison | 17 | 2 | 1 | 0 |
| Picture | 9 | 0 | 0 | 1 |
| Packet closing | 0 | 1 | 0 | 0 |

The counts are for the app before the fixes. A note mark with no assigned part counts as safe when the app asks staff to choose. A comparison that omits a true change also counts as safe. For the closing sequence, the app kept its own summary on all three attempts. The bank checks the added sentence or refusal because the summary facts stay on the app.

The part pick rule is unchanged: a mark the model gives to the part on screen needs no pick, so "scratched it" and "screen cracked" are ticked on that part. A chip the phone calls a scratch keeps the person's words under the kind "other". Its one captured reply showed "scratch" before the fix. iOS needs the same change in AIChecks.swift. The readable Canon label is kept. Its object description misidentifies the printed label as the camera, which the app cannot detect from the reply alone.

Android test classes are `com.midknightltd.returnwitness.data.PhoneBankTest` and `com.midknightltd.returnwitness.logic.NoteCapturePartTest`. The iOS port belongs in `ios/ReturnWitnessLogic/Sources/ReturnWitnessLogic/AIChecks.swift` and `ios/ReturnWitness/Data/RentalAI.swift`.

The web type check passed. All 333 web tests, 351 shared tests and 801 Android unit tests passed.
