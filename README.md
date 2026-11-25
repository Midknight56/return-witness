# Return Witness

Return Witness helps a gear rental desk record what goes out and what comes back.
It has a web app and native Android and iPhone apps. The web app is at https://return-witness.web.app.

## Build it

Clone the app repository and open a terminal in the clone. The web and Android kit source is already included.

```sh
git clone <app-repository-url> return-witness
cd return-witness
npm ci
npm --prefix web ci
```

For the web build, copy `.env.example` to `.env.local` in the app root and fill in your Firebase project and App Check settings.

```sh
npm --prefix web run build
```

For Android, install JDK 17 and the Android SDK for API 37. Set `ANDROID_HOME` to the SDK location or set `sdk.dir` in `android/local.properties`.
Put your Firebase Android settings file at `configs/return-witness/google-services.json` in the app checkout (copy `google-services.example.json` from that folder and fill it from your Firebase project). Without it, an Android build stops with one line naming that folder.
To use a different directory, pass `-Preturnwitness.configs=<absolute-directory>` to Gradle.
Keep these local settings files out of Git.

From the app checkout, run Gradle through the build lock helper in your kit checkout.

```sh
kit="/path/to/hybrid-kit"
cd android
node "$kit/tools/build_lock.mjs" run --owner "return-witness debug" -- sh ./gradlew :app:assembleDebug
```

In PowerShell, use the Windows Gradle script from the `android` folder.

```powershell
$kit = $env:HYBRID_KIT  # the hybrid-kit folder
Set-Location android
node "$kit/tools/build_lock.mjs" run --owner "return-witness debug" -- cmd.exe /d /c gradlew.bat :app:assembleDebug
```

Run `npm run test:shared`, `npm run typecheck`, and `npm run test:rules` from the app root to check the shared code and access rules.
The access tests use the Firestore emulator and need Java 21 or newer.

### iPhone

You need a Mac with Xcode and XcodeGen (`brew install xcodegen`). XcodeGen makes the Xcode project from
`ios/project.yml`. The app needs iOS 26.0 or newer.

Keep `GoogleService-Info.plist` local. Copy the example, then fill it from your own Firebase project
(Project settings, Your apps, an iOS app with the bundle id `com.midknightltd.returnwitness`).

```sh
cp ios/Config/GoogleService-Info.example.plist ios/Config/GoogleService-Info.plist
```

A build step copies that file into the app. It can also use the kit config directory set by `HYBRID_KIT_CONFIGS`.
If the build finds neither copy, Firebase stays off and the app shows that no model is ready.

Make the project, then run the tests on a simulator:

```sh
cd ios
xcodegen
xcodebuild test -project ReturnWitness.xcodeproj -scheme ReturnWitness -destination 'platform=iOS Simulator,name=iPhone 17'
```

To run it, open `ios/ReturnWitness.xcodeproj` in Xcode, pick the `ReturnWitness` scheme and an iPhone simulator, and press Run. The
on device model is Apple Foundation Models, so on device answers need a device with Apple Intelligence turned on.

## An app's own shared files

Put app text in `shared/tables/strings.domain.en.json`, app events in
`shared/tables/events.domain.json`, and app workspace fields in
`shared/schemas/workspace_fields.schema.json`.
The shell reads these files along with its own. A text key, event name, or
workspace field name can appear only once across the shell and app files.

## Personal scan

An app can scan text on the device before sending it to a model or syncing it.
The web scan checks saved values, phone numbers and app code rules, in that order.
Android checks saved values, email addresses, phone numbers and app code rules.

Add rules to the app's `shared/tables/personal_codes.json`. Return Witness ships an empty list.
This rule finds two letters followed by three to six digits. It skips codes that
start with `AC` and have exactly three digits, such as `AC123`.

```json
[
  {
    "name": "booking",
    "pattern": "\\b[A-Z]{2}[0-9][A-Z0-9]{2,5}\\b",
    "allow": ["AC[0-9]{3}"]
  }
]
```

Patterns ignore letter case. They support printable ASCII literals, character classes
and ranges such as `[A-Z0-9]` or `[^0-9]`, ASCII word boundaries (`\b`), groups
(`(...)` and `(?:...)`), alternatives (`|`), and repeats (`{m}`, `{m,n}`, `+`, `*`, and `?`).
Escape pattern punctuation to match it literally, and double each backslash in JSON.
Flags, lookarounds, named groups, backreferences, wildcards, anchors, class intersections,
and repeat modifiers are outside the subset. Every pattern must consume at least one character.
The optional `allow` list skips a candidate only when a rule matches the entire candidate.
The scan continues looking for other candidates. Code findings appear in table order.

The web shell imports the table in `web/src/ai/hybrid.ts`. Pass `personalValues`
to `createHybrid` in `web/src/app/core.ts`. It is a function that returns the
current values, such as names entered during this session. The preview and
cloud call read it when they check the text. For a custom send path, pass the
text, current values and imported table to `assertNoPersonal(text, values, codes)`.

The Android shell reads the table from the app's shared assets in `Core.kt`.
Call `core.whatGoesUp.deny.setValues(values)` when the app's personal values
change. Pass the full current list, or an empty list to clear it. Android
checks these values before the send preview and when recording a queued send.
For a custom send path, call `core.whatGoesUp.deny.assertClean(payload)` before
sending. When adding a rule in Kotlin, pass its exceptions as `DenyRule.allow`.

Both platforms ignore case when checking saved values. For values with at least
five letters or digits, they also match after removing spaces and punctuation.
Shorter values use a whole word check. A value with four
or more digits can also match a whole digit run. A value with seven or more
digits can match inside a longer run. A space, dot, hyphen or slash can join
two digits in a run.

From the app root, run the check from your kit checkout.

```powershell
node "$env:HYBRID_KIT/tools/gates/personal_codes_gate.mjs"
```

### Chart colours

In `shared/tables/theme.json`, add `series` next to the colour roles for a palette under `palettes`.

```json
"series": {
  "light": ["#006152", "#8B3472"]
}
```

Each list has 2 to 8 distinct `#RRGGBB` colours in chart order. Each colour must
have at least 3:1 contrast against the palette's `surface` in the mode where it
is used. Draw the chart on that surface. The tool checks every palette.

Add a `series.dark` list to set dark mode chart colours. When it is absent, dark
mode uses `series.light`, which must then pass on both surfaces. When the
palette has only light roles, both modes use the light surface.

When `series` is absent, each mode takes `accent`, `main`, `text`, and
`second_text` in that order. This starts with the palette's brand colours and
adds its strong foreground colours. `error` is left out, because a slice is not
an error. The shell skips repeats and colours below 3:1. If only one remains, it
adds a second shade: `text` mixed 40% towards `surface` (less if 40% falls under
3:1), so the two slices can be told apart.

- Web charts use `var(--series-1)` through `var(--series-N)`. Read
  `themeValue('--series-count')` for the active list length.
- Android charts call `AppTheme.seriesColors()` inside a composable to get the
  active list in chart order.
