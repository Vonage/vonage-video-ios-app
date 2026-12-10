# Configuration

The app is configured through two primary mechanisms: **feature flags** in `app-config.json` and **theme tokens** in `theme.json`. Both are source files that drive code generation; the generated outputs (for example `AppConfig.swift` and `SemanticColors.xcassets`) are committed where applicable and must be regenerated whenever the JSON changes.

Regenerating after any config or theme change is a single command from the `VERA/` directory: `./Scripts/builder.sh --update`. It covers both sections below plus the environment constants.

## Feature Flags (`app-config.json`)

`VERA/Config/app-config.json` controls which optional feature modules are compiled into the app. When `tuist generate` runs, `Project.swift` reads this file and:

1. Adds the corresponding module targets as dependencies.
2. Sets Swift compilation conditions so conditional compilation blocks are respected.

Meeting-room features (chat, captions, reactions, screen share, etc.) are always compiled via `VERAMeetingRoomSDK` — they have no compilation condition and are gated purely at runtime by `MeetingRoomFeature` / `DependencyContainer.meetingRoomEnabledFeatures`. Some keys (`allowBackgroundEffects`, `allowAdvancedNoiseSuppression`, `allowAudioDiagnostics`, `allowArchiving`, `allowFeedback`) drive **both** a compile-time condition (for `VERAApp`'s own non-meeting-room screens) **and** a runtime `MeetingRoomFeature` (for the in-call UI).

### Flag Mapping

| `app-config.json` key | Gate type | Swift condition / runtime feature | Module or effect |
|---|---|---|---|
| `meetingRoomSettings.allowArchiving` | Compile + Runtime | `ARCHIVING_ENABLED` / `MeetingRoomFeature.archiving` | VERAArchiving + VERAVonageArchivingPlugin |
| `videoSettings.allowBackgroundEffects` | Compile + Runtime | `BACKGROUND_EFFECTS_ENABLED` / `MeetingRoomFeature.backgroundEffects` | VERABackgroundEffects |
| `waitingRoomSettings.allowSettings` | Compile | `SETTINGS_ENABLED` | VERASettings + VERAVonageSettingsPlugin (pre-call settings sheet) |
| `audioSettings.allowAdvancedNoiseSuppression` | Compile + Runtime | `AUDIOEFFECTS_ENABLED` / `MeetingRoomFeature.audioEffects` | VERAAudioEffects |
| `audioSettings.allowAudioDiagnostics` | Compile + Runtime | `AUDIODIAGNOSTICS_ENABLED` / `MeetingRoomFeature.audioDiagnostics` | VERAAudioDiagnostics |
| `meetingRoomSettings.allowFeedback` | Compile + Runtime | `FEEDBACK_ENABLED` / `MeetingRoomFeature.feedback` | VERAFeedback |
| `authSettings.allowAuthentication` | Compile | `AUTHENTICATION_ENABLED` | Gates auth code in `VERAApp`; no dedicated module |
| `authSettings.idProviders` contains `"okta"` | Compile | `OKTA_ENABLED` | VERAOKTA |
| `meetingRoomSettings.allowChat` | Runtime | `MeetingRoomFeature.chat` | In-call text chat |
| `meetingRoomSettings.allowCaptions` | Runtime | `MeetingRoomFeature.captions` | In-call live captions |
| `meetingRoomSettings.allowCaptionTranslation` | Runtime | `MeetingRoomFeature.captionsTranslation` | Per-user caption translation; requires `allowCaptions` (see below) |
| `meetingRoomSettings.allowEmojis` | Runtime | `MeetingRoomFeature.reactions` | Emoji reactions |
| `meetingRoomSettings.allowPictureInPicture` | Runtime | `MeetingRoomFeature.pictureInPicture` | Picture-in-picture (iOS only; excluded from `meetingRoomEnabledFeatures` on macOS) |
| `meetingRoomSettings.allowPostCallTranscription` | Runtime | `MeetingRoomFeature.postCallTranscription` | Start/Stop transcription button; requires backend `withTranscription` support (see below) |
| `meetingRoomSettings.allowScreenShare` | Runtime | `MeetingRoomFeature.screenShare` | Screen sharing via ReplayKit; disabled when running as a Mac Catalyst app |
| `meetingRoomSettings.allowSettings` | Runtime | `MeetingRoomFeature.settings` | In-call Settings panel (distinct from `waitingRoomSettings.allowSettings` above) |
| `videoSettings.allowCameraControl` + `videoSettings.allowVideoOnJoin` | Runtime (UI visibility) | `AppConfig.VideoSettings.shouldShowCameraControl` | Shows/hides the waiting room camera toggle |
| `audioSettings.allowMicrophoneControl` + `audioSettings.allowAudioOnJoin` | Runtime (UI visibility) | `AppConfig.AudioSettings.shouldShowMicrophoneControl` | Shows/hides the waiting room microphone toggle |
| `waitingRoomSettings.allowDeviceSelection` | Runtime (UI visibility) | read directly in `VERAApp.swift` | Shows/hides the waiting room device-selection button |
| `meetingRoomSettings.allowDeviceSelection` | Runtime (UI visibility) | `MeetingRoomConfiguration.allowDeviceSelection` | Shows/hides the in-call device-selection button |
| `meetingRoomSettings.showParticipantList` | Runtime (UI visibility) | `MeetingRoomConfiguration.showParticipantList` | Shows/hides the participant list button |

Code guarded by `#if ARCHIVING_ENABLED … #endif` is only compiled when that flag is active. `DependencyContainer.swift` follows the same pattern to conditionally instantiate feature objects. Runtime flags have no compilation condition: `DependencyContainer.meetingRoomEnabledFeatures` reads `AppConfig` directly and builds the `Set<MeetingRoomFeature>` passed into `VERAMeetingRoomSDK`.

`meetingRoomSettings.allowCaptionTranslation` has no compilation condition. It is a runtime flag that enables `MeetingRoomFeature.captionsTranslation`, which adds a Captions section to Settings where each user picks the language their captions are translated into, including their own. It only takes effect together with `allowCaptions`, and it defaults to `false` when the key is missing. Translation is a private beta feature of the Vonage Video API, so it must be enabled for your project.

`meetingRoomSettings.allowPostCallTranscription` is also a runtime flag. See [Post-call Transcription](#post-call-transcription) below.

### Post-call Transcription

```json
"meetingRoomSettings": {
  "allowPostCallTranscription": true
}
```

| | |
|---|---|
| Key | `meetingRoomSettings.allowPostCallTranscription` |
| Type | runtime flag, no compilation condition |
| Default | `false` when the key is missing (the checked-in `app-config.json` sets it to `true`) |
| Enables | `MeetingRoomFeature.postCallTranscription` in `VERAMeetingRoomSDK` |
| Vonage docs | [Post-Call Transcriptions](https://developer.vonage.com/en/video/guides/transcription) · [supported languages](https://developer.vonage.com/en/video/guides/transcription-supported-languages) |

[Post-call transcription](https://developer.vonage.com/en/video/guides/transcription) is a Vonage Video API archive feature. When an archive is started with `hasTranscription`, Vonage produces a transcript of the call once the archive is complete, plus an AI-generated summary if requested. It works with individual-stream archives only, not composed ones. Transcription is billed per minute. Check the Vonage guide for pricing and supported languages.

**In the meeting room.** The flag adds a **Start Transcription** / **Stop Transcription** button next to the Record button. Starting it shows a confirmation sheet with an **Include AI summary** toggle. Transcription runs as a separate archive from the recording (its `name` and `multiArchiveTag` are both `transcription`, which is how the app tells the two apart in session events), so a recording and a transcription can run at the same time, and stopping one never stops the other.

**AI summary default.** The toggle on the start sheet is pre-selected from **Settings → General → Include AI Summary in Transcriptions**, which defaults to on. That setting is only shown when this flag is on. When `meetingRoomSettings.allowSettings` is `false`, there is no in-call setting to read, and the start sheet always opens with the summary on.

**Backend requirement.** The app starts the transcription through the backend's `v2/startArchive` endpoint with `withTranscription: true` and a complete `archiveOptions` object: `outputMode: "individual"`, `hasAudio: true`, `hasVideo: false`, `hasTranscription: true`, and `transcriptionProperties.hasSummary`. The backend must accept these fields. Recordings omit both fields, so a backend without transcription support keeps working for recordings.

**After the call.** The goodbye page lists the transcript under **Download session content** as a "Transcription N" row next to any "Recording N" rows. Transcription archives are the individual-stream archives with `hasTranscription` set. Their download comes from the nested `transcription` object returned by `searchArchives`, not from the archive's own `url`. The list keeps polling until every archive and every transcript has left the `requested`, `started`, `paused` and `stopped` statuses. A transcript can still be processing after its parent archive is `uploaded` or `available`, and its row stays in the loading state until it is ready. Tapping **Download** on a transcription saves the zip to a temporary file and opens the share sheet. A recording opens its URL instead.

> **Note:** The goodbye-page list is built by `VERAArchiving` and compiled only under `ARCHIVING_ENABLED`. With `allowPostCallTranscription: true` and `allowArchiving: false`, the Start/Stop Transcription button still works, but the app shows no transcript list after the call. Keep `allowArchiving` on if users need to download transcripts in the app.

### Accessing Configuration in Code

The generated `AppConfig` type exposes each setting as a static property:

```swift
let chatEnabled = AppConfig.MeetingRoomSettings.allowChat
let videoOnJoin = AppConfig.VideoSettings.allowVideoOnJoin
let defaultLayout = AppConfig.MeetingRoomSettings.defaultLayoutMode
```

All properties are static; there is no instance to construct.

### Adding a New Feature Flag

1. Add the key to `app-config.json`.
2. Update `Scripts/generate-app-config.py` to read it and emit the matching `AppConfig` property.
3. If it needs a compile-time module dependency, add it to the flag mapping in `Project.swift` (see [Flag Mapping](#flag-mapping) above) and guard the code with `#if YOUR_FLAG_ENABLED`.
4. Run `./Scripts/builder.sh --update` and confirm the flag appears under **Swift Compiler - Custom Flags → Active Compilation Conditions** in the target's build settings.

### Regenerating AppConfig.swift

After editing `app-config.json`, run from the `VERA/` directory:

```bash
./Scripts/builder.sh --update
```

This regenerates `VERAConfiguration/VERAConfiguration/AppConfig.swift` and rebuilds the workspace with the updated module graph.

> **Debugging fallback:** to run just the config codegen step and see its output directly, use `python3 ./Scripts/generate-app-config.py`, then re-run `tuist generate` to rebuild the workspace. If a flag still doesn't seem to apply, confirm `app-config.json` is valid JSON, check that the generation script's output confirms the flag's value, and try `tuist clean && tuist generate`.

## Theme (`theme.json`)

`VERA/Config/theme.json` defines design tokens — colors, typography, and border radii — for the Vonage theme with separate light and dark variants. Running from the `VERA/` directory converts these tokens into Xcode color assets:

```bash
./Scripts/builder.sh --update
```

This regenerates `VERACommonUI/VERACommonUI/Resources/SemanticColors.xcassets`. The generated asset catalog is committed and used by all `VERACommonUI` consumers.

> **Debugging fallback:** to run just the theme codegen step and see its output directly, use `python3 ./Scripts/generate-app-theme.py`.

## Signing Configuration

Signing is controlled by `VERA/Config/Signing.xcconfig` (generated, not committed). Regenerate it by exporting the required environment variables and running:

```bash
export DEVELOPMENT_TEAM=AB0C12DE34
export MARKETING_VERSION=1.0
export CURRENT_PROJECT_VERSION=1
./Scripts/regenerateSigningConfig.sh
```

**Where to find your Team ID:** sign in at [developer.apple.com/account](https://developer.apple.com/account) → **Membership details** → **Team ID** (a 10-character string like `A1B2C3D4E5`). This is your **Apple Developer** team, not your Vonage account.

To install on a physical device you also need to be signed in to that team in **Xcode → Settings → Accounts**. The Simulator needs neither a team nor sign-in.

## Environment Constants

The `BASE_API_URL` and other environment values are written into a generated Swift file:

```bash
./Scripts/builder.sh --update
```

This produces `VERAApp/VERA/App/Generated/EnvironmentConstants.swift`. See [Builder Flow Reference](BUILDER_FLOW_REFERENCE.md#behavior-and-limits) for how `builder.sh` resolves and validates `baseApiUrl`.

> **Debugging fallback:** to run just this codegen step and see its output directly, export `BASE_API_URL` yourself and use `./Scripts/generateEnvironmentConstants.sh` — unlike `builder.sh --update`, it reads `BASE_API_URL` directly from the environment and does not consult `app-config.json`.

## Updating a Dependency Version

All external dependency versions live in one file: `VERA/Dependencies.json`. Both the root `Package.swift` and the Tuist helper `VERA/Tuist/ProjectDescriptionHelpers/DependencyVersions.swift` read it directly — never inline a version literal in `Package.swift` or any `Package+*.swift`.

1. Edit the version in `VERA/Dependencies.json`.
2. Vonage SDKs live under the `vonage` key (`videoSDK`, `videoTransformersSDK`). If you change `videoSDK`, also change `videoTransformersSDK` to the same version — the Client SDK team requires the two to always match. Other dependencies live under `thirdParty`.
3. Run `tuist generate` from `VERA/` and verify the project builds and tests pass. If Xcode/SPM keeps resolving the old version, reset the package cache (File ▸ Packages ▸ Reset Package Caches), since manifest caching only tracks `Package.swift` itself.

This app has been tested with **Vonage Video SDK 2.32** and **2.33**; use the latest available version where possible.
