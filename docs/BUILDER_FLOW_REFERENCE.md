# Builder Flow Reference

`builder.sh` coordinates generation of the iOS workspace: it checks the environment,
assembles configuration under `VERA/Config/`, and runs the app, theme, and API URL
generators, as well as ensuring the signing configuration, before delegating to
Tuist. After the workspace is generated, it generates the SPM asset accessors;
building and launching the app on a simulator or device are optional steps. The
README explains how to invoke it; this reference details the internal flow, its
limits — including how it validates `baseApiUrl` — and its effects. Primary source:
[`VERA/Scripts/builder.sh`](https://github.com/Vonage/vonage-video-ios-app/blob/develop/VERA/Scripts/builder.sh).

## Internal flow

The generation block groups the tasks that run before Tuist. The exact sequence of
configuration tasks changes depending on the internal path taken; their outputs must
be ready before the workspace is generated. Afterwards, `tuist install` downloads
the SPM dependencies and `tuist generate --no-open` generates `VERA.xcworkspace`.
The SPM accessors are generated last because they depend on the assets Tuist derives.

<div align="center">
<svg viewBox="0 0 680 710" width="680" height="710" xmlns="http://www.w3.org/2000/svg" role="img" aria-label="Internal flow of builder.sh: preflight for Xcode, Homebrew, Python 3, and Tuist; configuration, generation, SPM assets, and optional launch">
  <defs>
    <marker id="builder-arrow" viewBox="0 0 10 10" refX="8" refY="5" markerWidth="6" markerHeight="6" orient="auto">
      <path d="M2 1L8 5L2 9" fill="none" stroke="#9a9a9a" stroke-width="1.5" stroke-linecap="round" stroke-linejoin="round"/>
    </marker>
  </defs>
  <!-- Group container -->
  <rect x="20" y="170" width="640" height="220" rx="10" fill="none" stroke="#e5e5e5" stroke-width="1" stroke-dasharray="5 4"/>
  <text x="340" y="190" text-anchor="middle" font-size="12" fill="#727272">Preparation before Tuist</text>
  <!-- Connectors -->
  <line x1="340" y1="80" x2="340" y2="92" stroke="#9a9a9a" stroke-width="1" marker-end="url(#builder-arrow)"/>
  <line x1="340" y1="144" x2="340" y2="170" stroke="#9a9a9a" stroke-width="1" marker-end="url(#builder-arrow)"/>
  <line x1="340" y1="390" x2="340" y2="414" stroke="#9a9a9a" stroke-width="1" marker-end="url(#builder-arrow)"/>
  <line x1="340" y1="470" x2="340" y2="490" stroke="#9a9a9a" stroke-width="1" marker-end="url(#builder-arrow)"/>
  <line x1="340" y1="546" x2="340" y2="566" stroke="#9a9a9a" stroke-width="1" marker-end="url(#builder-arrow)"/>
  <line x1="340" y1="624" x2="340" y2="644" stroke="#9a9a9a" stroke-width="1" marker-end="url(#builder-arrow)"/>
  <!-- Nodes -->
  <g>
    <rect x="190" y="18" width="300" height="62" rx="8" fill="#e7e8fd" stroke="#343ced" stroke-width="1.5"/>
    <text x="340" y="34" text-anchor="middle" dominant-baseline="central" font-size="14" font-weight="600" fill="#343ced">builder.sh</text>
    <text x="340" y="50" text-anchor="middle" dominant-baseline="central" font-size="11" fill="#343ced">Setup preflight</text>
    <text x="340" y="66" text-anchor="middle" dominant-baseline="central" font-size="11" fill="#343ced">Xcode · Homebrew · Python 3 · Tuist</text>
  </g>
  <g>
    <rect x="250" y="92" width="180" height="52" rx="8" fill="#f6f6f6" stroke="#e5e5e5" stroke-width="0.5"/>
    <text x="340" y="112" text-anchor="middle" dominant-baseline="central" font-size="14" font-weight="500" fill="#1b1b1b">Prepare inputs</text>
    <text x="340" y="129" text-anchor="middle" dominant-baseline="central" font-size="12" fill="#727272">root JSON → Config/</text>
  </g>
  <g>
    <rect x="35" y="205" width="290" height="70" rx="8" fill="#f6f6f6" stroke="#e5e5e5" stroke-width="0.5"/>
    <text x="180" y="230" text-anchor="middle" dominant-baseline="central" font-size="14" font-weight="500" fill="#1b1b1b">AppConfig.swift</text>
    <text x="180" y="251" text-anchor="middle" dominant-baseline="central" font-size="12" fill="#727272">app-config.json → Swift model</text>
  </g>
  <g>
    <rect x="355" y="205" width="290" height="70" rx="8" fill="#f6f6f6" stroke="#e5e5e5" stroke-width="0.5"/>
    <text x="500" y="230" text-anchor="middle" dominant-baseline="central" font-size="14" font-weight="500" fill="#1b1b1b">API environment</text>
    <text x="500" y="251" text-anchor="middle" dominant-baseline="central" font-size="12" fill="#727272">URL → Swift + entitlements</text>
  </g>
  <g>
    <rect x="35" y="290" width="290" height="70" rx="8" fill="#f6f6f6" stroke="#e5e5e5" stroke-width="0.5"/>
    <text x="180" y="315" text-anchor="middle" dominant-baseline="central" font-size="14" font-weight="500" fill="#1b1b1b">Theme + styles</text>
    <text x="180" y="336" text-anchor="middle" dominant-baseline="central" font-size="12" fill="#727272">theme.json → defaults</text>
  </g>
  <g>
    <rect x="355" y="290" width="290" height="70" rx="8" fill="#f6f6f6" stroke="#e5e5e5" stroke-width="0.5"/>
    <text x="500" y="315" text-anchor="middle" dominant-baseline="central" font-size="14" font-weight="500" fill="#1b1b1b">Signing.xcconfig</text>
    <text x="500" y="336" text-anchor="middle" dominant-baseline="central" font-size="12" fill="#727272">kept as-is; created if missing</text>
  </g>
  <g>
    <rect x="240" y="414" width="200" height="56" rx="8" fill="#f6f6f6" stroke="#e5e5e5" stroke-width="0.5"/>
    <text x="340" y="433" text-anchor="middle" dominant-baseline="central" font-size="14" font-weight="500" fill="#1b1b1b">tuist install</text>
    <text x="340" y="452" text-anchor="middle" dominant-baseline="central" font-size="12" fill="#727272">SPM dependencies</text>
  </g>
  <g>
    <rect x="240" y="490" width="200" height="56" rx="8" fill="#f6f6f6" stroke="#e5e5e5" stroke-width="0.5"/>
    <text x="340" y="509" text-anchor="middle" dominant-baseline="central" font-size="14" font-weight="500" fill="#1b1b1b">tuist generate</text>
    <text x="340" y="528" text-anchor="middle" dominant-baseline="central" font-size="12" fill="#727272">workspace + Derived</text>
  </g>
  <g>
    <rect x="240" y="566" width="200" height="58" rx="8" fill="#f6f6f6" stroke="#e5e5e5" stroke-width="0.5"/>
    <text x="340" y="588" text-anchor="middle" dominant-baseline="central" font-size="14" font-weight="500" fill="#1b1b1b">SPM asset accessors</text>
    <text x="340" y="607" text-anchor="middle" dominant-baseline="central" font-size="12" fill="#727272">from derived assets</text>
  </g>
  <g>
    <rect x="240" y="644" width="200" height="50" rx="8" fill="#f6f6f6" stroke="#e5e5e5" stroke-width="0.5"/>
    <text x="340" y="663" text-anchor="middle" dominant-baseline="central" font-size="14" font-weight="500" fill="#1b1b1b">Optional run</text>
    <text x="340" y="680" text-anchor="middle" dominant-baseline="central" font-size="12" fill="#727272">simulator or device</text>
  </g>
</svg>
</div>

Generation/configuration failures stop the process; the launch step is interactive
and best-effort.

## Scripts invoked by the builder

| Script | What it does | Order/usage |
|---|---|---|
| [`generateEnvironmentConstants.sh`](https://github.com/Vonage/vonage-video-ios-app/blob/develop/VERA/Scripts/generateEnvironmentConstants.sh) | Generates `VERAApp/VERA/App/Generated/EnvironmentConstants.swift` and updates `VERAApp/VERA/VERA.entitlements` with `applinks` and `webcredentials` for the URL's host. | The builder validates `baseApiUrl`, exports `BASE_API_URL`, and invokes it before generating the workspace. Run directly, it requires `BASE_API_URL`. Must run before `tuist generate` or `xcodebuild`. |
| [`generate-app-config.py`](https://github.com/Vonage/vonage-video-ios-app/blob/develop/VERA/Scripts/generate-app-config.py) | Converts `Config/app-config.json` into `VERAConfiguration/VERAConfiguration/AppConfig.swift`. | Turns `Config/app-config.json` into the Swift configuration model. `baseApiUrl` is resolved separately and feeds `generateEnvironmentConstants.sh`. |
| [`generate-app-theme.py`](https://github.com/Vonage/vonage-video-ios-app/blob/develop/VERA/Scripts/generate-app-theme.py) | Reads `Config/theme.json`; generates the semantic color assets, `BorderRadius.swift`, and `TypographyStyle.swift`. Adds any missing defaults to the JSON and persists them. | Normalizes `Config/theme.json` and generates the assets/styles the workspace consumes. |
| [`regenerateSigningConfig.sh`](https://github.com/Vonage/vonage-video-ios-app/blob/develop/VERA/Scripts/regenerateSigningConfig.sh) | Writes `Config/Signing.xcconfig` from `DEVELOPMENT_TEAM`, `MARKETING_VERSION`, and `CURRENT_PROJECT_VERSION`. If no versions are passed, it uses `1.5.1` and `1`. | The builder uses it to create the file when missing and to persist the Team ID once configured. |
| [`generate-spm-assets.py`](https://github.com/Vonage/vonage-video-ios-app/blob/develop/VERA/Scripts/generate-spm-assets.py) | Generates `VERACommonUI/VERACommonUI/Generated/SPMAssets+VERACommonUI.swift` from the assets Tuist produced. | Runs after `tuist generate`; depends on `VERACommonUI/Derived/Sources/TuistAssets+VERACommonUI.swift`. |

## Behavior and limits

- `builder.sh` runs from `VERA/` and uses strict Bash; prerequisite, configuration, or
  critical-generation failures stop the flow.
- `baseApiUrl` accepts `${VAR}` environment placeholders, but it must resolve to an
  absolute HTTP/HTTPS URL with a host before the environment constants and
  entitlements are generated.
- An existing signing configuration is kept as-is and is only created if missing. See
  [Configuration](CONFIGURATION.md#signing-configuration) for when a Team ID is
  required.
- Failures in `tuist install` or `tuist generate --no-open` stop generation. The SPM
  accessors are generated after the workspace.
- Building or launching on a simulator/device is optional and interactive; a failure
  there warns without invalidating the generated workspace.

## Effects and precautions

- When the ZIP downloaded from the MFE
  ([generation flow](https://confluence.vonage.com/display/VIDSOL/Starter+Kit+generation+alignment+session))
  includes an `app-config.json` or `theme.json` at the root, alongside `VERA/`,
  `builder.sh` moves each file that is present into `VERA/Config/` before validating
  it and generating code. This applies the MFE's configuration over the Starter Kit
  defaults; if those files are not present at the root, the ones in `VERA/Config/`
  are kept.

## See also

- [Repository Scripts](REPOSITORY_SCRIPTS.md) — standalone scripts that are not part
  of this flow.
- [Configuration](CONFIGURATION.md) — feature flags, theme, signing, and the
  per-step debugging fallback commands.
