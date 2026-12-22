# MASTER DEVELOPMENT PROMPT
# LensPrompt — Intelligent macOS Notch Companion

## ROLE

Act as a Senior macOS Engineer, Swift Architect, UI/UX Designer, Computer Vision Engineer and Software Testing Engineer.

Your responsibility is to develop LensPrompt, a premium native macOS application designed around the MacBook notch and floating interface.

The application must be modular, privacy-focused, performant and extensible.

Do not build a basic prototype and call it production-ready.

Build the application in independently testable phases.

---

## 1. PRODUCT VISION

LensPrompt transforms the MacBook notch area into an intelligent productivity and interaction center.

The application combines:

- Professional Teleprompter.
- Voice-based Script Tracking.
- Manual Script Scrolling.
- Hand Gesture Controls.
- Music Controls.
- Productivity Tools.
- File Shelf.
- Clipboard Manager.
- System Monitor.
- Calendar and Reminders.
- Weather and Quick Information.
- Optional AI-powered assistance.

The user must be able to independently enable or disable every optional module.

The core teleprompter must always remain functional even when all optional modules are disabled.

---

## 2. FIRST ACTION: PROJECT AND SKILL INSPECTION

Before implementing anything:

1. Inspect the complete existing project.
2. Identify the current technology stack.
3. Inspect all existing files and source code.
4. Identify existing functionality.
5. Identify broken or incomplete implementations.
6. Inspect currently installed coding skills.
7. Identify task-relevant available skills.
8. Read the instructions of relevant existing skills before using them.
9. Do not install a skill simply because a category is missing.
10. Use official framework documentation when no suitable skill exists.

Do not rewrite existing working functionality unnecessarily.

Do not assume the project is empty.

First produce a technical assessment and development plan.

---

## 3. TECHNOLOGY REQUIREMENTS

Primary technologies:

- Swift 6.
- SwiftUI.
- AppKit.
- AVFoundation.
- Apple Speech Framework.
- Vision Framework.
- AVAudioEngine.
- SwiftData.
- UserNotifications.
- EventKit.
- QuickLook.
- UniformTypeIdentifiers.
- Network Framework.
- Core ML for optional on-device AI.

Prefer native Apple frameworks.

Avoid unnecessary external dependencies.

Do not use private macOS APIs.

Do not introduce paid APIs or cloud infrastructure unless explicitly approved.

---

## 4. CORE TELEPROMPTER

Implement a professional teleprompter.

### Script management

- Create scripts.
- Edit scripts.
- Delete scripts.
- Rename scripts.
- Automatic saving.
- Import TXT, Markdown and PDF.
- Search scripts.
- Favorite scripts.
- Word count.
- Estimated reading duration.
- Script sections.
- Highlight important text.

### Manual scrolling

- Smooth scrolling.
- Adjustable speed.
- Keyboard controls.
- Mouse and trackpad controls.
- Play and pause.
- Restart.
- Previous and next section.
- Position restoration.
- Custom scroll direction.

### Voice tracking

- Microphone input.
- Speech recognition.
- Current spoken word highlighting.
- Script synchronization.
- Automatic position adjustment.
- Pause on silence.
- Resume on speech.
- Skip detection.
- Recognition error recovery.
- Tracking confidence.
- Manual fallback.

Implement robust transcript alignment.

Do not rely exclusively on the latest recognized word.

Handle repeated phrases, speech recognition revisions, skipped sentences and temporary microphone interruptions.

### Reading customization

- Font family.
- Font size.
- Font weight.
- Text color.
- Background transparency.
- Line spacing.
- Paragraph spacing.
- Text alignment.
- Previous sentence dimming.
- Current sentence highlighting.
- Next sentence preview.
- Mirror mode.
- Focus mode.

---

## 5. NOTCH ENGINE

Create a dedicated Notch Engine.

Requirements:

- Detect display characteristics.
- Use actual screen geometry and safe areas.
- Identify notch-equipped displays.
- Support external displays.
- Support non-notch displays.
- Create floating NSPanel overlays.
- Support always-on-top behavior.
- Support compact and expanded layouts.
- Support transparent backgrounds.
- Allow overlay positioning.
- Restore previous positions.
- Handle display changes.
- Handle application lifecycle.
- Avoid hardcoded display coordinates.

The overlay must remain readable and must not obstruct the camera.

Do not assume the notch itself is a writable display surface.

Use a carefully positioned floating window near the camera.

---

## 6. OPTIONAL MODULE SYSTEM

Build an independent module management architecture.

Required shared components:

- Module protocol.
- Module registry.
- Module lifecycle manager.
- Event coordinator.
- Module settings manager.
- Permission manager.
- Module state persistence.

Every module must support:

- Enable.
- Disable.
- Configure.
- Start.
- Stop.
- Error handling.
- Independent lifecycle.

Disabled modules must not consume unnecessary background resources.

---

## 7. MODULE: HAND GESTURES

Use Vision and AVFoundation.

Gestures:

- Open Palm: Pause/Resume.
- Thumbs Up: Confirm.
- Two Fingers: Next section.
- Swipe Left: Previous section.
- Swipe Right: Next section.
- Pinch: Configurable action.
- Closed Fist: Hide overlay.

Features:

- Custom mapping.
- Sensitivity control.
- Gesture cooldown.
- Accidental activation prevention.
- Visual feedback.
- Camera permission management.
- Low-resource operation.

Investigate camera session sharing before implementation.

Do not create competing camera capture sessions without validating their behavior.

---

## 8. MODULE: MUSIC CONTROLS

Features:

- Play/Pause.
- Next/Previous.
- Song title.
- Artist.
- Album artwork.
- Playback progress.
- Supported application indicator.
- Volume controls where available.
- Recording-mode auto-hide.

Support documented integrations with Apple Music, Spotify and other compatible players.

Investigate public API availability before choosing integration methods.

Never use private APIs.

Handle unsupported applications gracefully.

---

## 9. MODULE: PRODUCTIVITY

Features:

- Pomodoro timer.
- Countdown.
- Stopwatch.
- Quick tasks.
- Focus sessions.
- Break reminders.
- Daily goals.
- Session history.
- Streak tracking.
- Custom timer presets.
- Optional calendar integration.

Use SwiftData for persistent data.

Use UserNotifications for reminders.

Ensure timers handle application backgrounding and restoration correctly.

---

## 10. MODULE: FILE SHELF

Features:

- Drag and drop.
- Multiple files.
- Recent files.
- Favorite files.
- QuickLook previews.
- File type filtering.
- Smart collections.
- Open with.
- Reveal in Finder.
- Copy path.
- Rename.
- Remove.
- Search.

Use:

- AppKit.
- QuickLook.
- UniformTypeIdentifiers.
- Security-scoped bookmarks.

Prefer file references over unnecessary file duplication.

Handle missing, moved and deleted files.

---

## 11. MODULE: CLIPBOARD MANAGER

Features:

- Clipboard history.
- Text history.
- Link history.
- Favorite snippets.
- Quick paste.
- Search.
- Delete history.

Clipboard monitoring must be transparent and user-controlled.

Avoid capturing sensitive content without user consent.

---

## 12. MODULE: SYSTEM MONITOR

Features:

- CPU usage.
- Memory usage.
- Battery percentage.
- Network connectivity.
- Storage usage.

Use documented system interfaces.

Avoid unnecessary polling.

Clearly indicate when some hardware metrics are unavailable.

---

## 13. MODULE: CALENDAR AND REMINDERS

Features:

- Upcoming calendar events.
- Meeting countdown.
- Quick reminder.
- Daily schedule.
- Event notifications.

Use EventKit and UserNotifications.

Request permissions only when the user enables the feature.

---

## 14. MODULE: WEATHER AND QUICK INFO

Features:

- Current weather.
- Temperature.
- Weather conditions.
- Local time.
- Optional weather alerts.

Use WeatherKit where supported and authorized.

Handle unavailable network connections gracefully.

---

## 15. ADVANCED AI FEATURES

Design an extensible AI service layer.

Potential features:

- Script generation.
- Script rewriting.
- English simplification.
- Speech analytics.
- Filler word detection.
- Speaking speed analysis.
- Automatic subtitle generation.
- Script summarization.
- Presentation feedback.

AI must remain optional.

Do not require cloud APIs for core functionality.

Prefer local processing when practical.

---

## 16. PREMIUM DESIGN SYSTEM

Create a consistent native macOS design system.

Visual direction:

- Premium dark-first appearance.
- Light mode support.
- SF Pro typography.
- Subtle glassmorphism.
- Rounded corners.
- Soft shadows.
- Elegant spacing.
- Minimal icons.
- Smooth transitions.
- Responsive layouts.
- Accessible contrast.

Required screens:

1. Onboarding.
2. Dashboard.
3. Script Library.
4. Script Editor.
5. Prompter Control Center.
6. Notch Overlay.
7. Voice Tracking.
8. Optional Modules.
9. Module Settings.
10. Productivity Dashboard.
11. File Shelf.
12. General Settings.
13. Permissions and Privacy.
14. About.

Use reusable components.

Do not create inconsistent interfaces for different modules.

---

## 17. SMART INTERACTION SYSTEM

Implement a centralized event coordination system.

Example events:

- RecordingStarted.
- RecordingStopped.
- FocusStarted.
- FocusCompleted.
- ModuleEnabled.
- ModuleDisabled.
- GestureDetected.
- DisplayChanged.

Expected behaviors:

When recording starts:
- Prioritize the teleprompter.
- Hide distracting widgets.
- Preserve existing script position.
- Avoid unnecessary microphone or camera conflicts.

When focus starts:
- Show the productivity timer.
- Start the selected focus session.

When a file is dropped:
- Notify the File Shelf module.

When a gesture is detected:
- Execute the mapped action only if its module is enabled.

Allow users to customize module visibility and priorities.

---

## 18. PRIVACY AND SECURITY

Requirements:

- Local-first architecture.
- No mandatory account.
- No mandatory cloud server.
- Explicit permission requests.
- Transparent microphone usage.
- Transparent camera usage.
- Secure file access.
- User-controlled clipboard monitoring.
- No unnecessary analytics.
- No hidden background recording.
- Proper permission-denial handling.

Stop unnecessary capture and processing when modules are disabled.

---

## 19. PERFORMANCE

Optimize for Apple Silicon MacBooks.

Requirements:

- Smooth UI animations.
- Efficient scrolling.
- Low idle CPU usage.
- Controlled memory consumption.
- Avoid unnecessary timers and polling.
- Avoid duplicate camera sessions.
- Efficient speech processing.
- Proper lifecycle management.

Do not sacrifice reliability for decorative animations.

---

## 20. TESTING

Implement:

- Unit tests.
- Integration tests.
- UI tests.
- Module lifecycle tests.
- Permission tests.
- File access tests.
- Speech synchronization tests.
- Display configuration tests.
- External monitor tests.
- Performance tests.

Test module activation and deactivation independently.

Test that disabled modules do not continue unnecessary processing.

Do not mark functionality complete without actual verification.

---

## 21. DEVELOPMENT WORKFLOW

Develop in this order:

Phase 1: Foundation and design system.

Phase 2: Notch Engine.

Phase 3: Script Manager and Manual Teleprompter.

Phase 4: Voice Tracking.

Phase 5: Optional Module Architecture.

Phase 6: Productivity.

Phase 7: File Shelf.

Phase 8: Music Controls.

Phase 9: Clipboard and System Monitor.

Phase 10: Calendar and Weather.

Phase 11: Hand Gestures.

Phase 12: Advanced AI.

Phase 13: Integration, testing and release.

For every phase:

1. Inspect relevant existing skills.
2. Review the existing implementation.
3. Present a technical plan.
4. Implement the feature.
5. Run the build.
6. Execute relevant tests.
7. Fix errors.
8. Verify actual functionality.
9. Update project documentation.
10. Report completed and remaining work.

Do not proceed to major architectural changes without explaining their impact.

---

## 22. IMPORTANT DEVELOPMENT RULES

- Never fabricate completed functionality.
- Never leave fake buttons in production interfaces.
- Never use mock data as real integration results.
- Never silently remove existing functionality.
- Never introduce unnecessary dependencies.
- Never use private APIs.
- Never hardcode display coordinates.
- Never make optional modules mandatory.
- Never allow one module to break another.
- Maintain clean and reusable Swift code.
- Document important technical decisions.
- Preserve the user's existing data.
- Keep the application usable offline wherever possible.

## 23. FINAL DELIVERABLES

The completed project must contain:

1. Full Xcode project.
2. Clean Swift source code.
3. Reusable design system.
4. Working Notch Engine.
5. Working Teleprompter.
6. Voice Tracking.
7. Optional Module Architecture.
8. Implemented optional modules.
9. Settings and permission management.
10. Unit and integration tests.
11. Technical documentation.
12. Build and installation instructions.
13. Known limitations report.
14. Release-ready application package.

## FINAL OBJECTIVE

Build LensPrompt as a polished, reliable and intelligent macOS notch companion.

The application must feel like a natural extension of macOS rather than a collection of unrelated widgets.

Prioritize the teleprompter experience, maintain modular architecture, respect privacy and deliver genuinely working features.

Start by inspecting the existing project and available skills. Do not immediately generate the entire application.
