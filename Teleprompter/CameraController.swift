import AVFoundation
import Photos
import UIKit

/// Runs the front camera and records video + sound straight from the camera.
/// The words on screen are never part of the recording, because we record the camera feed itself.
@Observable
final class CameraController: NSObject {
    enum State: Equatable { case idle, starting, running, denied, unavailable }

    private(set) var state: State = .idle
    private(set) var isRecording = false
    private(set) var recordingStartedAt: Date?
    /// A short message to show the user (e.g. "Saved to Photos").
    var message: String?

    /// No camera (like in the Simulator)? We pretend, so the rest of the app can still be tried out.
    let isFake: Bool

    @ObservationIgnored let session = AVCaptureSession()
    @ObservationIgnored private let movieOutput = AVCaptureMovieFileOutput()
    @ObservationIgnored private let queue = DispatchQueue(label: "camera.session")
    @ObservationIgnored private var configured = false
    @ObservationIgnored private var device: AVCaptureDevice?
    @ObservationIgnored private var previewLayer: AVCaptureVideoPreviewLayer?
    @ObservationIgnored private var rotation: AVCaptureDevice.RotationCoordinator?
    @ObservationIgnored private var rotationObservation: NSKeyValueObservation?

    override init() {
        let args = ProcessInfo.processInfo.arguments
        isFake = args.contains("-fakeCamera")
            || AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .front) == nil
        super.init()
    }

    var isReady: Bool { state == .running }

    // MARK: start / stop

    func start() {
        if isFake { state = .running; return }
        guard state != .running, state != .starting else { return }
        state = .starting
        Task { @MainActor in
            guard await Self.ask(for: .video) else { state = .denied; return }
            let micOK = await Self.ask(for: .audio)
            queue.async { [self] in
                if !configured { configure(withMic: micOK) }
                guard configured else {
                    DispatchQueue.main.async { self.state = .unavailable }
                    return
                }
                if !session.isRunning { session.startRunning() }
                DispatchQueue.main.async {
                    self.state = .running
                    self.setUpRotation()
                    if !micOK { self.message = "No microphone access — video will be silent" }
                }
            }
        }
    }

    func stop() {
        if isRecording { stopRecording() }
        if isFake { state = .idle; return }
        queue.async { [self] in
            if session.isRunning { session.stopRunning() }
        }
        state = .idle
    }

    private static func ask(for type: AVMediaType) async -> Bool {
        switch AVCaptureDevice.authorizationStatus(for: type) {
        case .authorized: return true
        case .notDetermined: return await AVCaptureDevice.requestAccess(for: type)
        default: return false
        }
    }

    private func configure(withMic: Bool) {
        session.beginConfiguration()
        defer { session.commitConfiguration() }
        session.sessionPreset = .high

        guard let cam = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .front),
              let camInput = try? AVCaptureDeviceInput(device: cam),
              session.canAddInput(camInput) else { return }
        session.addInput(camInput)
        device = cam

        if withMic, let mic = AVCaptureDevice.default(for: .audio),
           let micInput = try? AVCaptureDeviceInput(device: mic),
           session.canAddInput(micInput) {
            session.addInput(micInput)
        }

        guard session.canAddOutput(movieOutput) else { return }
        session.addOutput(movieOutput)
        // No stabilization: it zooms the saved video in, so it wouldn't match the preview.
        if let c = movieOutput.connection(with: .video), c.isVideoStabilizationSupported {
            c.preferredVideoStabilizationMode = .off
        }
        configured = true
    }

    // MARK: preview + rotation

    func attach(previewLayer layer: AVCaptureVideoPreviewLayer) {
        previewLayer = layer
        layer.session = session
        setUpRotation()
    }

    /// Keeps the picture upright when you turn the phone.
    private func setUpRotation() {
        guard rotation == nil, let device, let previewLayer else { return }
        let coordinator = AVCaptureDevice.RotationCoordinator(device: device, previewLayer: previewLayer)
        rotation = coordinator
        rotationObservation = coordinator.observe(\.videoRotationAngleForHorizonLevelPreview, options: [.initial, .new]) { [weak previewLayer] c, _ in
            let angle = c.videoRotationAngleForHorizonLevelPreview
            DispatchQueue.main.async {
                if let conn = previewLayer?.connection, conn.isVideoRotationAngleSupported(angle) {
                    conn.videoRotationAngle = angle
                }
            }
        }
    }

    // MARK: recording

    func startRecording(mirror: Bool) {
        guard isReady, !isRecording else { return }
        isRecording = true
        recordingStartedAt = Date()
        if isFake { return }

        let angle = rotation?.videoRotationAngleForHorizonLevelCapture ?? 90
        queue.async { [self] in
            if let c = movieOutput.connection(with: .video) {
                if c.isVideoRotationAngleSupported(angle) { c.videoRotationAngle = angle }
                if c.isVideoMirroringSupported {
                    c.automaticallyAdjustsVideoMirroring = false
                    c.isVideoMirrored = mirror
                }
            }
            let url = FileManager.default.temporaryDirectory
                .appendingPathComponent("take-\(UUID().uuidString).mov")
            movieOutput.startRecording(to: url, recordingDelegate: self)
        }
    }

    func stopRecording() {
        guard isRecording else { return }
        isRecording = false
        recordingStartedAt = nil
        if isFake { message = "Recording stopped (pretend camera)"; return }
        queue.async { [self] in
            if movieOutput.isRecording { movieOutput.stopRecording() }
        }
    }

    private func saveToPhotos(_ url: URL) {
        PHPhotoLibrary.requestAuthorization(for: .addOnly) { status in
            guard status == .authorized || status == .limited else {
                DispatchQueue.main.async { self.message = "Can't save — allow Photos access in Settings" }
                return
            }
            PHPhotoLibrary.shared().performChanges({
                let req = PHAssetCreationRequest.forAsset()
                let opts = PHAssetResourceCreationOptions()
                opts.shouldMoveFile = true
                req.addResource(with: .video, fileURL: url, options: opts)
            }) { ok, _ in
                DispatchQueue.main.async {
                    self.message = ok ? "Saved to Photos ✓" : "Couldn't save the video"
                }
            }
        }
    }
}

extension CameraController: AVCaptureFileOutputRecordingDelegate {
    func fileOutput(_ output: AVCaptureFileOutput, didFinishRecordingTo url: URL, from connections: [AVCaptureConnection], error: Error?) {
        // Recording can end on its own (phone call, app closed). Save whatever we got.
        var usable = error == nil
        if let err = error as NSError?,
           let finished = err.userInfo[AVErrorRecordingSuccessfullyFinishedKey] as? Bool {
            usable = finished
        }
        DispatchQueue.main.async {
            self.isRecording = false
            self.recordingStartedAt = nil
        }
        if usable { saveToPhotos(url) }
        else { DispatchQueue.main.async { self.message = "Recording failed" } }
    }
}
