import Foundation

/// One face as seen by the camera, in image orientation (never mirrored; which cube face it is and how
/// it's rotated is worked out from the centre colours and the neighbouring faces).
struct FaceObservation {
    var masks: [UInt8]       // 9 cells; ColorMask.all = hidden (finger, glare) or unknown
    var labs: [LabColor?]    // raw colours, used to adapt calibration

    var visibleCount: Int { masks.filter { $0 != ColorMask.all }.count }
    var centerColor: CubeColor? { CubeColor.allCases.first { $0.bit == masks[4] } }

    /// Observed = canonical face rotated clockwise k times.
    static func canonicalCell(row: Int, col: Int, rotation k: Int) -> (Int, Int) {
        switch k & 3 {
        case 0: return (row, col)
        case 1: return (2 - col, row)
        case 2: return (2 - row, 2 - col)
        default: return (col, 2 - row)
        }
    }

    /// e.g. "RRR GGG ?GG"
    var text: String {
        var s = ""
        for i in 0..<9 {
            if i > 0 && i % 3 == 0 { s += " " }
            var letter = "?"
            for c in CubeColor.allCases where c.bit == masks[i] { letter = String(c.letter) }
            s += letter
        }
        return s
    }
}

/// Face `b` lies past image edge `edgeA` of face `a`, and `a` lies past image edge `edgeB` of `b`
/// (edges: 0 top, 1 right, 2 bottom, 3 left).
struct FaceLink { var a: Int; var b: Int; var edgeA: Int; var edgeB: Int }

/// A visible sticker placed onto the cube for one possible way the cube is being held.
struct PlacedCell { var index: Int; var mask: UInt8; var lab: LabColor? }

/// One way of splitting the camera image into faces, together with every way the cube could be held that
/// agrees with the centre colours seen. Centres never move, so two neighbouring faces with visible centres
/// pin down exactly how the cube is held; then every visible sticker of every face can be checked.
struct ViewInterpretation {
    struct Orientation { var cells: [PlacedCell]; var extraCost: Double }

    var kind: Int
    var faces: [FaceObservation]   // most visible first
    var links: [FaceLink]
    private(set) var orientations: [Orientation] = []

    init(kind: Int, faces: [FaceObservation], links: [FaceLink]) {
        self.kind = kind
        self.faces = faces
        self.links = links
        guard !faces.isEmpty else { return }
        // With linked faces, allow one misread centre (at a cost); a lone face must show its real centre.
        let maxCentreMismatches = links.isEmpty ? 0 : 1
        for f0 in Face.allCases {
            for k0 in 0..<4 {
                guard let assignment = Self.assign(root: (f0, k0), links: links) else { continue }
                var centreMismatches = 0
                var cells: [PlacedCell] = []
                for (i, a) in assignment {
                    let face = faces[i]
                    let centreMask: UInt8 = face.masks[4]
                    let homeBit: UInt8 = a.face.homeColor.bit
                    if centreMask != ColorMask.all && (centreMask & homeBit) == 0 { centreMismatches += 1 }
                    for r in 0..<3 { for c in 0..<3 {
                        let m = face.masks[r * 3 + c]
                        guard m != ColorMask.all else { continue }
                        let (cr, cc) = FaceObservation.canonicalCell(row: r, col: c, rotation: a.rotation)
                        let index: Int = a.face.rawValue * 9 + cr * 3 + cc
                        cells.append(PlacedCell(index: index, mask: m, lab: face.labs[r * 3 + c]))
                    } }
                }
                guard centreMismatches <= maxCentreMismatches else { continue }
                orientations.append(Orientation(cells: cells, extraCost: 2 * Double(centreMismatches)))
            }
        }
    }

    /// Starting from face 0 being cube face `root.face` rotated `root.rotation`, works out which cube face
    /// every linked image face must be. Returns nil if the links contradict each other.
    private static func assign(root: (Face, Int), links: [FaceLink]) -> [Int: (face: Face, rotation: Int)]? {
        var assignment: [Int: (face: Face, rotation: Int)] = [0: (face: root.0, rotation: root.1)]
        var queue = [0]
        while let p = queue.popLast() {
            let (fp, kp) = assignment[p]!
            for l in links where l.a == p || l.b == p {
                let q = l.a == p ? l.b : l.a
                let eP = l.a == p ? l.edgeA : l.edgeB
                let eQ = l.a == p ? l.edgeB : l.edgeA
                // Image edge e of a face rotated k shows the face's own edge (e - k).
                let edgeOnP: Int = ((eP - kp) % 4 + 4) % 4
                let fq = CubeGeometry.neighbor(of: fp, edge: edgeOnP)
                guard let cq = CubeGeometry.neighbors[fq.rawValue].firstIndex(of: fp) else { return nil }
                let kq: Int = ((eQ - cq) % 4 + 4) % 4
                if let existing = assignment[q] {
                    if existing.face != fq || existing.rotation != kq { return nil }
                } else {
                    assignment[q] = (face: fq, rotation: kq)
                    queue.append(q)
                }
            }
        }
        return assignment
    }
}

/// Everything usable from one steady camera view.
struct Observation {
    struct Fit { var cost: Double; var mismatches: Int; var cells: Int; var interpretation: Int; var orientation: Int }

    /// Cost per visible sticker that one interpretation reads less than the best one; stops a split that
    /// reads very little from "explaining" everything.
    static let unseenWeight = 0.3

    let interpretations: [ViewInterpretation]
    let maxCells: Int
    /// Cost of a perfect match (no misread stickers) for the best possible interpretation.
    let floorCost: Double

    init(interpretations: [ViewInterpretation]) {
        self.interpretations = interpretations
        var mostCells = 0
        for view in interpretations {
            for o in view.orientations { mostCells = max(mostCells, o.cells.count) }
        }
        var lowest = Double.infinity
        for view in interpretations {
            for o in view.orientations {
                let unseen = Double(mostCells - o.cells.count)
                lowest = min(lowest, o.extraCost + Self.unseenWeight * unseen)
            }
        }
        maxCells = mostCells
        floorCost = lowest.isFinite ? lowest : 0
    }

    /// How well a cube state explains this view: number of stickers that don't match, for the best
    /// interpretation and way of holding the cube. Hidden stickers cost nothing.
    func fit(_ state: CubeState) -> Fit {
        var best = Fit(cost: .infinity, mismatches: 0, cells: 0, interpretation: 0, orientation: 0)
        for (i, view) in interpretations.enumerated() {
            for (o, orientation) in view.orientations.enumerated() {
                var m = 0
                for c in orientation.cells where c.mask & state.facelets[c.index].bit == 0 { m += 1 }
                let unseen = Double(maxCells - orientation.cells.count)
                let cost: Double = Double(m) + orientation.extraCost + Self.unseenWeight * unseen
                if cost < best.cost {
                    best = Fit(cost: cost, mismatches: m, cells: orientation.cells.count, interpretation: i, orientation: o)
                }
            }
        }
        return best
    }

    /// Readings of every interpretation in a fixed layout, used to detect "the view has been steady".
    var stabilityKey: [UInt8] {
        var key = [UInt8](repeating: 0xFE, count: 4 * 27)
        for view in interpretations where view.kind >= 0 && view.kind < 4 {
            for (f, face) in view.faces.prefix(3).enumerated() {
                for i in 0..<9 { key[view.kind * 27 + f * 9 + i] = face.masks[i] }
            }
        }
        return key
    }
}

/// Emits an observation once the view has stopped changing for a moment (ignores mid-turn frames).
struct ObservationStabilizer {
    var requiredFrames = 3
    var requiredDuration: TimeInterval = 0.15
    private var previous: [UInt8]?
    private var since: TimeInterval = 0
    private var frames = 0
    private var lastEmitted: [UInt8]?

    mutating func reset() { previous = nil; frames = 0; lastEmitted = nil }

    /// Cells that differ; a split that only exists in one of the two frames is ignored.
    private static func difference(_ a: [UInt8], _ b: [UInt8]) -> Int {
        let absent: UInt8 = 0xFE
        var d = 0
        for i in a.indices {
            let x = a[i], y = b[i]
            if x == absent || y == absent { continue }
            if x != y { d += 1 }
        }
        return d
    }

    mutating func push(_ obs: Observation?, at time: TimeInterval) -> Observation? {
        guard let obs = obs else { previous = nil; frames = 0; return nil }
        let key = obs.stabilityKey
        if let p = previous, Self.difference(p, key) <= 1 { frames += 1 } else { since = time; frames = 1 }
        previous = key
        guard frames >= requiredFrames, time - since >= requiredDuration else { return nil }
        if let last = lastEmitted, Self.difference(last, key) < 2 { return nil }
        lastEmitted = key
        return obs
    }
}

/// Keeps every cube state that could explain what has been seen, scored by how many stickers it gets
/// wrong (fingers and misreads cost a little instead of ruling a state out), and confirms moves once all
/// remaining possibilities agree on them.
final class MoveTracker {
    struct Hypothesis { var state: CubeState; var pending: [Move]; var score: Double }
    enum Outcome { case unchanged, pending(branches: Int), committed([Move]), unexplained }

    var maxDepth = 2          // 2 = also explain one hidden/missed turn
    var recoveryDepth = 3     // deeper search when few possibilities are left
    var maxHypotheses = 48
    var maxPending = 4        // never carry more than this many unconfirmed moves
    var movePenalty = 1.5     // a move must explain at least 2 differing stickers to beat "a misread"…
    var keepMargin = 0.9      // …and a possibility is dropped once it's clearly worse than the best

    private(set) var committedState = CubeState.solved
    private(set) var hypotheses = [Hypothesis(state: .solved, pending: [], score: 0)]
    private(set) var lastFit: Observation.Fit?

    func reset(to state: CubeState = .solved) {
        committedState = state
        hypotheses = [Hypothesis(state: state, pending: [], score: 0)]
        lastFit = nil
    }

    /// The still-undecided move sequences, e.g. ["R", "L'"].
    var pendingOptions: [String] {
        var seen = Set<String>(), out: [String] = []
        for h in hypotheses {
            let s = h.pending.map(\.description).joined(separator: " ")
            if !s.isEmpty, seen.insert(s).inserted { out.append(s) }
        }
        return out
    }

    func process(_ obs: Observation) -> Outcome {
        lastFit = nil
        var candidates: [CubeState: (pending: [Move], total: Double, fit: Observation.Fit, added: Int)] = [:]
        var bestTotal = Double.infinity
        let depthLimit = hypotheses.count <= 4 ? max(maxDepth, recoveryDepth) : maxDepth
        for depth in 0...depthLimit {
            // Deeper searches can only help if a perfect match there could still beat the best so far.
            let bestPossible: Double = obs.floorCost + Double(depth) * movePenalty
            if bestPossible > bestTotal + keepMargin { break }
            for h in hypotheses {
                search(from: h.state, moves: h.pending, depth: depth, lastFace: nil) { state, moves in
                    let fit = obs.fit(state)
                    let moveCost: Double = Double(depth) * movePenalty
                    let total: Double = h.score + fit.cost + moveCost
                    if let existing = candidates[state], existing.total <= total { return }
                    candidates[state] = (pending: moves, total: total, fit: fit, added: depth)
                    if total < bestTotal { bestTotal = total }
                }
            }
        }
        guard let best = candidates.values.min(by: { $0.total < $1.total }), best.fit.cost.isFinite else { return .unexplained }
        // Be strict: a bad reading must never be "explained" by inventing moves.
        // At most one wrong sticker per visible face, and none at all if it takes 2+ moves to explain the view.
        guard best.fit.mismatches <= max(1, best.fit.cells / 9) else { return .unexplained }
        guard best.added < 2 || best.fit.mismatches == 0 else { return .unexplained }
        lastFit = best.fit

        var survivors: [Hypothesis] = []
        for (state, c) in candidates where c.total <= bestTotal + keepMargin && c.pending.count <= maxPending {
            survivors.append(Hypothesis(state: state, pending: c.pending, score: c.total - bestTotal))
        }
        guard !survivors.isEmpty else { return .unexplained }
        survivors.sort { (a: Hypothesis, b: Hypothesis) -> Bool in
            if a.score != b.score { return a.score < b.score }
            return a.pending.count < b.pending.count
        }
        hypotheses = Array(survivors.prefix(maxHypotheses))

        var common = hypotheses[0].pending
        for h in hypotheses.dropFirst() {
            var n = 0
            while n < common.count, n < h.pending.count, common[n] == h.pending[n] { n += 1 }
            common = Array(common.prefix(n))
        }
        if common.isEmpty { return hypotheses.count > 1 ? .pending(branches: hypotheses.count) : .unchanged }

        for m in common { committedState = committedState.applying(m) }
        hypotheses = hypotheses.map { Hypothesis(state: $0.state, pending: Array($0.pending.dropFirst(common.count)), score: $0.score) }
        return .committed(common)
    }

    private func search(from state: CubeState, moves: [Move], depth: Int, lastFace: Face?,
                        found: (CubeState, [Move]) -> Void) {
        if depth == 0 { found(state, moves); return }
        for move in Move.all {
            if let last = lastFace {
                if move.face == last { continue }
                // Opposite faces commute: only try them in one order.
                if move.face == last.opposite && move.face.rawValue < last.rawValue { continue }
            }
            search(from: state.applying(move), moves: moves + [move], depth: depth - 1, lastFace: move.face, found: found)
        }
    }
}
