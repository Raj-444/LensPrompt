# PRD addendum (overrides PRD.md where they differ)

- All features are free. No accounts, payments, ads or analytics.
- Teleprompter is the core. Everything else is an optional module, off by default.
- A disabled module uses no CPU and asks for no permission.
- Ask for each permission only when the user first enables that feature.
- New modules: Hand Gestures, Music, Productivity (Pomodoro, meeting countdown), File Shelf.
- The prompter has priority: other modules never cover the script while reading.
- V1 editor is plain text and Markdown only.


LensPrompt — Your MacBook's Intelligent Notch Companion







21




Tagline: One Notch. Multiple Possibilities.
1. Complete feature list
এখানে কোন feature কী কাজ করবে তা এক জায়গায় সাজানো হলো।
A. Core Teleprompter
Core feature
Feature	Functionality
Notch Prompter	Notch-এর কাছে script display
Manual Scrolling	Keyboard, mouse ও trackpad control
Voice Tracking	কথা অনুযায়ী script scroll
Word Highlighting	Current spoken word highlight
Smart Alignment	ভুল পড়লে script position recover
Script Editor	Script create ও edit
Script Library	Multiple scripts save
Import	TXT, MD, PDF
Mirror Mode	Mirrored script
Reading Speed	WPM ও custom speed
Focus Mode	Distraction-free reading
Quick Controls	Play, pause, restart
Session History	Reading progress save
Custom Appearance	Font, color, transparency
B. Optional Modules


1. Hand Gestures

Gesture-based Mac and teleprompter control.

High

- Open Palm: Pause/Resume
- Thumbs Up: Confirm
- Two Fingers: Next section
- Swipe Left/Right: Navigation
- Pinch: Configurable action
- Closed Fist: Hide overlay
- Custom gesture mapping
- Sensitivity and cooldown settings
  
  
  2. Music Controls
  
  Control supported music players.
  
  High
- Play/Pause
- Next/Previous
- Song title and artist
- Album artwork
- Playback progress
- Supported app indicator
- Volume controls where supported
- Recording mode auto-hide
  
  
  3. Productivity
  
  Small productivity center.
  
  High
- Pomodoro timer
- Countdown
- Stopwatch
- Quick tasks
- Focus sessions
- Break reminders
- Daily goals
- Streak tracking
- Session history
- Calendar countdown
  
  
  4. File Shelf
  
  Temporary drag-and-drop file collection.
  
  High
- Drag and drop
- Multiple files
- Recent files
- Favorites
- PDF, image, video categorization
- QuickLook preview
- Copy file path
- Reveal in Finder
- Open with
- Smart collections
- Rename and remove

C. Additional Utility Modules
Module	Features
Clipboard Manager	Text, links, snippets, clipboard history
System Monitor	CPU, RAM, battery, network, storage
Calendar & Reminders	Upcoming events, reminders, countdown
Weather & Quick Info	Temperature, weather, local time
D. Advanced AI Features
এগুলো future expansion হিসেবে রাখবে।
- AI Script Generator
- AI Script Rewriter
- English Simplification
- Filler Word Detection
- Speech Analytics
- Speaking Speed Analysis
- Automatic Subtitle Generation
- Presentation Practice Feedback
- Script Summarization
- Voice-based script navigation
সব AI functionality optional হবে। Cloud API বাধ্যতামূলক করা যাবে না।
2. Premium UI/UX Design







18




Application screens
1. Welcome & Onboarding
2. Dashboard
3. Script Library
4. Script Editor
5. Prompter Control Center
6. Notch Overlay
7. Voice Tracking Interface
8. Optional Modules Dashboard
9. Module-specific Settings
10. Productivity Dashboard
11. File Shelf
12. General Settings
13. Privacy & Permissions
14. About & Updates
Design guidelines
- Premium macOS-native design।
- Dark and light themes।
- Subtle glassmorphism।
- Rounded floating panels।
- SF Pro typography।
- Smooth animations।
- Native keyboard shortcuts।
- Minimal visual clutter।
- Consistent icon system।
- Responsive window layouts।
- Reduced Motion accessibility support।
বিশেষ নিয়ম: Notch-এর সীমিত জায়গায় সব module একসঙ্গে দেখাবে না। Active module, priority এবং user preference অনুযায়ী widget display করবে।
3. Technology and architecture
Layer	Technology
Language	Swift 6
UI	SwiftUI
Window management	AppKit
Notch detection	NSScreen / AppKit screen geometry
Camera	AVFoundation
Hand tracking	Vision
Speech	Apple Speech Framework
Audio	AVAudioEngine
Database	SwiftData
Notifications	UserNotifications
Calendar	EventKit
File preview	QuickLook
File management	UniformTypeIdentifiers
Networking	Network framework
AI	Core ML / optional external APIs
Testing	Swift Testing + XCTest
Proposed architecture
LensPrompt
│
├── Core Application
│   ├── Dashboard
│   ├── Navigation
│   ├── Design System
│   └── App Lifecycle
│
├── Notch Engine
│   ├── Display Detection
│   ├── Safe Area
│   ├── Floating Window
│   ├── Widget Manager
│   └── Layout Manager
│
├── Teleprompter
│   ├── Script Editor
│   ├── Manual Scrolling
│   ├── Voice Tracking
│   ├── Text Alignment
│   └── Session Manager
│
├── Optional Modules
│   ├── Hand Gestures
│   ├── Music Controls
│   ├── Productivity
│   ├── File Shelf
│   ├── Clipboard
│   ├── System Monitor
│   ├── Calendar
│   └── Weather
│
├── Shared Services
│   ├── Module Registry
│   ├── Event Coordinator
│   ├── Permission Manager
│   ├── Storage Manager
│   └── Notification Manager
│
└── AI Services
    ├── Script Assistant
    ├── Speech Analytics
    └── Smart Suggestions


4. Smart Module Interaction
সব module আলাদা থাকবে, কিন্তু একটি central event system দিয়ে কাজ করবে।
Example: Recording workflow
1. Recording Mode চালু হয়।
2. Teleprompter সামনে আসে।
3. Music widget hide হয়।
4. Gesture control সক্রিয় থাকলে হাত দিয়ে script pause করা যায়।
5. Recording শেষ হলে আগের widget layout restore হয়।
Example: Focus workflow
1. Pomodoro session শুরু হয়।
2. Notch-এ timer দেখায়।
3. Break time হলে notification আসে।
4. Session শেষে productivity statistics save হয়।

5. Development phases
Phase	কাজ	Priority
1	Foundation + Design System	Critical
2	Notch Engine	Critical
3	Teleprompter + Script Manager	Critical
4	Voice Tracking	Critical
5	Module Architecture	High
6	Productivity	High
7	File Shelf	High
8	Music Controls	Medium
9	Clipboard + System Monitor	Medium
10	Calendar + Weather	Medium
11	Hand Gestures	Advanced
12	AI Features	Future
13	Testing + Release	Critical
6. Existing Skills ব্যবহার করার নিয়ম
তুমি যে বিষয়টি বলেছ, সেটি গুরুত্বপূর্ণ: coding agent যেন অপ্রয়োজনীয় skill install না করে।

এই policy অনুসরণ করবে:
Task	Relevant skill to search
Swift coding	Swift development
Native macOS	macOS AppKit
UI design	SwiftUI design
Notch	Window management
Hand gestures	Computer vision
Speech tracking	Speech recognition
File Shelf	File handling
Music	Media integration
Testing	XCTest / Swift Testing
Performance	Profiling / optimization
Skill policy:
1. প্রথমে installed skills list করবে।
2. তারপর task অনুযায়ী relevant skill খুঁজবে।
3. Relevant skill থাকলে সেটি পড়বে ও অনুসরণ করবে।
4. Skill না থাকলে native framework ব্যবহার করবে।
5. শুধু skill ব্যবহারের জন্য নতুন dependency install করবে না।
6. একই কাজের জন্য একাধিক redundant skill ব্যবহার করবে না।
7. Skill-এর নির্দেশনা ও existing code conflict করলে আগে conflict explain করবে।