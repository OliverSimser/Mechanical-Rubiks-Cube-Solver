import Foundation
import CoreVideo
import CoreGraphics

struct OverlayFace {
    var corners: [CGPoint]                          // normalised 0...1
    var cells: [(point: CGPoint, color: CubeColor?)]
    var isPrimary: Bool
}

extension Observation {
    /// Classifies the stickers of every possible face split and works out which faces touch which.
    init?(detection: FrameDetection, calibration: ColorCalibration) {
        var views: [ViewInterpretation] = []
        for interp in detection.interpretations {
            let detected = interp.faces.filter { $0.visibleCount >= 3 }.sorted { $0.visibleCount > $1.visibleCount }
            guard let first = detected.first, first.visibleCount >= 5 else { continue }
            let faces = detected.map { face -> FaceObservation in
                var masks = [UInt8](repeating: ColorMask.all, count: 9)
                var labs = [LabColor?](repeating: nil, count: 9)
                for i in 0..<9 {
                    guard let s = face.cells[i] else { continue }
                    labs[i] = s.lab
                    if let c = calibration.classify(s.lab) { masks[i] = c.mask }
                }
                return FaceObservation(masks: masks, labs: labs)
            }
            let view = ViewInterpretation(kind: interp.kind.rawValue, faces: faces, links: Self.links(detected))
            if !view.orientations.isEmpty { views.append(view) }
        }
        guard !views.isEmpty else { return nil }
        self.init(interpretations: views)
    }

    static func links(_ faces: [DetectedFace]) -> [FaceLink] {
        var out: [FaceLink] = []
        for a in faces.indices {
            for b in faces.indices where b > a {
                if let ea = edge(of: faces[a], toward: faces[b]), let eb = edge(of: faces[b], toward: faces[a]) {
                    out.append(FaceLink(a: a, b: b, edgeA: ea, edgeB: eb))
                }
            }
        }
        return out
    }

    /// Which image edge of `f` (0 top, 1 right, 2 bottom, 3 left) faces `g`.
    private static func edge(of f: DetectedFace, toward g: DetectedFace) -> Int? {
        // Faces cut from the cube outline share two exact corners.
        if let q = f.quad, let r = g.quad {
            let shared = (0..<4).filter { i in r.contains { ($0 - q[i]).length < 1.5 } }
            if shared.count == 2 {
                let i = shared[0], j = shared[1]
                if j == i + 1 { return i }       // quad edges: q0q1 top, q1q2 right, q2q3 bottom
                if i == 0 && j == 3 { return 3 } // q3q0 left
            }
        }
        let cr = f.colStep.cross(f.rowStep)
        guard abs(cr) > 1e-6 else { return nil }
        let d = g.point(row: 1, col: 1) - f.point(row: 1, col: 1)
        let u = d.cross(f.rowStep) / cr, v = f.colStep.cross(d) / cr
        if abs(u) > 1.3 * abs(v), abs(u) > 1.5 { return u > 0 ? 1 : 3 }
        if abs(v) > 1.3 * abs(u), abs(v) > 1.5 { return v > 0 ? 2 : 0 }
        return nil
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
        var seenCells: [CubeColor?]          // what the camera reads on the main face (empty = no face)
        var seenReferences: String
        var trackerStatus: String
        var event: String?
        var prototypes: [LabColor]
        var commits: [(move: String, state: CubeState)]
        var branchCount: Int
        var unexplainedStreak: Int
        var provisional: CubeState?   // best guess while still deciding between possibilities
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
    private var trackerStatus = "Show the cube and hold it steady."
    private var preferredKind: (kind: Int, until: TimeInterval)?   // face split the tracker last found best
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
        preferredKind = nil
        trackerStatus = "Tracking from a solved cube. Turn a side, then hold the cube steady."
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
        var seenCells: [CubeColor?] = []
        var seenReferences = ""
        var event: String?
        let now = ProcessInfo.processInfo.systemUptime
        // Show the face split the tracker last found to fit best (if still recent), else the detector's guess.
        var shown = detection.interpretations.first
        if mode == .tracking, let p = preferredKind, now < p.until,
           let match = detection.interpretations.first(where: { $0.kind.rawValue == p.kind }) { shown = match }
        switch mode {
        case .calibrating:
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
            if let faces = shown?.faces, let main = faces.max(by: { $0.visibleCount < $1.visibleCount }) {
                seenCells = main.cells.map { cell in cell.flatMap { calibration.classify($0.lab)?.color } }
                let centres = faces.compactMap { face in face.cells[4].flatMap { calibration.classify($0.lab)?.color } }
                if !centres.isEmpty { seenReferences = centres.map { String($0.letter) }.joined(separator: " ") }
            }
            if let stable = stabilizer.push(obs, at: now) {
                var state = tracker.committedState
                let outcome = tracker.process(stable)
                switch outcome {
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
                trackerStatus = Self.describe(outcome, pending: tracker.pendingOptions)
                let fit = tracker.lastFit
                let view = stable.interpretations[fit?.interpretation ?? 0]
                if fit != nil { preferredKind = (view.kind, now + 1.5) }
                let misread = fit.map { $0.mismatches > 0 ? " (\($0.mismatches) misread)" : "" } ?? ""
                event = view.faces.map(\.text).joined(separator: " | ") + misread + " → " + trackerStatus
                if tracker.hypotheses.count == 1 { learnColors(from: stable, state: tracker.hypotheses[0].state) }
            }
        }

        let w = Double(detection.width), h = Double(detection.height)
        func norm(_ p: Vec2) -> CGPoint { CGPoint(x: p.x / w, y: p.y / h) }
        let shownFaces: [DetectedFace] = shown?.faces ?? []
        let overlay = shownFaces.enumerated().map { (idx, face) -> OverlayFace in
            var corners: [CGPoint] = []
            if let q = face.quad {
                corners = q.map { norm($0) }
            } else {
                for (r, c) in [(-0.5, -0.5), (-0.5, 2.5), (2.5, 2.5), (2.5, -0.5)] { corners.append(norm(face.point(row: r, col: c))) }
            }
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
                         tilePoints: detection.tileCenters.map(norm), guideRect: guideRect,
                         seenCells: seenCells, seenReferences: seenReferences,
                         trackerStatus: trackerStatus, event: event, prototypes: calibration.prototypes,
                         commits: commits, branchCount: tracker.hypotheses.count,
                         unexplainedStreak: unexplainedStreak,
                         provisional: mode == .tracking && !tracker.pendingOptions.isEmpty ? tracker.hypotheses.first?.state : nil))
    }

    private static func describe(_ outcome: MoveTracker.Outcome, pending: [String]) -> String {
        let undecided = pending.isEmpty ? "" : " Still deciding: \(pending.joined(separator: " or "))."
        switch outcome {
        case .unchanged:
            return "No change – matches the tracked cube."
        case .pending:
            return "Saw a change – could be \(pending.joined(separator: " or ")). Keep going or show another side."
        case .committed(let moves):
            return "Move registered: \(moves.map(\.description).joined(separator: " "))." + undecided
        case .unexplained:
            return "Can't explain this view (misread?) – hold steadier or show the side you turned."
        }
    }

    /// Slowly adapts the colour calibration using stickers whose colour is now known for certain.
    private func learnColors(from obs: Observation, state: CubeState) {
        let fit = obs.fit(state)
        guard fit.cost.isFinite, fit.mismatches <= 1 else { return }
        for cell in obs.interpretations[fit.interpretation].orientations[fit.orientation].cells {
            let expected = state.facelets[cell.index]
            if let lab = cell.lab, cell.mask & expected.bit != 0 { calibration.adapt(expected, toward: lab) }
        }
    }
}
