# Scripts

Build, test and packaging. Each script finds the repository from its own path, so it runs from any directory.

## What is here

| Script | Does |
|---|---|
| `test.sh` | Runs the unit tests. Adds the paths Swift Testing needs when only the Command Line Tools are installed |
| `build-app.sh` | Builds and signs the app bundle. `--dev` for the debug build, `--universal` for arm64 and x86_64 |
| `make-dmg.sh` | Packs `dist/Knurl.app` into `dist/Knurl-<version>.dmg`, building the app first if it is missing |
| `make-icon.swift` | Draws `Resources/AppIcon.icns` |
| `readme-images.py` | Renders the app's views and makes `docs/images` from them. Needs Pillow |

## Inputs

| Read | For |
|---|---|
| `docs/development.md` | What each script is for, signing, and the release steps |
| `VERSION` | The version every script uses |

## Process

1. Change the script. Keep `set -euo pipefail`, and keep paths relative to `ROOT`.
2. Run it from another directory, once plain and once with each flag you touched.
3. For `build-app.sh`: run it with and without `--dev`. Both check their own binary, the release one for the absence of every developer tool, the dev one for their presence.

## Outputs

| Script | Leaves |
|---|---|
| `build-app.sh` | `dist/Knurl.app` or `dist/Knurl Dev.app`, signed, with a summary of what it built |
| `make-dmg.sh` | `dist/Knurl-<version>.dmg`, verified |
| `readme-images.py` | Every file in `docs/images`, written afresh |

## Do not

- Add a step that needs Xcode, a network connection or a paid developer account to an ordinary build.
- Rebuild `dist/Knurl Dev.app` while somebody has it open. The signature changes, and with it the Accessibility permission.
- Remove the marker check from `build-app.sh`. It is what keeps the developer tools out of the product.
