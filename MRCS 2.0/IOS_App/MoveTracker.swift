import Foundation

/// One face as seen by the camera, in image orientation (never mirrored, rotation unknown).
struct FaceObservation {
    var masks: [UInt8]                     // 9 cells; ColorMask.all = hidden
    var neighborCenters: [Int: CubeColor]  // image edge (0 top,1 right,2 bottom,3 left) -> centre colour seen past it
    var labs: [LabColor?]                  // raw colours, used to adapt calibration

    var visibleCount: Int { masks.filter { $0 != ColorMask.all }.count }

    /// Observed = canonical face rotated clockwise k times.
    static func canonicalCell(row: Int, col: Int, rotation k: Int) -> (Int, Int) {
        switch k & 3 {
        case 0: return (row, col)
        case 1: return (2 - col, row)
        case 2: return (2 - row, 2 - col)
        default: return (col, 2 - row)
        }
    }

    func matches(_ state: CubeState, face: Face, rotation k: Int) -> Bool {
        for (edge, color) in neighborCenters
        where CubeGeometry.neighbor(of: face, edge: (edge - k + 4) % 4).homeColor != color { return false }
        for r in 0..<3 { for c in 0..<3 {
            let m = masks[r * 3 + c]
            if m == ColorMask.all { continue }
            let (cr, cc) = Self.canonicalCell(row: r, col: c, rotation: k)
            if m & state.color(face, cr, cc).bit == 0 { return false }
        } }
        return true
    }

    func alignments(in state: CubeState) -> [(face: Face, rotation: Int)] {
        var out: [(face: Face, rotation: Int)] = []
        for face in Face.allCases where masks[4] == ColorMask.all || masks[4] & face.homeColor.bit != 0 {
            for k in 0..<4 where matches(state, face: face, rotation: k) { out.append((face, k)) }
        }
        return out
    }

    func matchesAny(_ state: CubeState) -> Bool {
        for face in Face.allCases where masks[4] == ColorMask.all || masks[4] & face.homeColor.bit != 0 {
            for k in 0..<4 where matches(state, face: face, rotation: k) { return true }
        }
        return false
    }

    /// Rotation-independent text used to detect "the view has been stable".
    var signature: String {
        var best: String?
        for k in 0..<4 {
            var s = ""
            for r in 0..<3 { for c in 0..<3 {
                let (cr, cc) = Self.canonicalCell(row: r, col: c, rotation: k)
                s += Self.code(masks[cr * 3 + cc])
            } }
            if best == nil || s < best! { best = s }
        }
        return best! + "|" + neighborCenters.values.map { String($0.letter) }.sorted().joined()
    }

    private static func code(_ m: UInt8) -> String {
        if m == ColorMask.all { return "?" }
        if let c = CubeColor.allCases.first(where: { $0.bit == m }) { return String(c.letter) }
        return "(" + String(m, radix: 16) + ")"
    }
}

struct Observation {
    var faces: [FaceObservation]   // most visible first
    /// Only the most visible face is compared (with the neighbour centres seen next to it as reference),
    /// so a misread side face can't block or fake a move.
    func matches(_ state: CubeState) -> Bool { faces.first?.matchesAny(state) ?? false }
    var signature: String { faces.first?.signature ?? "" }
}

/// Emits an observation only after it has been identical for a short time (ignores mid-turn frames).
struct ObservationStabilizer {
    var requiredFrames = 3
    var requiredDuration: TimeInterval = 0.15
    private var signature: String?
    private var since: TimeInterval = 0
    private var frames = 0
    private var lastEmitted: String?

    mutating func reset() { signature = nil; frames = 0; lastEmitted = nil }

    mutating func push(_ obs: Observation?, at time: TimeInterval) -> Observation? {
        guard let obs = obs else { signature = nil; frames = 0; return nil }
        let sig = obs.signature
        if sig != signature { signature = sig; since = time; frames = 1; return nil }
        frames += 1
        guard frames >= requiredFrames, time - since >= requiredDuration, sig != lastEmitted else { return nil }
        lastEmitted = sig
        return obs
    }
}

/// Multi-hypothesis tracker: keeps every cube state that could explain what was seen,
/// and commits moves once all branches agree on them.
final class MoveTracker {
    struct Hypothesis { var state: CubeState; var pending: [Move] }
    enum Outcome { case unchanged, pending(branches: Int), committed([Move]), unexplained }

    var maxDepth = 2          // 2 = also explain one hidden/missed turn
    var recoveryDepth = 3     // deeper search, only when nothing shallower fits and few branches exist
    var maxHypotheses = 64
    private(set) var committedState = CubeState.solved
    private(set) var hypotheses = [Hypothesis(state: .solved, pending: [])]

    func reset(to state: CubeState = .solved) {
        committedState = state
        hypotheses = [Hypothesis(state: state, pending: [])]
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
        var survivors: [Hypothesis] = []
        // Fewest extra moves wins: no change, then 1 move, then 2 (then 3 to recover from missed turns).
        let depthLimit = hypotheses.count <= 4 ? max(maxDepth, recoveryDepth) : maxDepth
        for depth in 0...depthLimit where survivors.isEmpty {
            var seen = Set<CubeState>()
            for h in hypotheses {
                search(from: h.state, moves: h.pending, depth: depth, lastFace: nil, obs: obs) { state, moves in
                    if seen.insert(state).inserted { survivors.append(Hypothesis(state: state, pending: moves)) }
                }
            }
        }
        guard !survivors.isEmpty else { return .unexplained }
        hypotheses = Array(survivors.prefix(maxHypotheses))

        var common = hypotheses[0].pending
        for h in hypotheses.dropFirst() {
            var n = 0
            while n < common.count, n < h.pending.count, common[n] == h.pending[n] { n += 1 }
            common = Array(common.prefix(n))
        }
        if common.isEmpty { return hypotheses.count > 1 ? .pending(branches: hypotheses.count) : .unchanged }

        for m in common { committedState = committedState.applying(m) }
        hypotheses = hypotheses.map { Hypothesis(state: $0.state, pending: Array($0.pending.dropFirst(common.count))) }
        return .committed(common)
    }

    private func search(from state: CubeState, moves: [Move], depth: Int, lastFace: Face?,
                        obs: Observation, found: (CubeState, [Move]) -> Void) {
        if depth == 0 { if obs.matches(state) { found(state, moves) }; return }
        for move in Move.all {
            if let last = lastFace, move.face == last || (move.face == last.opposite && move.face.rawValue < last.rawValue) { continue }
            search(from: state.applying(move), moves: moves + [move], depth: depth - 1,
                   lastFace: move.face, obs: obs, found: found)
        }
    }
}
