# Phone reply bank, November 26, 2026

The bank contains 116 rows. The first 54 cover distinct input and reply sequences from 82 Return Witness probe runs. They use the initial, first recount, top level and pick rerun logs. The second recount folder has no Return Witness log. The first try rerun is for Count My Hours.

## Sweep 3

The phone log adds 31 reads and 33 replies. The closing row holds all three replies. These counts describe what the phone showed before the fix.

| Read | RIGHT | SAFE | WRONG |
| --- | ---: | ---: | ---: |
| Note marks | 8 | 1 | 1 |
| Part comparison | 6 | 0 | 4 |
| Picture | 10 | 0 | 0 |
| Packet closing | 0 | 1 | 0 |

The note with “smal scrach near viewfindr” asked staff to pick a part. The “petite rayure” comparison showed the allowed unsure change. The closing kept the app summary on all three attempts.

The phone and browser now drop a quote that only denies damage. A quote that also reports damage stays. A scratch mark or change needs a scratch word. For “the zipper split” and “❌ broken,” the app keeps the words under “other.” The app drops “cap returned” from the change list. The “no dent” quote is dropped and the smudge quote stays. Part picking, cloud replies, typed entry and prompts stay as before. All 85 earlier rows keep the same result and kind.

Before the fix, 111 of 116 browser replay rows passed and the five reported rows failed. After the fix, all 116 replay rows passed. The web type check, 395 web tests and 411 shared tests passed.

Run these Android unit test classes on the next Android test run.

- `com.midknightltd.returnwitness.data.PhoneBankTest`
- `com.midknightltd.returnwitness.logic.AiSweepTest`
- `com.midknightltd.returnwitness.logic.NoteCapturePartTest`

Android tests, Playwright and phone checks were skipped for this change. This PC cannot build iOS. The matching iOS checks are in `AIChecksTests`.

## Sweep 2

The phone log adds 31 rows and 32 recorded replies. The empty comparison made no model call. The closing row holds all three replies. These counts describe what the phone showed before the fix.

| Read | RIGHT | SAFE | WRONG |
| --- | ---: | ---: | ---: |
| Note marks | 7 | 1 | 2 |
| Part comparison | 8 | 0 | 2 |
| Picture | 10 | 0 | 0 |
| Packet closing | 0 | 1 | 0 |

The scratch assigned to the Bag asked staff to pick its part. The closing kept the app summary on all three attempts. The two false marks were “all good” and “I did not break it.” The two false changes were “scratch on lid, same as before” and “all feet present.” All four now produce empty mark or change lists. The scratch comparison also reports it was the same.

The new checks apply to phone and browser model replies. They require that the quote only reports no damage, or that an unchanged comparison repeats the earlier condition. The tests cover notes that also report a crack, bend, or new dent.

The web replay failed exactly 4 of 85 rows before the fix. After the fix, all 85 replay rows, all 364 web tests and all 385 shared tests passed. The web type check passed.

Run these Android unit test classes on the next Android test run.

- `com.midknightltd.returnwitness.data.PhoneBankTest`
- `com.midknightltd.returnwitness.logic.AiSweepTest`
- `com.midknightltd.returnwitness.logic.NoteCapturePartTest`

Android tests, Playwright and phone checks were skipped for this change. iOS could not be built on this PC. The iOS device comparison now applies the same chip rule, with coverage in `AIChecksTests`.

## Earlier logs

| Read | Right | Safe | Wrong, fixed | Known wrong |
| --- | ---: | ---: | ---: | ---: |
| Note marks | 18 | 5 | 0 | 0 |
| Part comparison | 17 | 2 | 1 | 0 |
| Picture | 9 | 0 | 0 | 1 |
| Packet closing | 0 | 1 | 0 | 0 |

The counts are for the app before the fixes. A note mark with no assigned part counts as safe when the app asks staff to choose. A comparison that omits a true change also counts as safe. For the closing sequence, the app kept its own summary on all three attempts. The bank checks the added sentence or refusal because the summary facts stay on the app.

The part pick rule ticks “scratched it” and “screen cracked” when the model assigns them to the part on screen. A chip the phone calls a scratch keeps the person's words under the kind “other.” Its one captured reply showed “scratch” before the fix. The readable Canon label is kept. Its object description misidentifies the printed label as the camera.

The earlier web type check passed. All 333 web tests, 351 shared tests and 801 Android unit tests passed at that point.

Second fix on the PC: web 364, shared 385 and Android 834 unit tests passed, 0 failures.
