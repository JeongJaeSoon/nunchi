import AVFoundation
import Vision

/// Camera → face features. Frames stay in memory and are dropped as soon as Vision has read them.
final class Tracker: NSObject, AVCaptureVideoDataOutputSampleBufferDelegate {
    /// Called on the main queue; nil when no face is visible.
    var onFeatures: (([Double]?) -> Void)?
    private let session = AVCaptureSession()
    private let queue = DispatchQueue(label: "nunchi.camera")
    // full camera rate: every frame shortens the lag between turning the head and the screen switching
    private let minInterval = CMTime(value: 1, timescale: 30)
    private var lastFrame = CMTime.zero

    static func cameras() -> [AVCaptureDevice] {
        AVCaptureDevice.DiscoverySession(deviceTypes: [.builtInWideAngleCamera, .external], mediaType: .video, position: .unspecified).devices
    }

    /// Starts or switches the camera; an unknown or nil id means the system default camera.
    func start(cameraID: String?) {
        queue.async { [self] in
            guard let dev = Self.cameras().first(where: { $0.uniqueID == cameraID }) ?? AVCaptureDevice.default(for: .video),
                  let input = try? AVCaptureDeviceInput(device: dev) else {
                NSLog("Nunchi: no usable camera")
                return
            }
            session.beginConfiguration()
            session.inputs.forEach(session.removeInput)
            session.sessionPreset = .high
            if session.canAddInput(input) { session.addInput(input) }
            if session.canSetSessionPreset(.hd1280x720) { session.sessionPreset = .hd1280x720 }
            if session.outputs.isEmpty {
                let out = AVCaptureVideoDataOutput()
                out.alwaysDiscardsLateVideoFrames = true
                out.setSampleBufferDelegate(self, queue: queue)
                if session.canAddOutput(out) { session.addOutput(out) }
            }
            session.commitConfiguration()
            if !session.isRunning { session.startRunning() }
        }
    }

    func stop() {
        queue.async { [self] in if session.isRunning { session.stopRunning() } }
    }

    func captureOutput(_ output: AVCaptureOutput, didOutput sample: CMSampleBuffer, from connection: AVCaptureConnection) {
        let t = CMSampleBufferGetPresentationTimeStamp(sample)
        guard t - lastFrame >= minInterval, let pb = CMSampleBufferGetImageBuffer(sample) else { return }
        lastFrame = t
        let request = VNDetectFaceLandmarksRequest()
        try? VNImageRequestHandler(cvPixelBuffer: pb, options: [:]).perform([request])
        let size = CGSize(width: CVPixelBufferGetWidth(pb), height: CVPixelBufferGetHeight(pb))
        let face = request.results?.max { $0.boundingBox.width < $1.boundingBox.width }
        let f = face.flatMap { Self.features($0, size) }
        DispatchQueue.main.async { self.onFeatures?(f) }
    }

    /// Ratios between landmarks rather than positions in the frame, so Center Stage reframing and distance don't matter.
    /// Head pitch alone may not separate stacked screens (people drop their eyes more than their head), so eyelid
    /// opening and pupil height are in too; calibration decides how much each counts.
    private static func features(_ face: VNFaceObservation, _ size: CGSize) -> [Double]? {
        guard let lm = face.landmarks, let le = lm.leftEye, let re = lm.rightEye, let lp = lm.leftPupil,
              let rp = lm.rightPupil, let nose = lm.nose, let lips = lm.outerLips, let contour = lm.faceContour else { return nil }
        func pts(_ r: VNFaceLandmarkRegion2D) -> [CGPoint] { r.pointsInImage(imageSize: size) }
        func center(_ r: VNFaceLandmarkRegion2D) -> CGPoint {
            let p = pts(r)
            return CGPoint(x: p.map(\.x).reduce(0, +) / CGFloat(p.count), y: p.map(\.y).reduce(0, +) / CGFloat(p.count))
        }
        func extent(_ r: VNFaceLandmarkRegion2D) -> CGSize {
            let p = pts(r)
            return CGSize(width: (p.map(\.x).max() ?? 0) - (p.map(\.x).min() ?? 0), height: (p.map(\.y).max() ?? 0) - (p.map(\.y).min() ?? 0))
        }
        let l = center(le), r = center(re)
        let eyeDist = hypot(l.x - r.x, l.y - r.y)
        let le_ = extent(le), re_ = extent(re)
        guard eyeDist > 1, le_.width > 0, re_.width > 0, le_.height > 0, re_.height > 0 else { return nil }
        let eyeY = (l.y + r.y) / 2
        let chinY = pts(contour).map(\.y).min() ?? eyeY
        let pupil = ((center(lp).y - l.y) / le_.height + (center(rp).y - r.y) / re_.height) / 2
        return [
            Double((eyeY - center(nose).y) / eyeDist),
            Double((center(nose).y - center(lips).y) / eyeDist),
            Double((eyeY - chinY) / eyeDist),
            Double((le_.height / le_.width + re_.height / re_.width) / 2),
            Double(pupil),
            face.pitch?.doubleValue ?? 0,
        ]
    }
}
