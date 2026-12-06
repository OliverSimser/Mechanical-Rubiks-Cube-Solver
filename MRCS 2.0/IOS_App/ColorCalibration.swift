import Foundation

struct LabColor: Equatable {
    var l: Double, a: Double, b: Double

    func distance(to o: LabColor) -> Double {
        let dl = (l - o.l) * 0.6, da = a - o.a, db = b - o.b
        return (dl * dl + da * da + db * db).squareRoot()
    }
    var chroma: Double { (a * a + b * b).squareRoot() }
    var hue: Double { let h = atan2(b, a) * 180 / .pi; return h < 0 ? h + 360 : h }

    static func mean(_ c: [LabColor]) -> LabColor {
        let n = Double(c.count)
        return LabColor(l: c.map(\.l).reduce(0, +) / n, a: c.map(\.a).reduce(0, +) / n, b: c.map(\.b).reduce(0, +) / n)
    }

    var rgb: (r: Double, g: Double, b: Double) {
        let fy = (l + 16) / 116, fx = fy + a / 500, fz = fy - b / 200
        func inv(_ t: Double) -> Double { let t3 = t * t * t; return t3 > 0.008856 ? t3 : (t - 16.0 / 116.0) / 7.787 }
        let x = 0.95047 * inv(fx), y = inv(fy), z = 1.08883 * inv(fz)
        func gamma(_ c: Double) -> Double {
            let v = c <= 0.0031308 ? 12.92 * c : 1.055 * pow(c, 1 / 2.4) - 0.055
            return min(1, max(0, v))
        }
        return (gamma(3.2406 * x - 1.5372 * y - 0.4986 * z),
                gamma(-0.9689 * x + 1.8758 * y + 0.0415 * z),
                gamma(0.0557 * x - 0.2040 * y + 1.0570 * z))
    }
}

extension LabColor {
    init(red: Double, green: Double, blue: Double) {   // sRGB 0...255
        func lin(_ c: Double) -> Double { let v = c / 255; return v <= 0.04045 ? v / 12.92 : pow((v + 0.055) / 1.055, 2.4) }
        let r = lin(red), g = lin(green), bl = lin(blue)
        let x = (0.4124 * r + 0.3576 * g + 0.1805 * bl) / 0.95047
        let y = 0.2126 * r + 0.7152 * g + 0.0722 * bl
        let z = (0.0193 * r + 0.1192 * g + 0.9505 * bl) / 1.08883
        func f(_ t: Double) -> Double { t > 0.008856 ? cbrt(t) : 7.787 * t + 16.0 / 116.0 }
        self.init(l: 116 * f(y) - 16, a: 500 * (f(x) - f(y)), b: 200 * (f(y) - f(z)))
    }
}

struct ColorCalibration {
    var prototypes: [LabColor]       // index = CubeColor.rawValue
    var maxDistance: Double = 60

    static let defaults = ColorCalibration(prototypes: [
        LabColor(l: 88, a: 0, b: 6),     // white
        LabColor(l: 45, a: 60, b: 40),   // red
        LabColor(l: 42, a: 12, b: -55),  // blue
        LabColor(l: 62, a: 45, b: 65),   // orange
        LabColor(l: 62, a: -55, b: 45),  // green
        LabColor(l: 86, a: -6, b: 80),   // yellow
    ])

    /// Best colour plus a mask that also allows the runner-up when the two are close (e.g. red/orange).
    func classify(_ lab: LabColor) -> (color: CubeColor, mask: UInt8)? {
        let d = prototypes.map { $0.distance(to: lab) }
        let order = d.indices.sorted { d[$0] < d[$1] }
        guard d[order[0]] <= maxDistance else { return nil }
        let best = CubeColor(rawValue: order[0])!
        var mask = best.bit
        if d[order[1]] < d[order[0]] * 1.25 + 3 { mask |= CubeColor(rawValue: order[1])!.bit }
        return (best, mask)
    }

    /// Slowly follows lighting changes using stickers whose colour is known for certain.
    mutating func adapt(_ color: CubeColor, toward s: LabColor, rate: Double = 0.03) {
        let p = prototypes[color.rawValue]
        guard p.distance(to: s) < 25 else { return }
        prototypes[color.rawValue] = LabColor(l: p.l + (s.l - p.l) * rate, a: p.a + (s.a - p.a) * rate, b: p.b + (s.b - p.b) * rate)
    }
}

extension ColorCalibration {
    /// Labels 6 captured face colours: white = least saturated, the rest by hue order R<O<Y<G<B.
    init?(capturedFaces c: [LabColor]) {
        guard c.count == 6 else { return nil }
        let white = c.indices.min { c[$0].chroma < c[$1].chroma }!
        let others = c.indices.filter { $0 != white }.sorted { c[$0].hue < c[$1].hue }
        let order: [CubeColor] = [.red, .orange, .yellow, .green, .blue]
        let nominal: [Double] = [35, 60, 95, 138, 282]
        var bestShift = 0, bestCost = Double.infinity
        for s in 0..<5 {
            var cost = 0.0
            for i in 0..<5 { let d = abs(c[others[(i + s) % 5]].hue - nominal[i]); cost += min(d, 360 - d) }
            if cost < bestCost { bestCost = cost; bestShift = s }
        }
        var p = ColorCalibration.defaults.prototypes
        p[CubeColor.white.rawValue] = c[white]
        for i in 0..<5 { p[order[i].rawValue] = c[others[(i + bestShift) % 5]] }
        self.init(prototypes: p)
    }
}

/// What calibration is currently seeing, shown to the user.
enum CalibrationStatus {
    case noFace, mixedColours, holding(Double), alreadyCaptured, captured, manualMixed

    var hint: String {
        switch self {
        case .noFace: return "Looking for a side… hold one side flat towards the camera, or fit it in the dashed square and tap Capture side."
        case .mixedColours: return "That side isn't all one colour – the cube must be solved."
        case .holding(let p): return "Found a side – hold still… \(Int(p * 100))%"
        case .alreadyCaptured: return "Already have this colour – turn the cube to a new side."
        case .captured: return "Got it! Now show a new side."
        case .manualMixed: return "Couldn't read one colour – fill the dashed square with the side and try again."
        }
    }
}

/// Collects one colour per solved face the user shows.
struct CalibrationCollector {
    private(set) var captured: [LabColor] = []
    private var candidate: LabColor?
    private var frames = 0
    private let requiredFrames = 8
    var isComplete: Bool { captured.count >= 6 }

    mutating func reset() { captured = []; candidate = nil; frames = 0 }

    mutating func push(_ face: DetectedFace?) -> CalibrationStatus {
        guard !isComplete, let face = face else { frames = 0; return .noFace }
        let labs = face.cells.compactMap { $0?.lab }
        guard labs.count >= 8 else { frames = 0; return .noFace }
        let mean = LabColor.mean(labs)
        guard labs.allSatisfy({ $0.distance(to: mean) < 16 }) else { frames = 0; return .mixedColours }
        guard captured.allSatisfy({ $0.distance(to: mean) > 14 }) else { frames = 0; return .alreadyCaptured }
        if let c = candidate, c.distance(to: mean) < 12 { frames += 1 } else { candidate = mean; frames = 1 }
        guard frames >= requiredFrames, let c = candidate else { return .holding(Double(frames) / Double(requiredFrames)) }
        frames = 0
        captured.append(c)
        return .captured
    }

    /// Manual capture from the 9 cells of the on-screen guide square.
    mutating func addManual(_ labs: [LabColor]) -> CalibrationStatus {
        guard !isComplete, labs.count == 9 else { return .manualMixed }
        let mean = LabColor.mean(labs)
        let good = labs.filter { $0.distance(to: mean) < 22 }
        guard good.count >= 7 else { return .manualMixed }
        let m = LabColor.mean(good)
        guard captured.allSatisfy({ $0.distance(to: m) > 14 }) else { return .alreadyCaptured }
        captured.append(m)
        candidate = nil
        frames = 0
        return .captured
    }
}
