import Foundation

/// Raw values match Cube.java: 0=W 1=R 2=B 3=O 4=G 5=Y
enum CubeColor: Int, CaseIterable {
    case white, red, blue, orange, green, yellow
    var letter: Character { Array("WRBOGY")[rawValue] }
    var bit: UInt8 { UInt8(1) << UInt8(rawValue) }
}

enum ColorMask { static let all: UInt8 = 0x3F }   // unknown / any colour

/// URFDLB order. F = red centre, U = white centre (same as Cube.java).
enum Face: Int, CaseIterable {
    case U, R, F, D, L, B
    var letter: String { ["U", "R", "F", "D", "L", "B"][rawValue] }
    var homeColor: CubeColor {
        switch self {
        case .U: return .white
        case .R: return .blue
        case .F: return .red
        case .D: return .yellow
        case .L: return .green
        case .B: return .orange
        }
    }
    var opposite: Face { Face(rawValue: (rawValue + 3) % 6)! }
}

struct Int3: Hashable {
    var x: Int, y: Int, z: Int
    static func + (l: Int3, r: Int3) -> Int3 { Int3(x: l.x + r.x, y: l.y + r.y, z: l.z + r.z) }
    static func - (l: Int3, r: Int3) -> Int3 { Int3(x: l.x - r.x, y: l.y - r.y, z: l.z - r.z) }
    static func * (k: Int, v: Int3) -> Int3 { Int3(x: k * v.x, y: k * v.y, z: k * v.z) }
    static prefix func - (v: Int3) -> Int3 { Int3(x: -v.x, y: -v.y, z: -v.z) }
    func dot(_ o: Int3) -> Int { x * o.x + y * o.y + z * o.z }
    func cross(_ o: Int3) -> Int3 { Int3(x: y * o.z - z * o.y, y: z * o.x - x * o.z, z: x * o.y - y * o.x) }
}

/// 3D model of the 54 stickers; move permutations are generated from it, not hand-typed.
enum CubeGeometry {
    /// Outward normal plus the "right" and "down" directions of a face as seen from outside.
    static func frame(of face: Face) -> (normal: Int3, right: Int3, down: Int3) {
        switch face {
        case .U: return (Int3(x: 0, y: 1, z: 0), Int3(x: 1, y: 0, z: 0), Int3(x: 0, y: 0, z: 1))
        case .D: return (Int3(x: 0, y: -1, z: 0), Int3(x: 1, y: 0, z: 0), Int3(x: 0, y: 0, z: -1))
        case .F: return (Int3(x: 0, y: 0, z: 1), Int3(x: 1, y: 0, z: 0), Int3(x: 0, y: -1, z: 0))
        case .B: return (Int3(x: 0, y: 0, z: -1), Int3(x: -1, y: 0, z: 0), Int3(x: 0, y: -1, z: 0))
        case .R: return (Int3(x: 1, y: 0, z: 0), Int3(x: 0, y: 0, z: -1), Int3(x: 0, y: -1, z: 0))
        case .L: return (Int3(x: -1, y: 0, z: 0), Int3(x: 0, y: 0, z: 1), Int3(x: 0, y: -1, z: 0))
        }
    }

    static func face(withNormal n: Int3) -> Face {
        Face.allCases.first { CubeGeometry.frame(of: $0).normal == n }!
    }

    static func position(face: Face, row: Int, col: Int) -> Int3 {
        let f = frame(of: face)
        return f.normal + (col - 1) * f.right + (row - 1) * f.down
    }

    /// neighbors[face][edge], edge: 0 = top, 1 = right, 2 = bottom, 3 = left
    static let neighbors: [[Face]] = Face.allCases.map { f in
        let fr = CubeGeometry.frame(of: f)
        return [-fr.down, fr.right, fr.down, -fr.right].map { CubeGeometry.face(withNormal: $0) }
    }
    static func neighbor(of face: Face, edge: Int) -> Face { neighbors[face.rawValue][edge] }

    struct Key: Hashable { let pos: Int3; let normal: Int3 }
    static let indexByKey: [Key: Int] = {
        var d = [Key: Int]()
        for f in Face.allCases {
            let n = CubeGeometry.frame(of: f).normal
            for r in 0..<3 { for c in 0..<3 {
                d[Key(pos: CubeGeometry.position(face: f, row: r, col: c), normal: n)] = f.rawValue * 9 + r * 3 + c
            } }
        }
        return d
    }()

    /// `from[i]` = index whose sticker lands on i after a clockwise quarter turn.
    static func quarterTurnPermutation(_ face: Face) -> [Int] {
        let n = frame(of: face).normal
        func rot(_ v: Int3) -> Int3 { n.dot(v) * n - n.cross(v) }   // -90° about n = clockwise seen from outside
        var from = Array(0..<54)
        for f in Face.allCases {
            let normal = frame(of: f).normal
            for r in 0..<3 { for c in 0..<3 {
                let p = position(face: f, row: r, col: c)
                guard p.dot(n) == 1 else { continue }
                let dst = indexByKey[Key(pos: rot(p), normal: rot(normal))]!
                from[dst] = f.rawValue * 9 + r * 3 + c
            } }
        }
        return from
    }
}

struct Move: Hashable, CustomStringConvertible {
    let face: Face
    let turns: Int   // 1 = clockwise, 2 = half, 3 = counter-clockwise
    var description: String { face.letter + (turns == 2 ? "2" : turns == 3 ? "'" : "") }

    static let all: [Move] = Face.allCases.flatMap { f in [1, 2, 3].map { Move(face: f, turns: $0) } }

    /// Half turns are reported as two quarter turns (R2 -> R, R).
    var quarterTurns: [Move] { turns == 2 ? [Move(face: face, turns: 1), Move(face: face, turns: 1)] : [self] }

    var permutation: [Int] { Move.permutations[face.rawValue * 3 + turns - 1] }
    private static let permutations: [[Int]] = {
        var result: [[Int]] = []
        for f in Face.allCases {
            let q = CubeGeometry.quarterTurnPermutation(f)
            var p = Array(0..<54)
            for _ in 0..<3 { p = q.map { p[$0] }; result.append(p) }
        }
        return result
    }()
}

struct CubeState: Hashable {
    let facelets: [CubeColor]   // 54, URFDLB, row-major per face

    static let solved = CubeState(facelets: Face.allCases.flatMap { Array(repeating: $0.homeColor, count: 9) })

    func color(_ face: Face, _ row: Int, _ col: Int) -> CubeColor { facelets[face.rawValue * 9 + row * 3 + col] }
    func applying(_ move: Move) -> CubeState { CubeState(facelets: move.permutation.map { facelets[$0] }) }
    var stateString: String { String(facelets.map(\.letter)) }
}
