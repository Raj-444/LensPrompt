import AppKit
import AVFoundation
import Foundation
import Observation

enum CameraPermissionState: Equatable, Sendable {
    case unknown
    case granted
    case denied
    case restricted

    var isGranted: Bool {
        self == .granted
    }

    var userMessage: String? {
        switch self {
        case .unknown, .granted:
            nil
        case .denied:
            "Camera access was denied. Enable LensPrompt in System Settings → Privacy & Security → Camera."
        case .restricted:
            "Camera access is restricted on this Mac."
        }
    }
}

/// Optional on-device Hand Gestures module (off by default).
/// Uses zero CPU and requests no camera permission until the user explicitly enables it.
/// Runs the camera only while both enabled and the prompter overlay is visible.
@MainActor
@Observable
final class HandGestureEngine: LensPromptModule {
    var moduleID: ModuleIdentifier { .handGestures }

    func setModuleEnabled(_ enabled: Bool) {
        setEnabled(enabled)
    }

    func stopModuleWork() {
        stopCamera()
    }
    private(set) var isCameraActive = false
    private(set) var permissionState: CameraPermissionState = .unknown
    private(set) var lastTriggeredGesture: HandGestureAction?
    private(set) var errorMessage: String?

    private var isEnabled = false
    private var isPrompterVisible = false
    private var configuration = HandGestureConfiguration.default
    private var cameraSession: HandGestureCameraSession?
    private var activationTask: Task<Void, Never>?
    private var feedbackClearTask: Task<Void, Never>?

    var onGestureAction: (@MainActor (HandGestureAction) -> Void)?

    func setEnabled(_ enabled: Bool) {
        guard isEnabled != enabled else { return }
        isEnabled = enabled
        errorMessage = nil

        if !enabled {
            stopCamera()
        } else {
            // Request camera permission immediately when the user first enables Hand Gestures,
            // even if the prompter overlay is not open yet. Camera only starts when prompter is visible.
            activationTask?.cancel()
            activationTask = Task { @MainActor [weak self] in
                guard let self else { return }
                let status = await Self.requestCameraPermissionIfNeeded()
                self.permissionState = status
                guard !Task.isCancelled, self.isEnabled else { return }
                self.syncCameraLifecycle()
            }
        }
    }

    func updateConfiguration(_ newConfig: HandGestureConfiguration) {
        configuration = newConfig
        cameraSession?.updateConfiguration(newConfig)
    }

    func setPrompterVisible(_ visible: Bool) {
        guard isPrompterVisible != visible else { return }
        isPrompterVisible = visible
        syncCameraLifecycle()
    }

    func stopCamera() {
        activationTask?.cancel()
        activationTask = nil
        cameraSession?.stop()
        cameraSession = nil
        isCameraActive = false
    }

    func openCameraPrivacySettings() {
        if let url = URL(string: "x-apple.systemsettings:com.apple.preference.security?Privacy_Camera") {
            NSWorkspace.shared.open(url)
        }
    }

    private func syncCameraLifecycle() {
        guard isEnabled && isPrompterVisible else {
            stopCamera()
            return
        }
        guard !isCameraActive else { return }

        activationTask?.cancel()
        activationTask = Task { @MainActor [weak self] in
            guard let self else { return }

            let status = await Self.requestCameraPermissionIfNeeded()
            self.permissionState = status
            guard status.isGranted, !Task.isCancelled, self.isEnabled, self.isPrompterVisible else {
                self.isCameraActive = false
                return
            }

            let session = HandGestureCameraSession(configuration: self.configuration) { [weak self] action in
                Task { @MainActor [weak self] in
                    self?.handleTriggeredGesture(action)
                }
            }

            do {
                try session.start()
                self.cameraSession = session
                self.isCameraActive = true
                self.errorMessage = nil
            } catch {
                session.stop()
                self.isCameraActive = false
                self.errorMessage = error.localizedDescription
            }
        }
    }

    private func handleTriggeredGesture(_ action: HandGestureAction) {
        lastTriggeredGesture = action
        onGestureAction?(action)

        feedbackClearTask?.cancel()
        feedbackClearTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .milliseconds(1400))
            guard let self, !Task.isCancelled else { return }
            self.lastTriggeredGesture = nil
        }
    }

    private static func requestCameraPermissionIfNeeded() async -> CameraPermissionState {
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized:
            return .granted
        case .denied:
            return .denied
        case .restricted:
            return .restricted
        case .notDetermined:
            let granted = await AVCaptureDevice.requestAccess(for: .video)
            return granted ? .granted : .denied
        @unknown default:
            return .denied
        }
    }
}
