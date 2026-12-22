# LensPrompt rules

- Read docs/PRD.md before any task.
- Native macOS app. Swift 6, SwiftUI, AppKit only where SwiftUI is not enough.
- Deployment target: macOS 26. Apple Silicon.
- Project is generated with XcodeGen from project.yml. Never edit .xcodeproj by hand.
- No third-party dependencies without asking first.
- Speech: SpeechAnalyzer / SpeechTranscriber, on-device. English only in V1.
- Do not use APIs from memory if unsure. Check the SDK or Apple documentation.
- After every change run:
  xcodegen generate
  xcodebuild -scheme LensPrompt -destination 'platform=macOS' build
  Fix all errors before reporting done.
- Run tests with the same command, using test instead of build.
- Work on one phase only. Do not add features from later phases.
- The developer is new to macOS. Explain any manual step in simple words.
- Commit to git after each working phase.
- Also read docs/PRD-addendum.md. It overrides PRD.md.
- Each optional module lives in Features/<ModuleName>/ and can be switched off.
- Camera frames are processed in memory only. Never save or send them.