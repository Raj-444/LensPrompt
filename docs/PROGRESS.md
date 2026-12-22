# LensPrompt — Master Progress Tracker

Tracks every phase and requirement from [docs/Prompts.md](Prompts.md) and [docs/PRD-addendum.md](PRD-addendum.md).

**Legend:** `[x]` Done & verified · `[~]` Foundation built, expansion pending · `[ ]` Not started

---

## Phase Overview

| Phase | Name | Status | Verification |
|---|---|---|---|
| 1 | Foundation & Design System | `[x]` Done | XcodeGen, Swift 6, macOS 26 Liquid Glass, custom logo |
| 2 | Notch Engine | `[x]` Done | 8 unit tests passing (`NotchEngineTests`) |
| 3 | Script Manager & Manual Teleprompter | `[x]` Done | 11 unit tests passing (`ManualScrollEngineTests`, `ScriptStorageAndImportTests`) |
| 4 | Voice Tracking | `[x]` Done | 12 unit tests passing (`TextAlignmentServiceTests`, `VoiceTrackingEngineTests`) |
| 5 | Optional Module Architecture & Event Coordinator | `[x]` Done | `ModuleArchitectureTests` passing |
| 6 | Productivity (Expanded) | `[x]` Done | 5 unit tests passing (`ProductivityModuleTests`) |
| 7 | File Shelf (Expanded) | `[x]` Done | QuickLook, Finder actions, categories, favorites, search, missing-file handling (`FileShelfTests`) |
| 8 | Music Controls (Expanded) | `[x]` Done | Artwork, playback progress, app badge, volume controls (`MusicModuleTests`) |
| 9 | Clipboard Manager & System Monitor | `[x]` Done | 2 unit tests passing (`ClipboardAndSystemMonitorTests`) |
| 10 | Calendar & Reminders + Weather | `[x]` Done | EventKit Reminders + WeatherKit/Local Time with offline fallback (`WeatherAndRemindersTests`) |
| 11 | Hand Gestures (Expanded) | `[x]` Done | Two Fingers, Pinch, Closed Fist, custom mapping, hold & cooldown settings (`HandGestureClassifierTests`) |
| 12 | Advanced AI (Optional / Local-First) | `[x]` Done | On-device `LocalScriptAssistantService` (`NaturalLanguage`) + Script Coach (`LocalScriptAssistantTests`) |
| 13 | Integration, Testing & Release | `[x]` Done | 62 tests across 14 suites passing, `KNOWN_LIMITATIONS.md`, `README.md`, and verified Release DMG (`dist/LensPrompt-1.0.0.dmg`) |

---

## Detailed Checklist

### Phase 1 — Foundation & Design System
- [x] XcodeGen `project.yml` (Swift 6, macOS 26, Apple Silicon, unit test target)
- [x] App Sandbox entitlements (Audio Input, Camera, Calendar, Apple Events, User-Selected Read-Only)
- [x] Usage descriptions in `Info.plist`
- [x] Custom Apple-native macOS app icon (`AppIcon.appiconset` + `LensPromptLogo.imageset`)
- [x] Dark-first native macOS 26 Liquid Glass UI (`.glassEffect`, `GlassEffectContainer`)
- [x] Onboarding screen, Settings window (`⌘,`), Keyboard shortcuts, VoiceOver labels, Reduced Motion support

### Phase 2 — Notch Engine
- [x] Borderless, non-activating `NSPanel` (`canBecomeKey = false`, `canBecomeMain = false`)
- [x] Shows on all Spaces & over full-screen apps (`.statusBar`, `.canJoinAllSpaces`, `.fullScreenAuxiliary`)
- [x] Notch detection via `NSScreen.safeAreaInsets`, `auxiliaryTopLeftArea`, `auxiliaryTopRightArea`
- [x] Flush black notch extension (notched displays) & floating top-centre panel (non-notch displays)
- [x] Compact & Expanded sizes + dynamic height for active widget + display change repositioning

### Phase 3 — Script Manager & Manual Teleprompter
- [x] SwiftData `Script` model + `ScriptStorageService` (create, edit, rename, delete, favorite, search, autosave)
- [x] Word count & estimated reading duration
- [x] Import TXT & Markdown (with 10 MB safety cap)
- [x] Manual scrolling (time-based, Play/Pause/Restart, 3s countdown, Slow/Normal/Fast/Custom speeds, trackpad scroll, hover pause, near-zero idle CPU)
- [x] Global Carbon hotkeys (`⌥⌘Space`, `⌥⌘↑`, `⌥⌘↓`, `⌥⌘F`, `⌥⌘P`)
- [x] Save & restore reading position per script
- [x] Reading appearance (font family/size/weight, color, opacity, line/paragraph spacing, alignment, mirror mode, Focus Mode)
- [ ] PDF import (deferred — V1 addendum specifies plain text & Markdown first)

### Phase 4 — Voice Tracking
- [x] `AVAudioEngine` + macOS 26 `SpeechAnalyzer` / `SpeechTranscriber` (on-device English, partial/volatile results)
- [x] `TextAlignmentService` (pure Swift rolling-window fuzzy DP alignment, case/punctuation/number normalization, wrong words, fillers, repeated phrases, skipped/re-read sentences, off-script hold)
- [x] Microphone selection, permission handling & denial UI, on-device model download progress
- [x] Word highlighting, previous-text dimming, smooth auto-scroll, manual word-click correction
- [x] Immediate microphone teardown when tracking stops

### Phase 5 — Optional Module Architecture & Smart Interaction
- [x] `ModuleIdentifier` & `LensPromptModule` protocol
- [x] Centralized `EventCoordinator` (`recordingStarted`, `recordingStopped`, `focusModeChanged`, `prompterVisibilityChanged`, `moduleEnabled`, `moduleDisabled`, `gestureDetected`, `filesDropped`, `displayChanged`)
- [x] `ModuleRegistry` enforcing single-active-widget notch priority (never stacks multiple widgets simultaneously)
- [x] Recording workflow auto-hide & restore of active notch widget
- [x] Reduced Motion accessibility support (`accessibilityReduceMotion`)
- [x] Unit tests (`ModuleArchitectureTests`)

### Phase 6 — Productivity
- [x] Pomodoro timer (25/5/15m, Start/Pause/Reset/Skip, zero idle CPU)
- [x] EventKit read-only next meeting countdown
- [x] Stopwatch & custom countdown timer (`StopwatchAndCountdown.swift`)
- [x] Quick tasks, daily goals, streak tracking, session history (`SwiftData`: `QuickTask`, `FocusSessionRecord`, `ProductivityStatsCalculator`)
- [x] Break reminder notifications (`UserNotifications`: `ProductivityNotificationService`)
- [x] Productivity Dashboard screen (`ProductivityDashboardView`)

### Phase 7 — File Shelf
- [x] Drag files onto notch, hold URL references only, drag out, remove, clear
- [x] Missing/moved file availability detection (`refreshAvailability`)
- [x] QuickLook preview (`FileShelfQuickLookController`), Copy path, Reveal in Finder, Open
- [x] Favorites, search, PDF/image/video/document categorization, and `FileShelfDashboardView`

### Phase 8 — Music Controls
- [x] Apple Music & Spotify via public Apple Events (play/pause, next, previous, title, artist, closed-app & permission-denied handling)
- [x] Album artwork (`AsyncImage`), playback progress bar, supported app badge, volume controls (`adjustVolume`)

### Phase 9 — Clipboard Manager & System Monitor
- [x] Clipboard Manager (`ClipboardManagerEngine` + `ClipboardDashboardView`, concealed password-manager guard, links/favorites/search/clear)
- [x] System Monitor (`SystemMonitorEngine`, CPU/RAM/Battery/Network/Storage via documented macOS APIs, zero idle CPU when disabled/reading)

### Phase 10 — Calendar & Reminders + Weather
- [x] Upcoming calendar event countdown (`EventKit`)
- [x] Read-only Reminders provider (`EventKitRemindersProvider` with Swift 6 nonisolated bridging)
- [x] Weather & Quick Info (`WeatherEngine` with `WeatherKit`, local time, and graceful offline/unprovisioned fallback)

### Phase 11 — Hand Gestures
- [x] Vision hand pose detection (in-memory only, ~10 FPS), Open Palm, Swipe L/R, Thumb Up/Down, confidence/hold/cooldown guards
- [x] Two Fingers (next section), Pinch (configurable), Closed Fist (hide overlay)
- [x] Custom gesture mapping + hold duration & cooldown sliders in Settings → Modules

### Phase 12 — Advanced AI (Local-First / Optional)
- [x] Extensible `ScriptAssistantProviding` protocol + 100% on-device `LocalScriptAssistantService` (readability, long-sentence warnings, filler word detection, WPM speech pacing analytics, key points)
- [x] Optional **Script Coach** popover in `ScriptEditorView` (zero cloud APIs required)

### Phase 13 — Final Integration, Testing & Release
- [x] Release build config, versioning (`1.0.0`), DMG packaging script (`scripts/build_dmg.sh`)
- [x] Full unit test suite verified (**62 tests across 14 suites**, 0 failures, 0 Swift compiler warnings)
- [x] Documentation completed (`README.md`, `docs/PROGRESS.md`, `docs/KNOWN_LIMITATIONS.md`)
- [x] Fresh Release DMG built and verified (`dist/LensPrompt-1.0.0.dmg`)
