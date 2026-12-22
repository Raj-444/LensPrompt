import AppKit
import Foundation

protocol MusicPlayerControlling: Sendable {
    func isRunning(_ player: MusicPlayerApp) -> Bool
    func fetchState(for player: MusicPlayerApp) async -> MusicPlayerQueryResult
    func sendCommand(_ command: MusicPlaybackCommand, to player: MusicPlayerApp) async -> MusicPlayerQueryResult?
}

/// Controls Apple Music and Spotify strictly via public Apple Events (`NSAppleScript`).
/// Never uses private MediaRemote APIs and never launches closed apps.
final class AppleEventsMusicClient: MusicPlayerControlling, @unchecked Sendable {
    private let queue = DispatchQueue(label: "com.lensprompt.music.appleevents", qos: .utility)

    func isRunning(_ player: MusicPlayerApp) -> Bool {
        !NSRunningApplication.runningApplications(withBundleIdentifier: player.bundleIdentifier).isEmpty
    }

    func fetchState(for player: MusicPlayerApp) async -> MusicPlayerQueryResult {
        guard isRunning(player) else { return .notRunning }

        let scriptSource = Self.fetchStateScript(for: player)
        return await withCheckedContinuation { continuation in
            queue.async {
                let result = Self.execute(scriptSource: scriptSource, player: player)
                continuation.resume(returning: result)
            }
        }
    }

    func sendCommand(_ command: MusicPlaybackCommand, to player: MusicPlayerApp) async -> MusicPlayerQueryResult? {
        guard isRunning(player) else { return .notRunning }

        let scriptSource = Self.commandScript(command, for: player)
        return await withCheckedContinuation { continuation in
            queue.async {
                let result = Self.executeCommand(scriptSource: scriptSource)
                continuation.resume(returning: result)
            }
        }
    }

    private static func execute(scriptSource: String, player: MusicPlayerApp) -> MusicPlayerQueryResult {
        guard let script = NSAppleScript(source: scriptSource) else {
            return .error("Could not create Apple Event script.")
        }

        var errorInfo: NSDictionary?
        let descriptor = script.executeAndReturnError(&errorInfo)

        if let errorInfo {
            let code = (errorInfo[NSAppleScript.errorNumber] as? Int) ?? 0
            let message = (errorInfo[NSAppleScript.errorMessage] as? String) ?? "Apple Event failed."
            return MusicAppleEventParser.classifyError(code: code, message: message)
        }

        let output = descriptor.stringValue ?? ""
        return MusicAppleEventParser.parseOutput(output, player: player)
    }

    private static func executeCommand(scriptSource: String) -> MusicPlayerQueryResult? {
        guard let script = NSAppleScript(source: scriptSource) else {
            return .error("Could not create Apple Event command.")
        }

        var errorInfo: NSDictionary?
        script.executeAndReturnError(&errorInfo)

        if let errorInfo {
            let code = (errorInfo[NSAppleScript.errorNumber] as? Int) ?? 0
            let message = (errorInfo[NSAppleScript.errorMessage] as? String) ?? "Apple Event command failed."
            return MusicAppleEventParser.classifyError(code: code, message: message)
        }

        return nil
    }

    private static func fetchStateScript(for player: MusicPlayerApp) -> String {
        switch player {
        case .appleMusic:
            """
            tell application id "com.apple.Music"
                if player state is playing then
                    return "playing" & tab & (name of current track as text) & tab & (artist of current track as text)
                else if player state is paused then
                    return "paused" & tab & (name of current track as text) & tab & (artist of current track as text)
                else
                    return "stopped"
                end if
            end tell
            """
        case .spotify:
            """
            tell application id "com.spotify.client"
                if player state is playing then
                    return "playing" & tab & (name of current track as text) & tab & (artist of current track as text)
                else if player state is paused then
                    return "paused" & tab & (name of current track as text) & tab & (artist of current track as text)
                else
                    return "stopped"
                end if
            end tell
            """
        }
    }

    private static func commandScript(_ command: MusicPlaybackCommand, for player: MusicPlayerApp) -> String {
        let verb: String = switch command {
        case .playPause: "playpause"
        case .nextTrack: "next track"
        case .previousTrack: "previous track"
        }
        return """
        tell application id "\(player.bundleIdentifier)"
            \(verb)
        end tell
        """
    }
}
