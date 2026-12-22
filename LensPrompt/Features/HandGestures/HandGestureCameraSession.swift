import AVFoundation
import CoreMedia
import Foundation
import Vision

enum HandGestureCameraError: LocalizedError {
    case noCameraAvailable
    case cannotAddInput
    case cannotAddOutput

    var errorDescription: String? {
        switch self {
        case .noCameraAvailable:
            "No camera was found on this Mac."
        case .cannotAddInput:
            "Could not attach the camera input to the capture session."
        case .cannotAddOutput:
            "Could not attach the video output to the capture session."
        }
    }
}

/// Non-isolated AVFoundation + Vision hand-pose capture session.
/// Runs at low resolution and low FPS (~10 FPS) on a utility background queue.
/// Frames are processed strictly in memory and never saved or transmitted.
final class HandGestureCameraSession: NSObject, AVCaptureVideoDataOutputSampleBufferDelegate, @unchecked Sendable {
    private let processingQueue = DispatchQueue(label: "com.lensprompt.handgestures.video", qos: .utility)
    private let captureSession = AVCaptureSession()
    private let handPoseRequest: VNDetectHumanHandPoseRequest = {
        let request = VNDetectHumanHandPoseRequest()
        request.maximumHandCount = 1
        return request
    }()

    private let minFrameInterval: CFTimeInterval = 0.10 // ~10 FPS for low CPU usage
    private var lastProcessedTime: CFTimeInterval = 0
    private var classifier = HandGestureClassifier()
    private var isConfigured = false
    private var isRunning = false

    private let onAction: @Sendable (HandGestureAction) -> Void

    init(
        configuration: HandGestureConfiguration = .default,
        onAction: @escaping @Sendable (HandGestureAction) -> Void
    ) {
        self.classifier = HandGestureClassifier(configuration: configuration)
        self.onAction = onAction
        super.init()
    }

    func updateConfiguration(_ configuration: HandGestureConfiguration) {
        processingQueue.async {
            self.classifier.configuration = configuration
        }
    }

    func start() throws {
        var startupError: Error?
        processingQueue.sync {
            guard !isRunning else { return }
            do {
                if !isConfigured {
                    try configureSession()
                    isConfigured = true
                }
                classifier.reset()
                lastProcessedTime = 0
                captureSession.startRunning()
                isRunning = true
            } catch {
                startupError = error
            }
        }
        if let startupError {
            throw startupError
        }
    }

    func stop() {
        processingQueue.sync {
            guard isRunning else { return }
            captureSession.stopRunning()
            for input in captureSession.inputs {
                captureSession.removeInput(input)
            }
            for output in captureSession.outputs {
                captureSession.removeOutput(output)
            }
            isConfigured = false
            isRunning = false
            classifier.reset()
        }
    }

    private func configureSession() throws {
        captureSession.beginConfiguration()
        defer { captureSession.commitConfiguration() }

        if captureSession.canSetSessionPreset(.vga640x480) {
            captureSession.sessionPreset = .vga640x480
        } else if captureSession.canSetSessionPreset(.low) {
            captureSession.sessionPreset = .low
        }

        guard let camera = AVCaptureDevice.default(for: .video) else {
            throw HandGestureCameraError.noCameraAvailable
        }

        // Request a low hardware frame rate (~10 FPS) if supported by the camera format.
        if (try? camera.lockForConfiguration()) != nil {
            let targetDuration = CMTime(value: 1, timescale: 10)
            let supports10FPS = camera.activeFormat.videoSupportedFrameRateRanges.contains { range in
                range.minFrameRate <= 10.0 && range.maxFrameRate >= 10.0
            }
            if supports10FPS {
                camera.activeVideoMinFrameDuration = targetDuration
                camera.activeVideoMaxFrameDuration = targetDuration
            }
            camera.unlockForConfiguration()
        }

        let input = try AVCaptureDeviceInput(device: camera)
        guard captureSession.canAddInput(input) else {
            throw HandGestureCameraError.cannotAddInput
        }
        captureSession.addInput(input)

        let output = AVCaptureVideoDataOutput()
        output.alwaysDiscardsLateVideoFrames = true
        output.setSampleBufferDelegate(self, queue: processingQueue)
        guard captureSession.canAddOutput(output) else {
            throw HandGestureCameraError.cannotAddOutput
        }
        captureSession.addOutput(output)
    }

    func captureOutput(
        _ output: AVCaptureOutput,
        didOutput sampleBuffer: CMSampleBuffer,
        from connection: AVCaptureConnection
    ) {
        let now = CACurrentMediaTime()
        guard now - lastProcessedTime >= minFrameInterval else { return }
        lastProcessedTime = now

        // Process frame strictly in memory; never save or export pixels.
        let handler = VNImageRequestHandler(
            cmSampleBuffer: sampleBuffer,
            orientation: .upMirrored,
            options: [:]
        )

        do {
            try handler.perform([handPoseRequest])
        } catch {
            return
        }

        guard let observation = handPoseRequest.results?.first,
              let sample = Self.makeSample(from: observation, timestamp: now) else {
            classifier.processNoHand(at: now)
            return
        }

        if let action = classifier.process(sample) {
            onAction(action)
        }
    }

    private static func makeSample(
        from observation: VNHumanHandPoseObservation,
        timestamp: TimeInterval
    ) -> HandPoseSample? {
        func landmark(_ joint: VNHumanHandPoseObservation.JointName) -> HandLandmark? {
            guard let point = try? observation.recognizedPoint(joint) else { return nil }
            return HandLandmark(point: point.location, confidence: point.confidence)
        }

        guard let wrist = landmark(.wrist),
              let thumbMP = landmark(.thumbMP),
              let thumbIP = landmark(.thumbIP),
              let thumbTip = landmark(.thumbTip),
              let indexMCP = landmark(.indexMCP),
              let indexPIP = landmark(.indexPIP),
              let indexTip = landmark(.indexTip),
              let middleMCP = landmark(.middleMCP),
              let middlePIP = landmark(.middlePIP),
              let middleTip = landmark(.middleTip),
              let ringMCP = landmark(.ringMCP),
              let ringPIP = landmark(.ringPIP),
              let ringTip = landmark(.ringTip),
              let littleMCP = landmark(.littleMCP),
              let littlePIP = landmark(.littlePIP),
              let littleTip = landmark(.littleTip) else {
            return nil
        }

        return HandPoseSample(
            timestamp: timestamp,
            wrist: wrist,
            thumbMP: thumbMP,
            thumbIP: thumbIP,
            thumbTip: thumbTip,
            indexMCP: indexMCP,
            indexPIP: indexPIP,
            indexTip: indexTip,
            middleMCP: middleMCP,
            middlePIP: middlePIP,
            middleTip: middleTip,
            ringMCP: ringMCP,
            ringPIP: ringPIP,
            ringTip: ringTip,
            littleMCP: littleMCP,
            littlePIP: littlePIP,
            littleTip: littleTip
        )
    }
}
