import AppKit
import Foundation
import Observation

/// Optional Music module (off by default) for Apple Music and Spotify using Apple Events.
/// Uses zero CPU and sends zero Apple Events while disabled, hidden, or while the prompter is actively reading.
@MainActor
@Observable
final class MusicEngine: LensPromptModule {
    var moduleID: ModuleIdentifier { .music }

    func setModuleEnabled(_ enabled: Bool) {
        setEnabled(enabled)
    }

    func stopModuleWork() {
        stopPolling()
    }
    private(set) var state: MusicModuleState = .disabled

    private let client: any MusicPlayerControlling
    private var isEnabled = false
    private var isPrompterVisible = false
    private var isPrompterReading = false
    private var deniedPlayers: Set<MusicPlayerApp> = []
    private var pollTimer: Timer?
    private var refreshTask: Task<Void, Never>?

    var isPollingActive: Bool {
        pollTimer != nil
    }

    var shouldDisplayInNotch: Bool {
        isEnabled && !isPrompterReading
    }

    init(client: any MusicPlayerControlling = AppleEventsMusicClient()) {
        self.client = client
    }

    func setEnabled(_ enabled: Bool) {
        guard isEnabled != enabled else { return }
        isEnabled = enabled
        deniedPlayers.removeAll()

        if !enabled {
            stopPolling()
            state = .disabled
        } else {
            // Trigger an immediate refresh so macOS prompts for Automation permission right away
            // if Apple Music or Spotify is running.
            triggerRefresh()
            syncPollingLifecycle()
        }
    }

    func setPrompterVisible(_ visible: Bool) {
        guard isPrompterVisible != visible else { return }
        isPrompterVisible = visible
        syncPollingLifecycle()
    }

    func setPrompterReading(_ reading: Bool) {
        guard isPrompterReading != reading else { return }
        isPrompterReading = reading
        syncPollingLifecycle()
    }

    func stopPolling() {
        pollTimer?.invalidate()
        pollTimer = nil
        refreshTask?.cancel()
        refreshTask = nil
    }

    func refreshNow() async {
        guard isEnabled else {
            state = .disabled
            return
        }

        var firstIdlePlayer: MusicPlayerApp?
        var firstPausedTrack: MusicTrackInfo?
        var firstDeniedPlayer: MusicPlayerApp?
        var lastError: String?

        for player in MusicPlayerApp.allCases {
            guard client.isRunning(player) else { continue }
            if deniedPlayers.contains(player) {
                firstDeniedPlayer = firstDeniedPlayer ?? player
                continue
            }

            let result = await client.fetchState(for: player)
            guard isEnabled else {
                state = .disabled
                return
            }

            switch result {
            case .playing(let info):
                state = .active(info)
                return
            case .paused(let info):
                if firstPausedTrack == nil {
                    firstPausedTrack = info
                }
            case .idle:
                if firstIdlePlayer == nil {
                    firstIdlePlayer = player
                }
            case .permissionDenied:
                deniedPlayers.insert(player)
                firstDeniedPlayer = firstDeniedPlayer ?? player
            case .notRunning:
                continue
            case .error(let message):
                lastError = message
            }
        }

        if let paused = firstPausedTrack {
            state = .active(paused)
        } else if let idlePlayer = firstIdlePlayer {
            state = .idle(idlePlayer)
        } else if let deniedPlayer = firstDeniedPlayer {
            state = .permissionDenied(deniedPlayer)
            stopPolling()
        } else if let lastError {
            state = .error(lastError)
        } else {
            state = .noPlayerRunning
        }
    }

    func retryAfterPermissionChange() {
        deniedPlayers.removeAll()
        syncPollingLifecycle()
    }

    func playPause() {
        sendPlaybackCommand(.playPause)
    }

    func nextTrack() {
        sendPlaybackCommand(.nextTrack)
    }

    func previousTrack() {
        sendPlaybackCommand(.previousTrack)
    }

    func adjustVolume(by delta: Int) {
        guard case .active(let track) = state, let current = track.soundVolume else { return }
        let nextVolume = min(max(current + delta, 0), 100)
        sendPlaybackCommand(.setVolume(nextVolume))
    }

    func openAutomationSettings() {
        if let url = URL(string: "x-apple.systemsettings:com.apple.preference.security?Privacy_Automation") {
            NSWorkspace.shared.open(url)
        }
    }

    private func sendPlaybackCommand(_ command: MusicPlaybackCommand) {
        guard isEnabled, let targetPlayer = activeTargetPlayer() else { return }

        Task { @MainActor [weak self] in
            guard let self else { return }
            if let errorResult = await self.client.sendCommand(command, to: targetPlayer) {
                if errorResult == .permissionDenied {
                    self.deniedPlayers.insert(targetPlayer)
                    self.state = .permissionDenied(targetPlayer)
                    self.stopPolling()
                    return
                } else if errorResult == .notRunning {
                    self.state = .noPlayerRunning
                    return
                } else if case .error(let msg) = errorResult {
                    self.state = .error(msg)
                    return
                }
            }
            // Refresh state shortly after the player processes the Apple Event.
            try? await Task.sleep(for: .milliseconds(150))
            await self.refreshNow()
        }
    }

    private func activeTargetPlayer() -> MusicPlayerApp? {
        switch state {
        case .active(let info):
            return info.player
        case .idle(let player):
            return player
        default:
            return MusicPlayerApp.allCases.first { client.isRunning($0) }
        }
    }

    private func syncPollingLifecycle() {
        guard isEnabled && isPrompterVisible && !isPrompterReading else {
            stopPolling()
            if !isEnabled {
                state = .disabled
            }
            return
        }

        triggerRefresh()

        guard pollTimer == nil else { return }
        let timer = Timer(timeInterval: 2.5, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.triggerRefresh()
            }
        }
        timer.tolerance = 0.5
        RunLoop.main.add(timer, forMode: .common)
        pollTimer = timer
    }

    private func triggerRefresh() {
        refreshTask?.cancel()
        refreshTask = Task { @MainActor [weak self] in
            await self?.refreshNow()
        }
    }
}
