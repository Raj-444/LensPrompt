# LensPrompt
## Product Requirements Document (PRD)

**Version:** 1.0  
**Platform:** macOS  
**Technology:** Swift, SwiftUI, AppKit, Speech, AVFoundation  
**Product Category:** Native macOS Teleprompter

---

## 1. Product Overview

LensPrompt is a premium macOS teleprompter application designed to help users deliver natural presentations, tutorials, educational videos, meetings, and recorded speeches without visibly looking away from the camera.

The application uses the MacBook's notch area as a visual reference and positions a compact floating teleprompter close to the camera.

Users can read scripts using two modes:

1. Manual Mode — The user controls script scrolling.
2. Voice Tracking Mode — The application listens to the user's speech and automatically synchronizes the displayed script with spoken words.

The application should feel like a native macOS utility, with a premium interface, smooth animations, minimal distractions, and low resource consumption.

## 2. Product Goals

- Improve natural eye contact during video recording.
- Reduce visible eye movement while reading scripts.
- Provide smooth and customizable teleprompter functionality.
- Automatically follow spoken words.
- Support multiple scripts and reading sessions.
- Work without requiring a cloud account.
- Maintain user privacy with local-first processing.
- Provide an elegant macOS-native experience.

## 3. Target Users

- Content creators
- YouTubers
- Students
- Teachers
- Online presenters
- Software developers recording tutorials
- Professionals attending online presentations
- People who struggle to memorize long scripts

## 4. Core Features

### 4.1 Dashboard

The dashboard is the main application screen.

Features:
- Create new script.
- Import existing script.
- Recently used scripts.
- Favorite scripts.
- Search scripts.
- Delete and rename scripts.
- View word count.
- Estimated reading duration.
- Quick access to teleprompter mode.

### 4.2 Script Editor

Users can create and manage scripts.

Features:
- Rich text editing.
- Automatic saving.
- Copy and paste.
- Import TXT, Markdown and PDF.
- Font size adjustment.
- Paragraph spacing.
- Script section management.
- Word count.
- Estimated speaking time.
- Highlight important sentences.
- Keyboard shortcuts.

### 4.3 Notch Prompter Engine

This is the application's primary feature.

Requirements:
- Detect the Mac display's notch and safe-area geometry.
- Position the teleprompter close to the camera.
- Support compact and expanded layouts.
- Floating transparent window.
- Adjustable width and height.
- Adjustable text size.
- Adjustable text alignment.
- Smooth scrolling.
- Always-on-top mode.
- Hide/show controls.
- Full-screen reading mode.
- Automatically restore the previous reading position.

The application must also support Mac displays without a notch through a configurable floating overlay.

### 4.4 Manual Scrolling Mode

Users control script movement.

Features:
- Play and pause.
- Scroll up and down.
- Adjustable scrolling speed.
- Speed presets.
- Keyboard shortcuts.
- Mouse and trackpad control.
- Restart script.
- Jump to selected paragraph.
- Adjustable scroll direction.

Speed presets:
- Slow
- Normal
- Fast
- Custom

### 4.5 Voice Tracking Mode

Voice tracking is the application's most important intelligent feature.

The application uses microphone input and speech recognition to synchronize the script with the user's spoken words.

Features:
- Microphone selection.
- Start and stop voice tracking.
- Real-time speech recognition.
- Current spoken word highlighting.
- Automatic script position adjustment.
- Pause when the user stops speaking.
- Resume when speech continues.
- Handle small reading mistakes.
- Recover when the user skips a sentence.
- Display tracking confidence.
- Manual correction when recognition fails.

Expected workflow:

1. User opens a script.
2. User enables Voice Tracking.
3. User grants microphone and speech recognition permissions.
4. Application listens to the user's speech.
5. Speech is converted into text.
6. Recognized words are matched against the script.
7. Current script position updates automatically.
8. User continues reading naturally.

Important implementation requirement:

Do not simply advance the script according to the latest recognized word. Implement text alignment with a rolling context window to handle recognition errors, repeated words, skipped sentences and speech recognition delays.

### 4.6 Reading Appearance

Users should be able to customize the reading experience.

Features:
- Font selection.
- Font size.
- Font weight.
- Text color.
- Background transparency.
- Line spacing.
- Paragraph spacing.
- Text alignment.
- Current sentence highlighting.
- Previous text dimming.
- Next sentence preview.
- Mirror text mode.
- Light and dark themes.

### 4.7 Focus Mode

A distraction-free interface for recording sessions.

Features:
- Hide unnecessary controls.
- Keep the script visible.
- Disable accidental window movement.
- Keyboard-based controls.
- Optional countdown.
- Restore previous session.

### 4.8 Settings

General:
- Launch at login.
- Default reading mode.
- Default scrolling speed.
- Default font.
- Default window position.

Appearance:
- Theme.
- Transparency.
- Text styling.
- Animation settings.

Voice:
- Microphone selection.
- Speech recognition language.
- Recognition sensitivity.
- Tracking delay adjustment.

Privacy:
- Microphone permissions.
- Speech recognition permissions.
- Local data management.
- Clear session history.

## 5. UI/UX Design Specification

Design philosophy:

Premium macOS design inspired by Apple's native applications.

Visual characteristics:
- Dark-first interface.
- Native macOS typography.
- Rounded corners.
- Subtle glass effects.
- Soft shadows.
- Minimal icons.
- Smooth transitions.
- Consistent spacing.
- No unnecessary visual elements.

### Screen 1: Welcome Screen

- LensPrompt logo.
- Short product introduction.
- Get Started button.
- Permission explanation.
- Initial setup.

### Screen 2: Dashboard

- Sidebar navigation.
- Recent scripts.
- Create Script button.
- Search.
- Script cards.
- Word count and estimated duration.

### Screen 3: Script Editor

- Script title.
- Editing area.
- Formatting toolbar.
- Word count.
- Estimated reading time.
- Save status.
- Start Prompter button.

### Screen 4: Prompter Control Center

- Script preview.
- Manual/Voice mode selector.
- Font controls.
- Speed controls.
- Position settings.
- Start button.

### Screen 5: Notch Prompter Overlay

- Compact floating text panel.
- Script text positioned near the camera.
- Current sentence indicator.
- Minimal playback controls.
- Expand/collapse option.
- Transparent background.

### Screen 6: Voice Tracking Interface

- Microphone status.
- Listening indicator.
- Recognized words.
- Current sentence highlight.
- Tracking confidence.
- Pause/resume.

### Screen 7: Settings

- General settings.
- Appearance settings.
- Voice tracking settings.
- Keyboard shortcuts.
- Privacy settings.
- About LensPrompt.

## 6. Technical Architecture

### Technology Stack

| Component | Technology |
|---|---|
| Programming | Swift |
| UI | SwiftUI |
| Window management | AppKit |
| Speech recognition | Apple Speech Framework |
| Audio input | AVAudioEngine |
| Text alignment | Custom Swift engine |
| Persistence | SwiftData |
| Preferences | UserDefaults |
| Animations | SwiftUI |
| Packaging | Xcode |

### Architecture

```text
LensPrompt
│
├── Application Layer
│   ├── App Entry
│   ├── Navigation
│   └── App State
│
├── Presentation Layer
│   ├── Dashboard
│   ├── Script Editor
│   ├── Settings
│   └── Prompter Controls
│
├── Notch Engine
│   ├── Display Detection
│   ├── Safe Area Detection
│   ├── Floating Window
│   └── Overlay Positioning
│
├── Reading Engine
│   ├── Manual Scrolling
│   ├── Voice Tracking
│   ├── Text Synchronization
│   └── Position Management
│
├── Speech Engine
│   ├── Microphone Input
│   ├── Speech Recognition
│   ├── Transcript Processing
│   └── Language Configuration
│
└── Data Layer
    ├── Script Storage
    ├── User Preferences
    └── Session History
```

### Recommended project structure

```text
LensPrompt/
│
├── App/
│   ├── LensPromptApp.swift
│   └── AppCoordinator.swift
│
├── Features/
│   ├── Dashboard/
│   ├── ScriptEditor/
│   ├── Prompter/
│   ├── VoiceTracking/
│   ├── Settings/
│   └── Onboarding/
│
├── Core/
│   ├── NotchEngine/
│   ├── SpeechEngine/
│   ├── ReadingEngine/
│   └── WindowManager/
│
├── Models/
│   ├── Script.swift
│   ├── ReadingSession.swift
│   └── UserPreferences.swift
│
├── Services/
│   ├── ScriptStorageService.swift
│   ├── SpeechRecognitionService.swift
│   └── TextAlignmentService.swift
│
├── Resources/
│   ├── Assets.xcassets
│   └── Fonts/
│
└── Tests/
    ├── UnitTests/
    └── UITests/
```

## 7. Non-Functional Requirements

Performance:
- Smooth scrolling.
- Responsive UI.
- Low idle CPU usage.
- No unnecessary background processing.
- Graceful handling of speech recognition delays.

Privacy:
- Local-first script storage.
- No mandatory account.
- No mandatory cloud server.
- No script upload to external servers.
- Explain that Apple speech recognition may use Apple's servers depending on device and API configuration.
- Stop microphone capture when tracking stops.

Compatibility:
- Apple Silicon support.
- Support for the target Mac's native display resolution.
- Handle external monitors.
- Handle display changes.
- Support notch and non-notch screens.

Accessibility:
- Keyboard navigation.
- Adjustable font size.
- High contrast.
- VoiceOver-friendly controls.

## 8. Out of Scope for Version 1

The following features will not be implemented in the initial release:

- Video recording.
- Video editing.
- AI script generation.
- AI voice generation.
- Cloud synchronization.
- User accounts.
- Team collaboration.
- Automatic subtitle generation.
- Paid subscriptions.

These can be considered for future versions.

## 9. Success Criteria

Version 1 will be considered successful when:

1. Users can create, edit and save scripts.
2. Notch overlay displays scripts correctly.
3. Manual scrolling works smoothly.
4. Voice tracking follows spoken script accurately under normal conditions.
5. Users can switch between manual and voice tracking.
6. The overlay remains usable during other applications.
7. Application handles microphone permission denial gracefully.
8. Application works without a cloud account.
9. Script and settings persist after restarting the application.

## 10. Future Product Direction

Potential Version 2 features:

- AI script assistant.
- Automatic script correction.
- Advanced speech analytics.
- More languages.
- Additional floating overlay designs.
- Multiple teleprompter layouts.
- Optional cloud synchronization.
- Recording Studio integration.

**Final product vision:** LensPrompt should make reading a script feel like having a natural conversation with the camera.