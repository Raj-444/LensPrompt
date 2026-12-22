import AppKit
import AVFoundation
import Speech

enum SpeechPermissionState: Equatable, Sendable {
    case unknown
    case granted
    case microphoneDenied
    case speechDenied
    case restricted

    var isGranted: Bool {
        self == .granted
    }

    var userMessage: String? {
        switch self {
        case .unknown, .granted:
            nil
        case .microphoneDenied:
            "Microphone access was denied. Enable LensPrompt in System Settings → Privacy & Security → Microphone."
        case .speechDenied:
            "Speech recognition access was denied. Enable LensPrompt in System Settings → Privacy & Security → Speech Recognition."
        case .restricted:
            "Microphone or speech recognition is restricted on this Mac."
        }
    }
}

@MainActor
enum SpeechPermissionManager {
    static func currentState() -> SpeechPermissionState {
        let micStatus = AVCaptureDevice.authorizationStatus(for: .audio)
        switch micStatus {
        case .denied:
            return .microphoneDenied
        case .restricted:
            return .restricted
        case .notDetermined:
            return .unknown
        case .authorized:
            break
        @unknown default:
            return .unknown
        }

        let speechStatus = SFSpeechRecognizer.authorizationStatus()
        switch speechStatus {
        case .authorized:
            return .granted
        case .denied:
            return .speechDenied
        case .restricted:
            return .restricted
        case .notDetermined:
            return .unknown
        @unknown default:
            return .unknown
        }
    }

    static func requestPermissionsIfNeeded() async -> SpeechPermissionState {
        let micStatus = AVCaptureDevice.authorizationStatus(for: .audio)
        switch micStatus {
        case .denied:
            return .microphoneDenied
        case .restricted:
            return .restricted
        case .notDetermined:
            let granted = await AVCaptureDevice.requestAccess(for: .audio)
            if !granted {
                return .microphoneDenied
            }
        case .authorized:
            break
        @unknown default:
            return .microphoneDenied
        }

        let speechStatus = SFSpeechRecognizer.authorizationStatus()
        switch speechStatus {
        case .authorized:
            return .granted
        case .denied:
            return .speechDenied
        case .restricted:
            return .restricted
        case .notDetermined:
            let newStatus = await requestSpeechAuthorization()
            switch newStatus {
            case .authorized:
                return .granted
            case .denied:
                return .speechDenied
            case .restricted:
                return .restricted
            case .notDetermined:
                return .unknown
            @unknown default:
                return .speechDenied
            }
        @unknown default:
            return .speechDenied
        }
    }

    static func openPrivacySettings(for state: SpeechPermissionState) {
        let urlString = switch state {
        case .speechDenied:
            "x-apple.systemsettings:com.apple.preference.security?Privacy_SpeechRecognition"
        default:
            "x-apple.systemsettings:com.apple.preference.security?Privacy_Microphone"
        }
        if let url = URL(string: urlString) {
            NSWorkspace.shared.open(url)
        }
    }

    nonisolated private static func requestSpeechAuthorization() async -> SFSpeechRecognizerAuthorizationStatus {
        await withCheckedContinuation { continuation in
            SFSpeechRecognizer.requestAuthorization { status in
                continuation.resume(returning: status)
            }
        }
    }
}
