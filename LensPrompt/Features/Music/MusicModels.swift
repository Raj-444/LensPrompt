import Foundation

enum MusicPlayerApp: String, CaseIterable, Equatable, Sendable {
    case appleMusic
    case spotify

    var bundleIdentifier: String {
        switch self {
        case .appleMusic: "com.apple.Music"
        case .spotify: "com.spotify.client"
        }
    }

    var displayName: String {
        switch self {
        case .appleMusic: "Apple Music"
        case .spotify: "Spotify"
        }
    }
}

enum MusicPlaybackCommand: String, Equatable, Sendable {
    case playPause
    case nextTrack
    case previousTrack
}

struct MusicTrackInfo: Equatable, Sendable {
    let player: MusicPlayerApp
    let title: String
    let artist: String
    let isPlaying: Bool
}

enum MusicPlayerQueryResult: Equatable, Sendable {
    case notRunning
    case idle
    case playing(MusicTrackInfo)
    case paused(MusicTrackInfo)
    case permissionDenied
    case error(String)
}

enum MusicModuleState: Equatable, Sendable {
    case disabled
    case noPlayerRunning
    case idle(MusicPlayerApp)
    case active(MusicTrackInfo)
    case permissionDenied(MusicPlayerApp)
    case error(String)
}

/// Pure Swift parser for Apple Events responses and error codes from Apple Music and Spotify.
enum MusicAppleEventParser {
    /// macOS errAEEventNotPermitted (-1743): Automation permission denied by user.
    static let automationPermissionDeniedErrorCode = -1743
    /// macOS procNotFound (-600): Target application is not running.
    static let applicationNotRunningErrorCode = -600

    static func parseOutput(_ raw: String, player: MusicPlayerApp) -> MusicPlayerQueryResult {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return .idle }

        let fields = trimmed.components(separatedBy: "\t")
        let stateToken = fields[0].lowercased()

        switch stateToken {
        case "playing", "paused":
            let title = fields.count > 1 ? fields[1].trimmingCharacters(in: .whitespacesAndNewlines) : ""
            let artist = fields.count > 2 ? fields[2].trimmingCharacters(in: .whitespacesAndNewlines) : ""
            guard !title.isEmpty else { return .idle }
            let info = MusicTrackInfo(
                player: player,
                title: title,
                artist: artist,
                isPlaying: stateToken == "playing"
            )
            return stateToken == "playing" ? .playing(info) : .paused(info)
        case "stopped", "idle":
            return .idle
        default:
            return .idle
        }
    }

    static func classifyError(code: Int, message: String) -> MusicPlayerQueryResult {
        if code == automationPermissionDeniedErrorCode {
            return .permissionDenied
        }
        if code == applicationNotRunningErrorCode {
            return .notRunning
        }
        return .error(message)
    }
}
