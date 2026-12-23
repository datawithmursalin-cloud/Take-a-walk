import AVFoundation
import Vision
import WalkCore

/// Looks at the chair through this Mac's own webcam, only when asked to. Each frame is checked in memory
/// and dropped: nothing is saved, shown or sent, and no audio is captured.
@MainActor
final class DeskCamera: NSObject, AVCaptureVideoDataOutputSampleBufferDelegate {
    private static let warmUp: TimeInterval = 10
    private let queue = DispatchQueue(label: "local.takeawalk.camera")
    private var session: AVCaptureSession?
    private var device: AVCaptureDevice?
    private var startedAt = Date.distantPast
    private var latest: (reading: DeskPresence.Reading, at: Date)?
    private var askedForAccess = false
    private var problem: String?
    private var isEnabled = false
    /// Only touched on `queue`.
    nonisolated(unsafe) private var lastChecked = CMTime.negativeInfinity

    /// Nil between looks, and until the first picture of a new one.
    var reading: DeskPresence.Reading? {
        guard isEnabled, problem == nil else { return .unknown }
        guard session != nil, !isSettling else { return nil }
        guard let latest, Date().timeIntervalSince(latest.at) < Self.warmUp else { return .unknown }
        return latest.reading
    }

    /// Just switched on, with no picture yet.
    var isSettling: Bool {
        session != nil && (latest?.at ?? .distantPast) < startedAt && Date().timeIntervalSince(startedAt) < Self.warmUp
    }

    var status: String? {
        if let problem { return problem }
        guard let device else { return nil }
        switch latest?.reading {
        case nil where isSettling: return "Starting \(device.localizedName)…"
        case .sitting: return "\(device.localizedName) last saw you sitting."
        case .standing: return "\(device.localizedName) last saw you standing."
        case .away: return "\(device.localizedName) last saw nobody."
        default: return "\(device.localizedName) can't see. Check the light and the lens cover."
        }
    }

    /// Safe to call every second; also picks up a webcam that was unplugged or reconnected.
    func setEnabled(_ enabled: Bool, looking: Bool) {
        isEnabled = enabled
        if !enabled || !looking || device?.isConnected == false { stop() }
        if !enabled { problem = nil; device = nil; latest = nil }
        if enabled, looking, session == nil { start() }
    }

    private func start() {
        problem = nil
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized:
            break
        case .notDetermined:
            problem = "Waiting for you to allow the camera."
            if !askedForAccess {
                askedForAccess = true
                AVCaptureDevice.requestAccess(for: .video) { @Sendable _ in }
            }
            return
        default:
            problem = "Camera access is off. Turn it on in System Settings → Privacy & Security → Camera."
            return
        }

        let external: AVCaptureDevice.DeviceType
        if #available(macOS 14, *) { external = .external } else { external = .externalUnknown }
        // An iPhone nearby also shows up as a camera; never switch that one on.
        guard let camera = AVCaptureDevice.DiscoverySession(
            deviceTypes: [external, .builtInWideAngleCamera], mediaType: .video, position: .unspecified
        ).devices.first(where: { !$0.isContinuityCamera }) else {
            problem = "No webcam found."
            return
        }
        let capture = AVCaptureSession()
        let output = AVCaptureVideoDataOutput()
        output.videoSettings = [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_420YpCbCr8BiPlanarFullRange]
        output.setSampleBufferDelegate(self, queue: queue)
        guard let input = try? AVCaptureDeviceInput(device: camera),
              capture.canAddInput(input), capture.canAddOutput(output) else {
            problem = "\(camera.localizedName) could not start."
            return
        }
        capture.addInput(input)
        capture.addOutput(output)
        if capture.canSetSessionPreset(.vga640x480) { capture.sessionPreset = .vga640x480 }
        session = capture
        device = camera
        startedAt = Date()
        nonisolated(unsafe) let starting = capture
        queue.async { starting.startRunning() }
    }

    private func stop() {
        guard let session else { return }
        self.session = nil
        nonisolated(unsafe) let stopping = session
        queue.async { stopping.stopRunning() }
    }

    nonisolated func captureOutput(_ output: AVCaptureOutput, didOutput buffer: CMSampleBuffer,
                                   from connection: AVCaptureConnection) {
        let time = CMSampleBufferGetPresentationTimeStamp(buffer)
        // One look a second is plenty; abs() because the clock restarts with a different webcam.
        guard !lastChecked.isNumeric || abs((time - lastChecked).seconds) >= 1,
              let image = CMSampleBufferGetImageBuffer(buffer) else { return }
        lastChecked = time
        let faces = VNDetectFaceLandmarksRequest()
        let body = VNDetectHumanRectanglesRequest()
        let checked = (try? VNImageRequestHandler(cvPixelBuffer: image).perform([faces, body])) != nil
        let face = faces.results?.max { $0.boundingBox.height < $1.boundingBox.height }
        let reading = !checked ? .unknown : DeskPresence.reading(
            faceHeight: Double(face?.boundingBox.height ?? 0),
            seesEyes: face.map(Self.seesEyes) ?? false,
            bodyHeight: body.results?.map { Double($0.boundingBox.height) }.max() ?? 0,
            brightness: Self.brightness(of: image))
        Task { @MainActor in
            if self.session != nil { self.latest = (reading, Date()) }
        }
    }

    /// Vision also guesses where eyes would be outside the picture; those don't count.
    nonisolated private static func seesEyes(_ face: VNFaceObservation) -> Bool {
        let picture = CGRect(x: 0, y: 0, width: 1, height: 1)
        return [face.landmarks?.leftEye, face.landmarks?.rightEye].contains { eye in
            guard let points = eye?.pointsInImage(imageSize: picture.size), !points.isEmpty else { return false }
            return points.allSatisfy(picture.contains)
        }
    }

    /// Average of the luma plane, from 0 (black) to 1, sampled every 16 pixels.
    nonisolated private static func brightness(of image: CVPixelBuffer) -> Double {
        CVPixelBufferLockBaseAddress(image, .readOnly)
        defer { CVPixelBufferUnlockBaseAddress(image, .readOnly) }
        guard let base = CVPixelBufferGetBaseAddressOfPlane(image, 0) else { return 0 }
        let row = CVPixelBufferGetBytesPerRowOfPlane(image, 0)
        var total = 0, count = 0
        for y in stride(from: 0, to: CVPixelBufferGetHeightOfPlane(image, 0), by: 16) {
            for x in stride(from: 0, to: CVPixelBufferGetWidthOfPlane(image, 0), by: 16) {
                total += Int(base.load(fromByteOffset: y * row + x, as: UInt8.self))
                count += 1
            }
        }
        return count == 0 ? 0 : Double(total) / Double(count) / 255
    }
}
