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

    var shortBadge: String {
        switch self {
        case .appleMusic: "Music"
        case .spotify: "Spotify"
        }
    }
}

enum MusicPlaybackCommand: Equatable, Sendable {
    case playPause
    case nextTrack
    case previousTrack
    case setVolume(Int)
}

struct MusicTrackInfo: Equatable, Sendable {
    let player: MusicPlayerApp
    let title: String
    let artist: String
    let isPlaying: Bool
    let positionSeconds: Double
    let durationSeconds: Double
    let soundVolume: Int?
    let artworkURL: URL?

    init(
        player: MusicPlayerApp,
        title: String,
        artist: String,
        isPlaying: Bool,
        positionSeconds: Double = 0,
        durationSeconds: Double = 0,
        soundVolume: Int? = nil,
        artworkURL: URL? = nil
    ) {
        self.player = player
        self.title = title
        self.artist = artist
        self.isPlaying = isPlaying
        self.positionSeconds = max(0, positionSeconds)
        self.durationSeconds = max(0, durationSeconds)
        self.soundVolume = soundVolume.map { min(max($0, 0), 100) }
        self.artworkURL = artworkURL
    }

    var progress: Double {
        guard durationSeconds > 0 else { return 0 }
        return min(max(positionSeconds / durationSeconds, 0), 1)
    }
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
    static let automationPermissionDeniedErrorCode = -1743
    static let applicationNotRunningErrorCode = -600

    /// Parses tab-delimited output:
    /// `state\ttitle\tartist\tpositionSeconds\tdurationSeconds\tvolume\tartworkURL`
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

            let position = fields.count > 3 ? (Double(fields[3].trimmingCharacters(in: .whitespaces)) ?? 0) : 0
            let rawDuration = fields.count > 4 ? (Double(fields[4].trimmingCharacters(in: .whitespaces)) ?? 0) : 0
            // Spotify reports duration in milliseconds; normalize to seconds when > 10_000.
            let duration = (player == .spotify && rawDuration > 10_000) ? (rawDuration / 1000.0) : rawDuration
            let volume = fields.count > 5 ? Int(fields[5].trimmingCharacters(in: .whitespaces)) : nil
            let artworkString = fields.count > 6 ? fields[6].trimmingCharacters(in: .whitespacesAndNewlines) : ""
            let artworkURL = artworkString.isEmpty ? nil : URL(string: artworkString)

            let info = MusicTrackInfo(
                player: player,
                title: title,
                artist: artist,
                isPlaying: stateToken == "playing",
                positionSeconds: position,
                durationSeconds: duration,
                soundVolume: volume,
                artworkURL: artworkURL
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
