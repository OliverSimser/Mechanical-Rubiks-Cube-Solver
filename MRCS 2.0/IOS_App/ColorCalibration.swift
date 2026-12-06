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
    /// Uses the colour captured for each named side.
    init(captured: [CubeColor: LabColor]) {
        var p = ColorCalibration.defaults.prototypes
        for (color, lab) in captured { p[color.rawValue] = lab }
        self.init(prototypes: p)
    }
}

extension CubeColor {
    var name: String { ["WHITE", "RED", "BLUE", "ORANGE", "GREEN", "YELLOW"][rawValue] }

    /// Rough check that a measured colour could be this side, so a hand, the background or the wrong side
    /// isn't captured by mistake. Kept generous because lighting shifts colours.
    func isPlausible(_ c: LabColor) -> Bool {
        let h = c.hue
        switch self {
        case .white: return c.chroma < 20 && c.l > 55
        case .red, .orange: return c.chroma >= 25 && (h < 85 || h > 330)
        case .yellow: return c.chroma >= 25 && h >= 60 && h < 130
        case .green: return c.chroma >= 20 && h >= 100 && h < 200
        case .blue: return c.chroma >= 20 && h >= 200 && h < 330
        }
    }
}

/// What calibration is currently seeing, shown to the user.
enum CalibrationStatus {
    case noFace(CubeColor)
    case mixedColours(CubeColor)
    case holding(CubeColor, Double)
    case alreadyCaptured(CubeColor, wanted: CubeColor)
    case wrongColour(CubeColor, manual: Bool)
    case captured(CubeColor, next: CubeColor?)
    case manualMixed(CubeColor)
    case done

    var hint: String {
        switch self {
        case .noFace(let want):
            return "Show the \(want.name) side flat to the camera (or fill the dashed square with it and tap Capture side)."
        case .mixedColours(let want):
            return "That side isn't all one colour – the cube must be solved. Show the \(want.name) side."
        case .holding(let want, let p):
            return "Reading the \(want.name) side – hold still… \(Int(p * 100))%"
        case .alreadyCaptured(let seen, let want):
            return "That's the \(seen.name) side again – show the \(want.name) side."
        case .wrongColour(let want, let manual):
            return manual
                ? "That doesn't look \(want.name). Tap Capture side again to use it anyway."
                : "That doesn't look \(want.name) – show the \(want.name) side."
        case .captured(let got, let next):
            return next.map { "Got \(got.name)! Now show the \($0.name) side." } ?? "Got \(got.name)! All 6 colours captured."
        case .manualMixed(let want):
            return "Couldn't read one colour – fill the dashed square with the \(want.name) side and try again."
        case .done:
            return "All 6 colours captured."
        }
    }
}

/// Collects the colour of each named side of the solved cube, asking for them one at a time, so it never
/// has to guess which colour is which.
struct CalibrationCollector {
    static let order: [CubeColor] = [.white, .red, .blue, .orange, .green, .yellow]

    private(set) var captured: [CubeColor: LabColor] = [:]
    private var candidate: LabColor?
    private var frames = 0
    private let requiredFrames = 8
    private var manualOverride: CubeColor?

    var next: CubeColor? { Self.order.first { captured[$0] == nil } }
    var isComplete: Bool { next == nil }

    mutating func reset() { captured = [:]; candidate = nil; frames = 0; manualOverride = nil }

    mutating func push(_ face: DetectedFace?) -> CalibrationStatus {
        guard let want = next else { return .done }
        guard let face = face else { frames = 0; return .noFace(want) }
        let labs = face.cells.compactMap { $0?.lab }
        guard labs.count >= 8 else { frames = 0; return .noFace(want) }
        let mean = LabColor.mean(labs)
        guard labs.allSatisfy({ $0.distance(to: mean) < 16 }) else { frames = 0; return .mixedColours(want) }
        if let dup = captured.first(where: { $0.value.distance(to: mean) <= 14 }) {
            frames = 0
            return .alreadyCaptured(dup.key, wanted: want)
        }
        guard want.isPlausible(mean) else { frames = 0; return .wrongColour(want, manual: false) }
        if let c = candidate, c.distance(to: mean) < 12 { frames += 1 } else { candidate = mean; frames = 1 }
        guard frames >= requiredFrames, let c = candidate else {
            return .holding(want, Double(frames) / Double(requiredFrames))
        }
        return accept(c, as: want)
    }

    /// Manual capture from the 9 cells of the on-screen guide square.
    mutating func addManual(_ labs: [LabColor]) -> CalibrationStatus {
        guard let want = next else { return .done }
        guard labs.count == 9 else { return .manualMixed(want) }
        let mean = LabColor.mean(labs)
        let good = labs.filter { $0.distance(to: mean) < 22 }
        guard good.count >= 7 else { return .manualMixed(want) }
        let m = LabColor.mean(good)
        if let dup = captured.first(where: { $0.value.distance(to: m) <= 14 }) {
            return .alreadyCaptured(dup.key, wanted: want)
        }
        // A second tap accepts a colour that failed the check (e.g. unusual lighting).
        if !want.isPlausible(m) && manualOverride != want {
            manualOverride = want
            return .wrongColour(want, manual: true)
        }
        return accept(m, as: want)
    }

    private mutating func accept(_ c: LabColor, as color: CubeColor) -> CalibrationStatus {
        captured[color] = c
        frames = 0
        candidate = nil
        manualOverride = nil
        // If two similar colours were shown the wrong way round, fix it: red's hue is below orange's,
        // and yellow's is below green's.
        swapIfReversed(lower: .red, higher: .orange)
        swapIfReversed(lower: .yellow, higher: .green)
        return .captured(color, next: next)
    }

    private mutating func swapIfReversed(lower: CubeColor, higher: CubeColor) {
        guard let a = captured[lower], let b = captured[higher] else { return }
        func hue(_ c: LabColor) -> Double { c.hue > 300 ? c.hue - 360 : c.hue }
        if hue(a) > hue(b) {
            captured[lower] = b
            captured[higher] = a
        }
    }
}
