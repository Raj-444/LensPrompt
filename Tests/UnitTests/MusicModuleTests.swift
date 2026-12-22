import Foundation
import Testing
@testable import LensPrompt

private final class MockMusicClient: MusicPlayerControlling, @unchecked Sendable {
    var runningPlayers: Set<MusicPlayerApp> = []
    var queryResults: [MusicPlayerApp: MusicPlayerQueryResult] = [:]
    var sentCommands: [(MusicPlaybackCommand, MusicPlayerApp)] = []
    var fetchCallCount = 0

    func isRunning(_ player: MusicPlayerApp) -> Bool {
        runningPlayers.contains(player)
    }

    func fetchState(for player: MusicPlayerApp) async -> MusicPlayerQueryResult {
        fetchCallCount += 1
        return queryResults[player] ?? .idle
    }

    func sendCommand(_ command: MusicPlaybackCommand, to player: MusicPlayerApp) async -> MusicPlayerQueryResult? {
        sentCommands.append((command, player))
        return nil
    }
}

@Suite("Music Module")
@MainActor
struct MusicModuleTests {
    @Test
    func parsesAppleEventsOutputAndErrorCodes() {
        let playing = MusicAppleEventParser.parseOutput(
            "playing\tMidnight City\tM83\t60\t240\t80\t",
            player: .appleMusic
        )
        #expect(playing == .playing(MusicTrackInfo(
            player: .appleMusic,
            title: "Midnight City",
            artist: "M83",
            isPlaying: true,
            positionSeconds: 60,
            durationSeconds: 240,
            soundVolume: 80,
            artworkURL: nil
        )))
        if case .playing(let info) = playing {
            #expect(abs(info.progress - 0.25) < 0.001)
        }

        let paused = MusicAppleEventParser.parseOutput(
            "paused\tTime\tHans Zimmer\t30\t120000\t65\thttps://example.com/art.jpg",
            player: .spotify
        )
        #expect(paused == .paused(MusicTrackInfo(
            player: .spotify,
            title: "Time",
            artist: "Hans Zimmer",
            isPlaying: false,
            positionSeconds: 30,
            durationSeconds: 120,
            soundVolume: 65,
            artworkURL: URL(string: "https://example.com/art.jpg")
        )))

        #expect(MusicAppleEventParser.parseOutput("stopped", player: .appleMusic) == .idle)
        #expect(MusicAppleEventParser.classifyError(code: -1743, message: "Not authorized") == .permissionDenied)
        #expect(MusicAppleEventParser.classifyError(code: -600, message: "Not running") == .notRunning)
    }

    @Test
    func disabledByDefaultAndStopsPollingWhenPrompterReads() async {
        let suiteName = "com.lensprompt.music.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suiteName)!
        defer { defaults.removePersistentDomain(forName: suiteName) }

        let prefs = UserPreferences(defaults: defaults)
        #expect(!prefs.musicModuleEnabled)

        let mock = MockMusicClient()
        let engine = MusicEngine(client: mock)
        engine.setPrompterVisible(true)
        #expect(engine.state == .disabled)
        #expect(!engine.isPollingActive)
        #expect(mock.fetchCallCount == 0)

        engine.setEnabled(true)
        #expect(engine.isPollingActive)
        #expect(engine.shouldDisplayInNotch)

        // When prompter starts reading, music hides and polling stops immediately.
        engine.setPrompterReading(true)
        #expect(!engine.shouldDisplayInNotch)
        #expect(!engine.isPollingActive)

        engine.setEnabled(false)
        #expect(engine.state == .disabled)
    }

    @Test
    func handlesClosedAppsAndPrefersPlayingTrack() async {
        let mock = MockMusicClient()
        let engine = MusicEngine(client: mock)
        engine.setEnabled(true)

        // Neither Apple Music nor Spotify running -> zero Apple Event fetches sent.
        await engine.refreshNow()
        #expect(engine.state == .noPlayerRunning)
        #expect(mock.fetchCallCount == 0)

        // Apple Music paused, Spotify playing -> prefers Spotify's playing track.
        mock.runningPlayers = [.appleMusic, .spotify]
        mock.queryResults[.appleMusic] = .paused(MusicTrackInfo(player: .appleMusic, title: "Song A", artist: "Artist A", isPlaying: false))
        mock.queryResults[.spotify] = .playing(MusicTrackInfo(player: .spotify, title: "Song B", artist: "Artist B", isPlaying: true))

        await engine.refreshNow()
        #expect(engine.state == .active(MusicTrackInfo(player: .spotify, title: "Song B", artist: "Artist B", isPlaying: true)))
    }

    @Test
    func handlesPermissionDeniedAndStopsPolling() async {
        let mock = MockMusicClient()
        mock.runningPlayers = [.appleMusic]
        mock.queryResults[.appleMusic] = .permissionDenied

        let engine = MusicEngine(client: mock)
        engine.setPrompterVisible(true)
        engine.setEnabled(true)

        await engine.refreshNow()
        #expect(engine.state == .permissionDenied(.appleMusic))
        #expect(!engine.isPollingActive)
    }
}
