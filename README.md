# LensPrompt

A native macOS 26 (Apple Silicon, Swift 6, SwiftUI + AppKit) notch teleprompter and modular companion app.

## Requirements
- macOS 26.0+ on Apple Silicon (`arm64`)
- Xcode 26+
- [XcodeGen](https://github.com/yonaskolb/XcodeGen) (`brew install xcodegen`)

## Build & Run
```zsh
xcodegen generate
open LensPrompt.xcodeproj
```
In Xcode, select the **LensPrompt** scheme and **My Mac**, then press **`⌘R`** to run or **`⌘U`** to run all unit tests.

## Command-Line Build & Test
```zsh
xcodegen generate
xcodebuild -scheme LensPrompt -destination 'platform=macOS' build
xcodebuild -scheme LensPrompt -destination 'platform=macOS' test
```

## Create Release DMG
```zsh
./scripts/build_dmg.sh
```
Output: `dist/LensPrompt-1.0.0.dmg`. For signed & notarised distribution (requires a paid Apple Developer account), pass `SIGNING_IDENTITY` and `NOTARY_PROFILE` environment variables (see comments in [scripts/build_dmg.sh](scripts/build_dmg.sh)).

## Documentation
- [docs/PRD.md](docs/PRD.md) — Core product requirements
- [docs/PRD-addendum.md](docs/PRD-addendum.md) — Modular architecture & overrides
- [docs/PROGRESS.md](docs/PROGRESS.md) — Phase-by-phase progress tracker
- [docs/KNOWN_LIMITATIONS.md](docs/KNOWN_LIMITATIONS.md) — Platform & signing notes
