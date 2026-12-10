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

```mermaid
flowchart TD
    builder["builder.sh<br/>Setup preflight<br/>Xcode · Homebrew · Python 3 · Tuist"]
    inputs["Prepare inputs<br/>root JSON → Config/"]
    install["tuist install<br/>SPM dependencies"]
    generate["tuist generate<br/>workspace + Derived"]
    assets["SPM asset accessors<br/>from derived assets"]
    run["Optional run<br/>simulator or device"]

    builder --> inputs
    inputs --> prep

    subgraph prep["Preparation before Tuist"]
        direction LR
        config["AppConfig.swift<br/>app-config.json → Swift model"]
        env["API environment<br/>URL → Swift + entitlements"]
        theme["Theme + styles<br/>theme.json → defaults"]
        signing["Signing.xcconfig<br/>kept as-is; created if missing"]
        config ~~~ env ~~~ theme ~~~ signing
    end

    prep --> install --> generate --> assets --> run

    classDef entry fill:#e7e8fd,stroke:#343ced,stroke-width:2px,color:#343ced,font-weight:600
    classDef step fill:#f6f6f6,stroke:#c7c7c7,stroke-width:1px,color:#1b1b1b
    classDef optional fill:#fff4e0,stroke:#e8a33d,stroke-width:1px,color:#7a4a00

    class builder entry
    class inputs,install,generate,assets,config,env,theme,signing step
    class run optional

    style prep fill:#fafafa,stroke:#d0d0d0,stroke-dasharray:4 3
```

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
