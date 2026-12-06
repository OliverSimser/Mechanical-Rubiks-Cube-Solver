import Foundation
import CoreVideo
import CoreGraphics

struct OverlayFace {
    var corners: [CGPoint]                          // normalised 0...1
    var cells: [(point: CGPoint, color: CubeColor?)]
    var isPrimary: Bool
}

extension Observation {
    /// Classifies stickers and records which neighbour centre lies past which edge (the "reference" faces).
    init?(detection: FrameDetection, calibration: ColorCalibration) {
        var result: [FaceObservation] = detection.faces.map { face -> FaceObservation in
            var masks = [UInt8](repeating: ColorMask.all, count: 9)
            var labs = [LabColor?](repeating: nil, count: 9)
            for i in 0..<9 {
                guard let s = face.cells[i] else { continue }
                labs[i] = s.lab
                if let c = calibration.classify(s.lab) { masks[i] = c.mask }
            }
            return FaceObservation(masks: masks, neighborCenters: [:], labs: labs)
        }
        guard let primary = result.first, primary.visibleCount >= 5 else { return nil }

        for p in result.indices {
            let fp = detection.faces[p]
            let cp = fp.point(row: 1, col: 1)
            let cr = fp.colStep.cross(fp.rowStep)
            guard abs(cr) > 1e-6 else { continue }
            for q in result.indices where q != p {
                let m = result[q].masks[4]
                guard let color = CubeColor.allCases.first(where: { $0.bit == m }),
                      let qc = detection.faces[q].cells[4] else { continue }
                let d = qc.center - cp
                let u = d.cross(fp.rowStep) / cr, v = fp.colStep.cross(d) / cr
                if abs(u) > 1.3 * abs(v), abs(u) > 1.5 { result[p].neighborCenters[u > 0 ? 1 : 3] = color }
                else if abs(v) > 1.3 * abs(u), abs(v) > 1.5 { result[p].neighborCenters[v > 0 ? 2 : 0] = color }
            }
        }
        self.init(faces: result.filter { $0.visibleCount >= 4 })
    }
}

/// Runs on the camera frame queue: detection, calibration, stabilising and move tracking.
final class CubeProcessor {
    enum Mode { case calibrating, tracking }

    struct Update {
        var overlayFaces: [OverlayFace]
        var imageAspect: Double
        var mode: Mode
        var calibrationCount: Int
        var calibrationHint: String
        var tilePoints: [CGPoint]
        var guideRect: CGRect?
        var prototypes: [LabColor]
        var commits: [(move: String, state: CubeState)]
        var branchCount: Int
        var unexplainedStreak: Int
    }

    var onUpdate: ((Update) -> Void)?

    private let queue: DispatchQueue
    private let detector = StickerDetector()
    private let tracker = MoveTracker()
    private var calibration = ColorCalibration.defaults
    private var collector = CalibrationCollector()
    private var stabilizer = ObservationStabilizer()
    private var mode = Mode.calibrating
    private var unexplainedStreak = 0
    private var manualCaptureRequested = false
    private var heldHint: (text: String, until: TimeInterval)?
    private static let guideFraction = 0.55   // guide square side, as a fraction of image width

    init(queue: DispatchQueue) { self.queue = queue }

    func captureSideManually() { queue.async { self.manualCaptureRequested = true } }
    func startCalibration() { queue.async { self.mode = .calibrating; self.collector.reset(); self.heldHint = nil } }
    func useDefaultCalibration() { queue.async { self.calibration = .defaults; self.beginTracking() } }
    func resetTracking() { queue.async { self.beginTracking() } }

    private func beginTracking() {
        mode = .tracking
        tracker.reset()               // the first known state is always the solved cube
        stabilizer.reset()
        unexplainedStreak = 0
    }

    func process(_ pixelBuffer: CVPixelBuffer) {
        CVPixelBufferLockBaseAddress(pixelBuffer, .readOnly)
        guard let base = CVPixelBufferGetBaseAddress(pixelBuffer) else {
            CVPixelBufferUnlockBaseAddress(pixelBuffer, .readOnly); return
        }
        let detection = detector.detect(bgra: UnsafePointer(base.assumingMemoryBound(to: UInt8.self)),
                                        width: CVPixelBufferGetWidth(pixelBuffer),
                                        height: CVPixelBufferGetHeight(pixelBuffer),
                                        bytesPerRow: CVPixelBufferGetBytesPerRow(pixelBuffer))
        CVPixelBufferUnlockBaseAddress(pixelBuffer, .readOnly)

        var commits: [(move: String, state: CubeState)] = []
        var calibrationHint = ""
        switch mode {
        case .calibrating:
            let now = ProcessInfo.processInfo.systemUptime
            let status: CalibrationStatus
            if manualCaptureRequested {
                manualCaptureRequested = false
                status = collector.addManual(detector.sampleGuide(fraction: Self.guideFraction))
                heldHint = (status.hint, now + 2)
            } else {
                status = collector.push(detection.faces.first)
                if case .captured = status { heldHint = (status.hint, now + 1) }
            }
            if let held = heldHint, now < held.until { calibrationHint = held.text } else { calibrationHint = status.hint }
            if collector.isComplete, let cal = ColorCalibration(capturedFaces: collector.captured) {
                calibration = cal
                beginTracking()
            }
        case .tracking:
            let obs = Observation(detection: detection, calibration: calibration)
            if let stable = stabilizer.push(obs, at: ProcessInfo.processInfo.systemUptime) {
                var state = tracker.committedState
                switch tracker.process(stable) {
                case .committed(let moves):
                    unexplainedStreak = 0
                    for move in moves {
                        for q in move.quarterTurns {
                            state = state.applying(q)
                            commits.append((q.description, state))
                        }
                    }
                case .unexplained:
                    unexplainedStreak += 1
                case .unchanged, .pending:
                    unexplainedStreak = 0
                }
                if tracker.hypotheses.count == 1 { learnColors(from: stable, state: tracker.hypotheses[0].state) }
            }
        }

        let w = Double(detection.width), h = Double(detection.height)
        func norm(_ p: Vec2) -> CGPoint { CGPoint(x: p.x / w, y: p.y / h) }
        let overlay = detection.faces.enumerated().map { (idx, face) -> OverlayFace in
            let corners = [(-0.5, -0.5), (-0.5, 2.5), (2.5, 2.5), (2.5, -0.5)].map { norm(face.point(row: $0.0, col: $0.1)) }
            let cells = face.cells.compactMap { $0 }.map { s -> (point: CGPoint, color: CubeColor?) in
                (norm(s.center), mode == .tracking ? calibration.classify(s.lab)?.color : nil)
            }
            return OverlayFace(corners: corners, cells: cells, isPrimary: idx == 0)
        }

        let guideHeight = Self.guideFraction * w / h
        let guideRect: CGRect? = mode == .calibrating
            ? CGRect(x: (1 - Self.guideFraction) / 2, y: (1 - guideHeight) / 2, width: Self.guideFraction, height: guideHeight)
            : nil

        onUpdate?(Update(overlayFaces: overlay, imageAspect: w / h, mode: mode,
                         calibrationCount: collector.captured.count, calibrationHint: calibrationHint,
                         tilePoints: detection.tileCenters.map(norm), guideRect: guideRect, prototypes: calibration.prototypes,
                         commits: commits, branchCount: tracker.hypotheses.count,
                         unexplainedStreak: unexplainedStreak))
    }

    private func learnColors(from obs: Observation, state: CubeState) {
        for face in obs.faces {
            let options = face.alignments(in: state)
            guard let first = options.first else { continue }
            let expected = Self.expectedColors(state, first)
            guard options.dropFirst().allSatisfy({ Self.expectedColors(state, $0) == expected }) else { continue }
            for i in 0..<9 { if let lab = face.labs[i] { calibration.adapt(expected[i], toward: lab) } }
        }
    }

    private static func expectedColors(_ s: CubeState, _ a: (face: Face, rotation: Int)) -> [CubeColor] {
        (0..<9).map { i in
            let (r, c) = FaceObservation.canonicalCell(row: i / 3, col: i % 3, rotation: a.rotation)
            return s.color(a.face, r, c)
        }
    }
}
