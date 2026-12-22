# Important Project Scripts Management

This log helps locate the support scripts in the `Vonage/vonage-video-ios-app`
repository, understand when to use them, and keep a record of reviews and changes.
It excludes `builder.sh` and the scripts it invokes; the reference for that flow
lives in [Builder Flow Reference](BUILDER_FLOW_REFERENCE.md).

Execution paths indicate which directory to run the command from. Always review the
diff before keeping any generated changes.

## Operational log

| Script | Area | Function | Typical usage | Effects and precautions |
|---|---|---|---|---|
| [`scripts/format.sh`](https://github.com/Vonage/vonage-video-ios-app/blob/main/scripts/format.sh) | Quality | Checks or applies Swift code formatting. | From the root: `./scripts/format.sh --check` or `./scripts/format.sh --fix`. | `--check` validates; `--fix` can modify files. Requires `swift-format`. |
| [`scripts/generate-module.sh`](https://github.com/Vonage/vonage-video-ios-app/blob/main/scripts/generate-module.sh) | Scaffolding | Creates the structure of a VERA module and, optionally, its plugin. | From the root: `./scripts/generate-module.sh <ModuleName> [options]`. | Generates and modifies several project files. Review the arguments and the diff before integrating the scaffolding. |
| [`scripts/install-maestro.sh`](https://github.com/Vonage/vonage-video-ios-app/blob/main/scripts/install-maestro.sh) | UI testing | Installs or prepares Maestro and Java 17 for E2E tests. | From the root: `./scripts/install-maestro.sh`. | May install tools/dependencies on the local environment. Also used by the Maestro test runner. |
| [`scripts/run-maestro-tests.sh`](https://github.com/Vonage/vonage-video-ios-app/blob/main/scripts/run-maestro-tests.sh) | UI testing | Prepares and runs Maestro flows on the simulator; supports a single flow. | From the root: `./scripts/run-maestro-tests.sh [flow.yaml]`; `--online-mode` disables the mocks. | Manages the simulator, installs the app, and generates reports/logs. The default mode uses mocks; online mode contacts real services. |
| [`VERA/Scripts/generateOktaConfig.sh`](https://github.com/Vonage/vonage-video-ios-app/blob/main/VERA/Scripts/generateOktaConfig.sh) | Authentication | Generates `VERAApp/VERA/Resources/Okta.plist` from `OKTA_*` environment variables. | From `VERA/`: `./Scripts/generateOktaConfig.sh`. | Requires the mandatory Okta variables; the scope can default. Review the generated plist before including it in a change. |

## Change tracking

Update this table whenever a script's behavior, location, or invocation changes. Add
a row when an important tool is added, or remove the entry when it's removed from the
repository.

| Date | Script | Change or reason for review | Validation performed | Reviewer |
|---|---|---|---|---|
| | | | | |

## Checklist to maintain this registry

- Confirm the path and usage command against the current script.
- Note required inputs (arguments and environment variables) and relevant side effects.
- Indicate whether CI or another tool invokes the script, or whether it's run manually.
- Review the links whenever the default branch changes or a file moves.

## See also

- [Builder Flow Reference](BUILDER_FLOW_REFERENCE.md) — `builder.sh`'s own phases
  and the scripts it invokes.
