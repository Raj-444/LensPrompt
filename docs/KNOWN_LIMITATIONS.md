# LensPrompt — Known Limitations & Platform Notes

1. **Signing, Notarisation & WeatherKit (Paid Apple Developer Account)**
   - Local Debug/Release builds and `./scripts/build_dmg.sh` work free on your own Mac using ad-hoc signing.
   - Distributing the DMG to other Macs without macOS Gatekeeper warnings requires a paid Apple Developer Program membership (\$99/year) for a **Developer ID Application** certificate and **Apple Notarisation** (`xcrun notarytool`).
   - **WeatherKit** live weather queries require a provisioned Apple Developer WeatherKit capability; without it (or offline), the Weather module degrades gracefully to local time and an informative status note.

2. **Speech Recognition (Version 1)**
   - Uses macOS 26 `SpeechAnalyzer` / `SpeechTranscriber` on-device for **English (`en_US`) only** in V1.
   - First-time use may trigger a one-time on-device speech asset download via Apple's `AssetInventory`.

3. **Camera Sharing (Hand Gestures)**
   - Hand Gestures captures at low resolution (`640×480`) and ~10 FPS strictly in memory and only while both enabled and the prompter overlay is open.
   - On some virtual camera setups or older external USB webcams, running Hand Gestures simultaneously with video recording apps (OBS, Zoom) may share or contend for the camera stream; disable Hand Gestures during recording if you notice camera contention.

4. **Music Controls**
   - Uses documented public **Apple Events** for **Apple Music** and **Spotify** only (no private `MediaRemote` APIs).
   - Closed players are never launched automatically. Album artwork URLs are provided by Spotify via Apple Events; Apple Music uses the native music-note icon tile.

5. **File Shelf**
   - Holds lightweight in-memory `URL` references only — never moves, copies, or deletes original files. References clear when the app quits or when the File Shelf module is disabled.

6. **Script Import (Version 1)**
   - Supports `.txt`, `.md`, and `.markdown` up to 10 MB (PDF import is deferred past V1 per `PRD-addendum.md`).
