import Foundation

struct Vec2 {
    var x: Double, y: Double
    static func + (l: Vec2, r: Vec2) -> Vec2 { Vec2(x: l.x + r.x, y: l.y + r.y) }
    static func - (l: Vec2, r: Vec2) -> Vec2 { Vec2(x: l.x - r.x, y: l.y - r.y) }
    static func * (v: Vec2, k: Double) -> Vec2 { Vec2(x: v.x * k, y: v.y * k) }
    func cross(_ o: Vec2) -> Double { x * o.y - y * o.x }
    var length: Double { (x * x + y * y).squareRoot() }
}

struct DetectedSticker { var center: Vec2; var lab: LabColor }

struct DetectedFace {
    var cells: [DetectedSticker?]   // 9, image orientation, row-major
    var origin: Vec2                // centre of cell (0,0)
    var colStep: Vec2
    var rowStep: Vec2
    var quad: [Vec2]? = nil         // exact outline when found from the cube outline
    var visibleCount: Int { cells.compactMap { $0 }.count }
    var area: Double { abs(colStep.cross(rowStep)) * 9 }
    func point(row: Double, col: Double) -> Vec2 { origin + colStep * col + rowStep * row }

    func contains(_ p: Vec2) -> Bool {
        let cr = colStep.cross(rowStep)
        guard abs(cr) > 1e-9 else { return false }
        let d = p - origin
        let u = d.cross(rowStep) / cr, v = colStep.cross(d) / cr
        return u > -0.5 && u < 2.5 && v > -0.5 && v < 2.5
    }
}

/// One possible way of splitting what the camera sees into cube faces.
struct Interpretation {
    enum Kind: Int { case single, cornerA, cornerB, pieces }
    var kind: Kind
    var faces: [DetectedFace]
}

struct FrameDetection {
    var interpretations: [Interpretation]   // most likely first; the move tracker picks the one that fits best
    var faces: [DetectedFace] { interpretations.first?.faces ?? [] }
    var tileCenters: [Vec2]     // every square-shaped colour patch found (debug overlay)
    var width: Int              // size of the processed (downsampled) image
    var height: Int
}

/// A connected patch of similar colour.
private struct Region {
    var area = 0.0, sx = 0.0, sy = 0.0, sxx = 0.0, syy = 0.0, sxy = 0.0, sr = 0.0, sg = 0.0, sb = 0.0
    var minX = Int.max, maxX = Int.min, minY = Int.max, maxY = Int.min
    var hx = 0.0, hy = 0.0, satSum = 0.0   // running hue (unit-vector sum) and saturation
    var cls: UInt8 = 0                     // 1 = coloured, 2 = white

    var center: Vec2 { Vec2(x: sx / area + 0.5, y: sy / area + 0.5) }
    var lab: LabColor { LabColor(red: sr / area, green: sg / area, blue: sb / area) }

    /// Normalised covariance if the region looks like a filled (perspective) parallelogram.
    func parallelogramShape(w: Int, h: Int) -> (xx: Double, xy: Double, yy: Double)? {
        guard minX > 0, minY > 0, maxX < w - 1, maxY < h - 1 else { return nil }
        let mx = sx / area, my = sy / area
        let cxx = sxx / area - mx * mx + 1.0 / 12, cyy = syy / area - my * my + 1.0 / 12, cxy = sxy / area - mx * my
        let det = cxx * cyy - cxy * cxy
        guard det > 0 else { return nil }
        let sd = det.squareRoot()
        let fill = area / (12 * sd)                     // ≈1 for any (perspective) parallelogram
        guard fill > 0.72, fill < 1.2 else { return nil }
        let tr = cxx + cyy, disc = ((cxx - cyy) * (cxx - cyy) / 4 + cxy * cxy).squareRoot()
        let l1 = tr / 2 + disc, l2 = tr / 2 - disc
        guard l2 > 0, l1 / l2 < 9 else { return nil }   // not too elongated (rejects glare/bevel strips)
        guard area / Double((maxX - minX + 1) * (maxY - minY + 1)) > 0.3 else { return nil }
        return (cxx / sd, cxy / sd, cyy / sd)
    }
}

private struct Blob {
    var center: Vec2
    var area: Double
    var shape: (xx: Double, xy: Double, yy: Double)   // covariance normalised to det = 1
    var lab: LabColor
    func shapeDistance(_ s: (xx: Double, xy: Double, yy: Double)) -> Double {
        let a = shape.xx - s.xx, b = shape.xy - s.xy, c = shape.yy - s.yy
        return (a * a + 2 * b * b + c * c).squareRoot()
    }
}

private struct LatticeFit {
    var cells: [Int: Int]   // cell index -> blob index
    var errorSum: Double
    var origin: Vec2
    var a: Vec2
    var b: Vec2
}

/// Finds the squares of a cube face and groups them into 3x3 faces.
/// Works for cubes with black plastic between stickers and for stickerless cubes
/// (squares are split along the slightly darker grooves, solved faces are found as one big square patch).
final class StickerDetector {
    var targetWidth = 320
    var minStickersPerFace = 5
    var grooveDarkness: Int32 = 84   // a pixel darker than 84% of its neighbourhood is treated as a gap/groove

    private var rgb: [UInt8] = []
    private var value: [Int32] = []
    private var integral: [Int32] = []
    private var mask: [Bool] = []
    private var colourMask: [Bool] = []
    private var labels: [Int32] = []
    private var hue: [Int16] = []    // 0..359
    private var sat: [UInt8] = []    // 0..100
    private var cls: [UInt8] = []    // 0 = background, 1 = coloured, 2 = white
    private var stack: [Int] = []
    private var cubeMask: [Bool] = []
    private var closedMask: [Bool] = []
    private var compLabels: [Int32] = []
    private var outlineDebugPoints: [Vec2] = []
    private var lastW = 0, lastH = 0

    private static let cosTable = (0..<360).map { cos(Double($0) * .pi / 180) }
    private static let sinTable = (0..<360).map { sin(Double($0) * .pi / 180) }
    private static let hueTolerance = cos(15.0 * .pi / 180)   // max hue difference from the region's average
    private static let satTolerance = 25.0

    func detect(bgra base: UnsafePointer<UInt8>, width: Int, height: Int, bytesPerRow: Int) -> FrameDetection {
        let step = max(1, width / targetWidth)
        let w = width / step, h = height / step, n = w * h
        lastW = w; lastH = h
        if mask.count != n {
            rgb = [UInt8](repeating: 0, count: n * 3)
            hue = [Int16](repeating: 0, count: n)
            sat = [UInt8](repeating: 0, count: n)
            cls = [UInt8](repeating: 0, count: n)
            value = [Int32](repeating: 0, count: n)
            mask = [Bool](repeating: false, count: n)
            labels = [Int32](repeating: 0, count: n)
            integral = [Int32](repeating: 0, count: (w + 1) * (h + 1))
        }
        let half = step / 2
        for y in 0..<h {
            let r0 = base + (y * step) * bytesPerRow
            let r1 = base + (y * step + half) * bytesPerRow
            for x in 0..<w {
                let o0 = x * step * 4, o1 = (x * step + half) * 4
                let bl = (Int(r0[o0]) + Int(r0[o1]) + Int(r1[o0]) + Int(r1[o1])) >> 2
                let g = (Int(r0[o0 + 1]) + Int(r0[o1 + 1]) + Int(r1[o0 + 1]) + Int(r1[o1 + 1])) >> 2
                let r = (Int(r0[o0 + 2]) + Int(r0[o1 + 2]) + Int(r1[o0 + 2]) + Int(r1[o1 + 2])) >> 2
                let i = y * w + x
                rgb[3 * i] = UInt8(r); rgb[3 * i + 1] = UInt8(g); rgb[3 * i + 2] = UInt8(bl)
                let mx = max(r, g, bl), mn = min(r, g, bl), d = mx - mn
                value[i] = Int32(mx)
                var hh = 0
                if d > 0 {
                    if mx == r { hh = 60 * (g - bl) / d } else if mx == g { hh = 60 * (bl - r) / d + 120 } else { hh = 60 * (r - g) / d + 240 }
                    if hh < 0 { hh += 360 }
                }
                hue[i] = Int16(hh % 360)
                sat[i] = UInt8(mx > 0 ? d * 100 / mx : 0)
                if mx > 56 && d * 100 > 40 * mx { cls[i] = 1 }          // coloured
                else if mx > 102 && d * 100 < 22 * mx { cls[i] = 2 }    // white
                else { cls[i] = 0 }
                mask[i] = cls[i] != 0
            }
        }

        // Main method: find the whole cube outline and split it into its visible faces.
        let outline = silhouetteInterpretations(w: w, h: h)
        if !outline.isEmpty {
            return FrameDetection(interpretations: outline, tileCenters: outlineDebugPoints, width: w, height: h)
        }

        // Fallback: find individual pieces and fit a grid to them.
        // Remove pixels that are clearly darker than their surroundings (black gaps or stickerless grooves).
        colourMask = mask
        let w1 = w + 1
        for y in 0..<h {
            var rowSum: Int32 = 0
            for x in 0..<w {
                rowSum += value[y * w + x]
                integral[(y + 1) * w1 + x + 1] = integral[y * w1 + x + 1] + rowSum
            }
        }
        let rad = max(2, w / 90)
        for y in 0..<h {
            let y0 = max(0, y - rad), y1 = min(h, y + rad + 1)
            for x in 0..<w where mask[y * w + x] {
                let x0 = max(0, x - rad), x1 = min(w, x + rad + 1)
                let sum = integral[y1 * w1 + x1] - integral[y0 * w1 + x1] - integral[y1 * w1 + x0] + integral[y0 * w1 + x0]
                let count = Int32((y1 - y0) * (x1 - x0))
                if value[y * w + x] * count * 100 < sum * grooveDarkness { mask[y * w + x] = false }
            }
        }

        let regions = labelRegions(w: w, h: h)
        let minTile = Double(max(20, n / 4000)), maxTile = Double(n / 12), minFace = Double(n / 150)
        var tiles: [Blob] = []
        var faceRegions: [Int] = []
        for idx in 1..<regions.count {
            let r = regions[idx]
            guard r.area >= minTile, let shape = r.parallelogramShape(w: w, h: h) else { continue }
            if r.area <= maxTile { tiles.append(Blob(center: r.center, area: r.area, shape: shape, lab: r.lab)) }
            if r.area >= minFace { faceRegions.append(idx) }
        }

        var faces = fitFaces(tiles)
        for fi in faces.indices { fillMissingCells(&faces[fi], regions: regions, w: w, h: h) }

        // A patch must be several pieces big to count as a whole solved face; otherwise a single
        // large piece (seen up close) would be mistaken for a solved face.
        let sortedTileAreas = tiles.map(\.area).sorted()
        let minUniform = sortedTileAreas.count >= 3 ? 4 * sortedTileAreas[sortedTileAreas.count / 2] : 0

        // A solved face of a stickerless cube can be one big single-colour square patch.
        for idx in faceRegions.sorted(by: { regions[$0].area > regions[$1].area }) where faces.count < 3 {
            guard regions[idx].area >= minUniform else { continue }
            if faces.contains(where: { $0.contains(regions[idx].center) }) { continue }
            if let face = uniformFace(label: Int32(idx), region: regions[idx], w: w) { faces.append(face) }
        }
        // If grooves only partly split a solved face, retry without groove removal.
        if faces.isEmpty {
            mask = colourMask
            let whole = labelRegions(w: w, h: h)
            for idx in 1..<whole.count where faces.count < 3 {
                let r = whole[idx]
                guard r.area >= max(minFace, minUniform), r.parallelogramShape(w: w, h: h) != nil else { continue }
                if let face = uniformFace(label: Int32(idx), region: r, w: w) { faces.append(face) }
            }
        }
        faces.sort { $0.visibleCount > $1.visibleCount }
        let interpretations: [Interpretation] = faces.isEmpty ? [] : [Interpretation(kind: .pieces, faces: faces)]
        return FrameDetection(interpretations: interpretations, tileCenters: tiles.map(\.center), width: w, height: h)
    }

    // MARK: regions

    private struct Gate { var cls: UInt8; var hx: Double; var hy: Double; var norm: Double; var meanSat: Double }

    private func labelRegions(w: Int, h: Int) -> [Region] {
        let n = w * h
        for i in 0..<n { labels[i] = 0 }
        var regions = [Region()]   // index 0 = background
        // Only start from pixels inside a uniform patch, so a blurry edge pixel can't set the region's colour.
        for start in 0..<n where mask[start] && labels[start] == 0 && isCore(start, w: w, h: h) {
            let label = Int32(regions.count)
            labels[start] = label
            stack.removeAll(keepingCapacity: true)
            stack.append(start)
            var r = Region()
            r.cls = cls[start]
            while let i = stack.popLast() {
                let x = i % w, y = i / w, fx = Double(x), fy = Double(y)
                r.area += 1; r.sx += fx; r.sy += fy; r.sxx += fx * fx; r.syy += fy * fy; r.sxy += fx * fy
                r.sr += Double(rgb[3 * i]); r.sg += Double(rgb[3 * i + 1]); r.sb += Double(rgb[3 * i + 2])
                r.minX = min(r.minX, x); r.maxX = max(r.maxX, x); r.minY = min(r.minY, y); r.maxY = max(r.maxY, y)
                let hv = Int(hue[i])
                r.hx += Self.cosTable[hv]; r.hy += Self.sinTable[hv]; r.satSum += Double(sat[i])
                let gate = Gate(cls: r.cls, hx: r.hx, hy: r.hy,
                                norm: (r.hx * r.hx + r.hy * r.hy).squareRoot(), meanSat: r.satSum / r.area)
                if x > 0 { visit(i - 1, from: i, label: label, gate) }
                if x < w - 1 { visit(i + 1, from: i, label: label, gate) }
                if y > 0 { visit(i - w, from: i, label: label, gate) }
                if y < h - 1 { visit(i + w, from: i, label: label, gate) }
            }
            regions.append(r)
        }
        return regions
    }

    private func rgbDistance(_ i: Int, _ j: Int) -> Int {
        abs(Int(rgb[3 * i]) - Int(rgb[3 * j])) + abs(Int(rgb[3 * i + 1]) - Int(rgb[3 * j + 1]))
            + abs(Int(rgb[3 * i + 2]) - Int(rgb[3 * j + 2]))
    }

    private func isCore(_ i: Int, w: Int, h: Int) -> Bool {
        let x = i % w, y = i / w
        guard x > 0, y > 0, x < w - 1, y < h - 1 else { return false }
        func similar(_ j: Int) -> Bool { mask[j] && cls[j] == cls[i] && rgbDistance(i, j) < 30 }
        return similar(i - 1) && similar(i + 1) && similar(i - w) && similar(i + w)
    }

    private func visit(_ j: Int, from i: Int, label: Int32, _ g: Gate) {
        guard mask[j], labels[j] == 0, cls[j] == g.cls, rgbDistance(i, j) < 60 else { return }
        if g.cls == 1 {
            // Compare with the region's average, not just the neighbour, so colours can't drift
            // gradually (yellow -> orange -> red, or orange -> skin).
            let hj = Int(hue[j])
            guard Self.cosTable[hj] * g.hx + Self.sinTable[hj] * g.hy >= Self.hueTolerance * g.norm,
                  abs(Double(sat[j]) - g.meanSat) < Self.satTolerance else { return }
        }
        labels[j] = label
        stack.append(j)
    }

    /// Average colour of each cell of the centred guide square (manual calibration fallback).
    func sampleGuide(fraction f: Double) -> [LabColor] {
        let w = lastW, h = lastH
        guard w > 0, h > 0, rgb.count >= w * h * 3 else { return [] }
        let side = f * Double(w)
        let ox = (Double(w) - side) / 2, oy = (Double(h) - side) / 2
        let rad = side / 10
        var out: [LabColor] = []
        for row in 0..<3 { for col in 0..<3 {
            let cx = ox + (Double(col) + 0.5) * side / 3, cy = oy + (Double(row) + 0.5) * side / 3
            var sr = 0.0, sg = 0.0, sb = 0.0, k = 0.0
            for y in max(0, Int(cy - rad))...min(h - 1, Int(cy + rad)) {
                for x in max(0, Int(cx - rad))...min(w - 1, Int(cx + rad)) {
                    let i = y * w + x
                    sr += Double(rgb[3 * i]); sg += Double(rgb[3 * i + 1]); sb += Double(rgb[3 * i + 2])
                    k += 1
                }
            }
            if k > 0 { out.append(LabColor(red: sr / k, green: sg / k, blue: sb / k)) }
        } }
        return out
    }

    /// After the grid is known, read squares that weren't found on their own
    /// (e.g. neighbouring squares of the same colour that merged into one patch).
    private func fillMissingCells(_ face: inout DetectedFace, regions: [Region], w: Int, h: Int) {
        let cr = abs(face.colStep.cross(face.rowStep))
        let rad = 0.22 * min(face.colStep.length, face.rowStep.length)
        guard cr > 0, rad >= 1 else { return }
        let ri = Int(rad.rounded(.up))
        func labelAt(_ p: Vec2) -> Int32 {
            let x = Int(p.x), y = Int(p.y)
            return x >= 0 && y >= 0 && x < w && y < h ? labels[y * w + x] : 0
        }
        var cellsPerLabel: [Int32: Int] = [:]
        for i in 0..<9 { if let s = face.cells[i] { cellsPerLabel[labelAt(s.center), default: 0] += 1 } }
        for i in 0..<9 where face.cells[i] == nil {
            let c = face.point(row: Double(i / 3), col: Double(i % 3))
            let cx = Int(c.x), cy = Int(c.y)
            guard cx >= 0, cy >= 0, cx < w, cy < h else { continue }
            let label = labels[cy * w + cx]
            // Must be a colour patch no bigger than a face (a hand is much bigger).
            guard label > 0, regions[Int(label)].area < 10 * cr else { continue }
            // A patch spanning k cells must be about k cells big; otherwise it's one piece read twice.
            let used = cellsPerLabel[label, default: 0]
            guard regions[Int(label)].area >= 0.7 * cr * Double(used + 1) else { continue }
            var total = 0, inside = 0
            var sr = 0.0, sg = 0.0, sb = 0.0
            for y in max(0, cy - ri)...min(h - 1, cy + ri) {
                for x in max(0, cx - ri)...min(w - 1, cx + ri) {
                    let dx = Double(x) + 0.5 - c.x, dy = Double(y) + 0.5 - c.y
                    guard dx * dx + dy * dy <= rad * rad else { continue }
                    total += 1
                    let j = y * w + x
                    guard labels[j] == label else { continue }
                    inside += 1
                    sr += Double(rgb[3 * j]); sg += Double(rgb[3 * j + 1]); sb += Double(rgb[3 * j + 2])
                }
            }
            guard total > 0, Double(inside) >= 0.7 * Double(total) else { continue }
            let k = Double(inside)
            face.cells[i] = DetectedSticker(center: c, lab: LabColor(red: sr / k, green: sg / k, blue: sb / k))
            cellsPerLabel[label, default: 0] += 1
        }
    }

    /// Treats a large single-colour region shaped like a (perspective) square as a whole solved face.
    private func uniformFace(label: Int32, region r: Region, w: Int) -> DetectedFace? {
        var pts: [Vec2] = []
        for y in r.minY...r.maxY {
            var left = -1, right = -1
            for x in r.minX...r.maxX where labels[y * w + x] == label {
                if left < 0 { left = x }
                right = x
            }
            if left >= 0 {
                pts.append(Vec2(x: Double(left), y: Double(y) + 0.5))
                pts.append(Vec2(x: Double(right + 1), y: Double(y) + 0.5))
            }
        }
        var hull = convexHull(pts)
        guard hull.count >= 4 else { return nil }
        while hull.count > 4 {   // drop the corner whose removal loses the least area
            var best = 0, bestArea = Double.infinity
            for i in hull.indices {
                let p = hull[(i + hull.count - 1) % hull.count], q = hull[i], s = hull[(i + 1) % hull.count]
                let a = abs((q - p).cross(s - p))
                if a < bestArea { bestArea = a; best = i }
            }
            hull.remove(at: best)
        }
        var q = hull
        if (q[1] - q[0]).cross(q[3] - q[0]) < 0 { q = [q[0], q[3], q[2], q[1]] }
        let quadArea = 0.5 * abs((q[2] - q[0]).cross(q[3] - q[1]))
        // Glare spots and the pits around the centre piece leave small holes, so allow some missing area.
        guard quadArea > 0, r.area / quadArea > 0.75, r.area / quadArea < 1.15 else { return nil }
        for i in 0..<4 {
            let u = q[(i + 3) % 4] - q[i], v = q[(i + 1) % 4] - q[i]
            if abs(u.cross(v)) / (u.length * v.length) < 0.45 { return nil }   // corner angle too sharp
        }
        func at(_ row: Int, _ col: Int) -> Vec2 {
            let u = (Double(col) + 0.5) / 3, v = (Double(row) + 0.5) / 3
            return q[0] * ((1 - u) * (1 - v)) + q[1] * (u * (1 - v)) + q[2] * (u * v) + q[3] * ((1 - u) * v)
        }
        let lab = r.lab
        var cells: [DetectedSticker?] = []
        for row in 0..<3 { for col in 0..<3 { cells.append(DetectedSticker(center: at(row, col), lab: lab)) } }
        return DetectedFace(cells: cells, origin: at(0, 0),
                            colStep: (at(0, 2) - at(0, 0)) * 0.5, rowStep: (at(2, 0) - at(0, 0)) * 0.5)
    }

    // MARK: whole-cube outline

    /// Finds the cube's outline (all colour/white pixels, with grooves closed up), then splits it into
    /// the 1–3 visible faces and reads each face as a 3x3 grid. Doesn't depend on pieces being separated,
    /// so same-coloured neighbouring pieces on a stickerless cube are still read correctly.
    private func silhouetteInterpretations(w: Int, h: Int) -> [Interpretation] {
        let n = w * h
        outlineDebugPoints = []
        if cubeMask.count != n {
            cubeMask = [Bool](repeating: false, count: n)
            closedMask = cubeMask
            compLabels = [Int32](repeating: 0, count: n)
        }
        // Cube pixels: bright whites (the grey background isn't), and strongly saturated colours.
        // Red/orange/yellow need extra saturation (or brightness) so skin – even shaded skin – is left out.
        for i in 0..<n {
            switch cls[i] {
            case 2: cubeMask[i] = value[i] >= 150
            case 1:
                let hv = hue[i], s = sat[i]
                let warm = hv <= 40 || hv >= 340
                cubeMask[i] = warm ? (s >= 75 && (s >= 90 || value[i] >= 160)) : s >= 50
            default: cubeMask[i] = false
            }
        }

        // Morphological closing (dilate then erode) fills grooves, pits and small glare holes.
        let r = max(2, w / 60)
        boxSums(cubeMask, w: w, h: h)
        for y in 0..<h { for x in 0..<w { closedMask[y * w + x] = boxSum(x, y, r, w, h).sum > 0 } }
        boxSums(closedMask, w: w, h: h)
        for y in 0..<h { for x in 0..<w {
            let b = boxSum(x, y, r, w, h)
            closedMask[y * w + x] = b.sum == b.count
        } }

        // Largest blob that doesn't touch the image border (the laptop/table edges usually do).
        for i in 0..<n { compLabels[i] = 0 }
        var label: Int32 = 0
        var best: (label: Int32, area: Int, minX: Int, maxX: Int, minY: Int, maxY: Int)?
        for start in 0..<n where closedMask[start] && compLabels[start] == 0 {
            label += 1
            compLabels[start] = label
            stack.removeAll(keepingCapacity: true)
            stack.append(start)
            var area = 0, minX = w, maxX = 0, minY = h, maxY = 0
            func push(_ j: Int) {
                if closedMask[j] && compLabels[j] == 0 { compLabels[j] = label; stack.append(j) }
            }
            while let i = stack.popLast() {
                let x = i % w, y = i / w
                area += 1
                minX = min(minX, x); maxX = max(maxX, x); minY = min(minY, y); maxY = max(maxY, y)
                if x > 0 { push(i - 1) }
                if x < w - 1 { push(i + 1) }
                if y > 0 { push(i - w) }
                if y < h - 1 { push(i + w) }
            }
            guard minX > 0, minY > 0, maxX < w - 1, maxY < h - 1, area >= n / 60 else { continue }
            if best == nil || area > best!.area { best = (label, area, minX, maxX, minY, maxY) }
        }
        guard let blob = best else { return [] }

        // Ignore thin bits sticking out (fingertips, a strip of table): rows/columns of the blob much
        // narrower than the cube itself don't contribute to the outline.
        var rowWidth = [Int](repeating: 0, count: h), colHeight = [Int](repeating: 0, count: w)
        for y in blob.minY...blob.maxY {
            for x in blob.minX...blob.maxX where compLabels[y * w + x] == blob.label { rowWidth[y] += 1; colHeight[x] += 1 }
        }
        let maxRow = rowWidth.max() ?? 0, maxCol = colHeight.max() ?? 0
        var pts: [Vec2] = []
        for y in blob.minY...blob.maxY where Double(rowWidth[y]) >= 0.3 * Double(maxRow) {
            var left = -1, right = -1
            for x in blob.minX...blob.maxX
            where compLabels[y * w + x] == blob.label && Double(colHeight[x]) >= 0.3 * Double(maxCol) {
                if left < 0 { left = x }
                right = x
            }
            if left >= 0 {
                pts.append(Vec2(x: Double(left), y: Double(y) + 0.5))
                pts.append(Vec2(x: Double(right + 1), y: Double(y) + 0.5))
            }
        }
        let hull = convexHull(pts)
        guard hull.count >= 4 else { return [] }
        let hullArea = polygonArea(hull)
        // A hand merged into the blob makes it very non-convex.
        guard hullArea > 0, Double(blob.area) / hullArea > 0.7 else { return [] }

        let quad = reducePolygon(hull, to: 4)
        outlineDebugPoints = reducePolygon(hull, to: 6)
        let singleFaces = [quadFace(quad, w: w, h: h)].compactMap { $0 }
        let single = singleFaces.isEmpty ? [] : [Interpretation(kind: .single, faces: singleFaces)]
        guard hull.count >= 6 else { return single }

        // Seen at a corner the outline is a hexagon: each visible face is a parallelogram made of three
        // neighbouring outline corners plus the inner corner C where the faces meet. There are two ways
        // to pick the corners; the right one has real cube edges (strong colour/shading change) along C's spokes.
        let hex = reducePolygon(hull, to: 6)
        var options: [(faces: [[Vec2]], score: Double, consistency: Double)] = []
        for p in 0..<2 {
            let outer = [p, p + 2, p + 4]
            let est = outer.map { i in hex[(i + 5) % 6] + hex[(i + 1) % 6] - hex[i] }
            var bi = 0, bj = 1, bd = Double.infinity
            for a in 0..<3 { for b in (a + 1)..<3 {
                let d = (est[a] - est[b]).length
                if d < bd { bd = d; bi = a; bj = b }
            } }
            let c = (est[bi] + est[bj]) * 0.5
            let score = outer.map { edgeStrength(c, hex[($0 + 1) % 6], w: w, h: h) }.reduce(0, +) / 3
            options.append((outer.map { i in [hex[(i + 5) % 6], hex[i], hex[(i + 1) % 6], c] }, score, bd / hullArea.squareRoot()))
        }
        // Offer every plausible split; the move tracker keeps whichever one fits a possible cube state best.
        var corners: [Interpretation] = []
        for (p, option) in options.enumerated() where option.consistency < 0.25 {
            let faces = option.faces.filter { polygonArea($0) >= 0.06 * hullArea }
                .compactMap { quadFace($0, w: w, h: h) }
                .sorted { $0.visibleCount * 1000 + Int($0.area) > $1.visibleCount * 1000 + Int($1.area) }
            if !faces.isEmpty { corners.append(Interpretation(kind: p == 0 ? .cornerA : .cornerB, faces: faces)) }
        }
        // Guess which one to show first: a clear corner split, otherwise one face seen head-on.
        let bestOption = options[0].score >= options[1].score ? 0 : 1
        let chosen = options[bestOption], other = options[1 - bestOption]
        let dominant = (chosen.faces.map(polygonArea).max() ?? 0) / hullArea
        let cornerFirst = chosen.consistency < 0.1 && chosen.score >= 80 && chosen.score >= 1.5 * other.score && dominant >= 0.55
        let preferredCorner: Interpretation.Kind = bestOption == 0 ? .cornerA : .cornerB
        corners.sort { ($0.kind == preferredCorner ? 0 : 1) < ($1.kind == preferredCorner ? 0 : 1) }
        return cornerFirst ? corners + single : single + corners
    }

    /// Reads a face given its 4 outline corners (in order around the face).
    private func quadFace(_ corners: [Vec2], w: Int, h: Int) -> DetectedFace? {
        guard corners.count == 4 else { return nil }
        var q = corners
        if (q[1] - q[0]).cross(q[3] - q[0]) < 0 { q = [q[0], q[3], q[2], q[1]] }   // never mirrored
        func at(_ row: Double, _ col: Double) -> Vec2 {
            let u = (col + 0.5) / 3, v = (row + 0.5) / 3
            return q[0] * ((1 - u) * (1 - v)) + q[1] * (u * (1 - v)) + q[2] * (u * v) + q[3] * ((1 - u) * v)
        }
        let cellW = min((q[1] - q[0]).length, (q[2] - q[3]).length) / 3
        let cellH = min((q[3] - q[0]).length, (q[2] - q[1]).length) / 3
        guard min(cellW, cellH) >= 3 else { return nil }
        let rad = max(1.0, 0.22 * min(cellW, cellH))
        var cells: [DetectedSticker?] = []
        for row in 0..<3 { for col in 0..<3 { cells.append(sampleCell(at(Double(row), Double(col)), rad, w: w, h: h)) } }
        let colStep = (at(1, 2) - at(1, 0)) * 0.5, rowStep = (at(2, 1) - at(0, 1)) * 0.5
        return DetectedFace(cells: cells, origin: at(1, 1) - colStep - rowStep, colStep: colStep, rowStep: rowStep, quad: q)
    }

    /// Average colour around a cell centre, using only the dominant class (coloured or white) so glare
    /// doesn't wash out a coloured piece. Fingers/background over the cell make it "not visible".
    private func sampleCell(_ c: Vec2, _ rad: Double, w: Int, h: Int) -> DetectedSticker? {
        let ri = Int(rad.rounded(.up)), cx = Int(c.x), cy = Int(c.y)
        guard cx >= 0, cy >= 0, cx < w, cy < h else { return nil }
        var total = 0, skin = 0
        var count = [0, 0, 0]
        var sums = [[0.0, 0.0, 0.0], [0.0, 0.0, 0.0], [0.0, 0.0, 0.0]]
        for y in max(0, cy - ri)...min(h - 1, cy + ri) {
            for x in max(0, cx - ri)...min(w - 1, cx + ri) {
                let dx = Double(x) + 0.5 - c.x, dy = Double(y) + 0.5 - c.y
                guard dx * dx + dy * dy <= rad * rad else { continue }
                total += 1
                let j = y * w + x, k = Int(cls[j])
                // Skin: red-orange hue but far less saturated than red/orange pieces (which are 80–100%).
                let hv = hue[j], s = sat[j]
                if (hv <= 45 || hv >= 340) && s >= 18 && s < 72 && value[j] > 50 { skin += 1; continue }
                guard k > 0 else { continue }
                count[k] += 1
                sums[k][0] += Double(rgb[3 * j]); sums[k][1] += Double(rgb[3 * j + 1]); sums[k][2] += Double(rgb[3 * j + 2])
            }
        }
        // A finger over the cell: treat it as hidden rather than guessing a colour.
        guard total > 0, Double(skin) < 0.25 * Double(total) else { return nil }
        let k = count[1] >= count[2] ? 1 : 2
        guard count[k] >= 3, Double(count[k]) >= 0.4 * Double(total) else { return nil }
        let m = Double(count[k])
        return DetectedSticker(center: c, lab: LabColor(red: sums[k][0] / m, green: sums[k][1] / m, blue: sums[k][2] / m))
    }

    private func edgeStrength(_ a: Vec2, _ b: Vec2, w: Int, h: Int) -> Double {
        let d = b - a, len = d.length
        guard len > 1 else { return 0 }
        let nrm = Vec2(x: -d.y / len * 3, y: d.x / len * 3)
        func index(_ p: Vec2) -> Int? {
            let x = Int(p.x), y = Int(p.y)
            return x >= 0 && y >= 0 && x < w && y < h ? y * w + x : nil
        }
        var total = 0.0, cnt = 0.0, t = 0.15
        while t <= 0.86 {
            let p = a + d * t
            if let i = index(p + nrm), let j = index(p - nrm) { total += Double(rgbDistance(i, j)); cnt += 1 }
            t += 0.1
        }
        return cnt > 0 ? total / cnt : 0
    }

    private func boxSums(_ src: [Bool], w: Int, h: Int) {
        let w1 = w + 1
        for y in 0..<h {
            var rowSum: Int32 = 0
            for x in 0..<w {
                if src[y * w + x] { rowSum += 1 }
                integral[(y + 1) * w1 + x + 1] = integral[y * w1 + x + 1] + rowSum
            }
        }
    }

    private func boxSum(_ x: Int, _ y: Int, _ r: Int, _ w: Int, _ h: Int) -> (sum: Int32, count: Int32) {
        let x0 = max(0, x - r), x1 = min(w, x + r + 1), y0 = max(0, y - r), y1 = min(h, y + r + 1), w1 = w + 1
        let s = integral[y1 * w1 + x1] - integral[y0 * w1 + x1] - integral[y1 * w1 + x0] + integral[y0 * w1 + x0]
        return (s, Int32((x1 - x0) * (y1 - y0)))
    }

    private func polygonArea(_ p: [Vec2]) -> Double {
        guard p.count >= 3 else { return 0 }
        var a = 0.0
        for i in p.indices { a += p[i].cross(p[(i + 1) % p.count]) }
        return abs(a) / 2
    }

    /// Repeatedly drops the corner whose removal loses the least area.
    private func reducePolygon(_ poly: [Vec2], to k: Int) -> [Vec2] {
        var hull = poly
        while hull.count > k {
            var best = 0, bestArea = Double.infinity
            for i in hull.indices {
                let p = hull[(i + hull.count - 1) % hull.count], q = hull[i], s = hull[(i + 1) % hull.count]
                let a = abs((q - p).cross(s - p))
                if a < bestArea { bestArea = a; best = i }
            }
            hull.remove(at: best)
        }
        return hull
    }

    private func convexHull(_ points: [Vec2]) -> [Vec2] {
        let s = points.sorted { $0.x < $1.x || ($0.x == $1.x && $0.y < $1.y) }
        guard s.count >= 3 else { return s }
        func half(_ pts: [Vec2]) -> [Vec2] {
            var out: [Vec2] = []
            for p in pts {
                while out.count >= 2 && (out[out.count - 1] - out[out.count - 2]).cross(p - out[out.count - 2]) <= 0 {
                    out.removeLast()
                }
                out.append(p)
            }
            return out
        }
        return Array(half(s).dropLast()) + Array(half(s.reversed()).dropLast())
    }

    // MARK: 3x3 lattice fitting

    private func fitFaces(_ blobs: [Blob]) -> [DetectedFace] {
        var available = [Bool](repeating: true, count: blobs.count)
        var faces: [DetectedFace] = []
        for _ in 0..<3 {
            guard let fit = bestLattice(blobs, available), fit.cells.count >= minStickersPerFace else { break }
            for b in fit.cells.values { available[b] = false }
            faces.append(makeFace(fit, blobs))
        }
        return faces
    }

    private func bestLattice(_ blobs: [Blob], _ available: [Bool]) -> LatticeFit? {
        let ids = blobs.indices.filter { available[$0] }
        guard ids.count >= minStickersPerFace else { return nil }
        var best: LatticeFit?
        for i in ids {
            let bi = blobs[i], scale = bi.area.squareRoot()
            let nbrs = ids.filter { j in
                guard j != i else { return false }
                let d = (blobs[j].center - bi.center).length, ratio = blobs[j].area / bi.area
                return d > 0.7 * scale && d < 3.0 * scale && ratio > 0.4 && ratio < 2.5 && bi.shapeDistance(blobs[j].shape) < 0.7
            }
            guard nbrs.count >= 2 else { continue }
            for jj in 0..<(nbrs.count - 1) {
                for kk in (jj + 1)..<nbrs.count {
                    var a = blobs[nbrs[jj]].center - bi.center
                    var b = blobs[nbrs[kk]].center - bi.center
                    var cr = a.cross(b)
                    if abs(cr) < 0.35 * a.length * b.length { continue }
                    if cr < 0 { swap(&a, &b); cr = -cr }    // a = columns, b = rows, not mirrored
                    // A sticker is a shrunken copy of the lattice cell spanned by a and b.
                    let pred = ((a.x * a.x + b.x * b.x) / cr, (a.x * a.y + b.x * b.y) / cr, (a.y * a.y + b.y * b.y) / cr)
                    if bi.shapeDistance(pred) > 0.55 { continue }
                    let rho2 = cr / bi.area   // stickerless pieces nearly fill their cell
                    if rho2 < 0.8 || rho2 > 3.0 { continue }
                    if let fit = collect(blobs, ids, anchor: i, a: a, b: b, cross: cr), isBetter(fit, than: best) { best = fit }
                }
            }
        }
        return best
    }

    private func collect(_ blobs: [Blob], _ ids: [Int], anchor i: Int, a: Vec2, b: Vec2, cross cr: Double) -> LatticeFit? {
        let bi = blobs[i]
        var grid: [Int: (blob: Int, err: Double)] = [:]
        for m in ids {
            let bm = blobs[m], ratio = bm.area / bi.area
            if ratio < 0.4 || ratio > 2.5 || bi.shapeDistance(bm.shape) > 0.8 { continue }
            // Every piece must roughly fill one grid cell; pieces of the wrong size mean the grid spacing is wrong.
            if bm.area > 1.25 * cr || bm.area < 0.3 * cr { continue }
            let d = bm.center - bi.center
            let u = d.cross(b) / cr, v = a.cross(d) / cr
            let ru = u.rounded(), rv = v.rounded()
            guard abs(ru) <= 2, abs(rv) <= 2 else { continue }
            let err = max(abs(u - ru), abs(v - rv))
            guard err < 0.28 else { continue }
            let key = Int(ru + 2) * 5 + Int(rv + 2)
            if let e = grid[key], e.err <= err { continue }
            grid[key] = (m, err)
        }
        var best: LatticeFit?
        for u0 in -2...0 { for v0 in -2...0 {
            var cells: [Int: Int] = [:], errSum = 0.0
            var us = Set<Int>(), vs = Set<Int>()
            for (key, e) in grid {
                let u = key / 5 - 2, v = key % 5 - 2
                guard u >= u0, u <= u0 + 2, v >= v0, v <= v0 + 2 else { continue }
                cells[(v - v0) * 3 + (u - u0)] = e.blob
                errSum += e.err; us.insert(u); vs.insert(v)
            }
            // The visible stickers must span the full 3x3 so we know exactly which cell is which.
            guard us.contains(u0), us.contains(u0 + 2), vs.contains(v0), vs.contains(v0 + 2) else { continue }
            let fit = LatticeFit(cells: cells, errorSum: errSum,
                                 origin: bi.center + a * Double(u0) + b * Double(v0), a: a, b: b)
            if isBetter(fit, than: best) { best = fit }
        } }
        return best
    }

    private func isBetter(_ f: LatticeFit, than g: LatticeFit?) -> Bool {
        guard let g = g else { return true }
        return f.cells.count > g.cells.count || (f.cells.count == g.cells.count && f.errorSum < g.errorSum)
    }

    /// Least-squares refit of origin/steps over all stickers of the face.
    private func makeFace(_ fit: LatticeFit, _ blobs: [Blob]) -> DetectedFace {
        var m = [[Double]](repeating: [0, 0, 0], count: 3)
        var rx = [0.0, 0.0, 0.0], ry = [0.0, 0.0, 0.0]
        var cells = [DetectedSticker?](repeating: nil, count: 9)
        for (cell, idx) in fit.cells {
            let blob = blobs[idx]
            let f = [1.0, Double(cell % 3), Double(cell / 3)]
            for p in 0..<3 {
                for q in 0..<3 { m[p][q] += f[p] * f[q] }
                rx[p] += f[p] * blob.center.x
                ry[p] += f[p] * blob.center.y
            }
            cells[cell] = DetectedSticker(center: blob.center, lab: blob.lab)
        }
        if let sx = solve3(m, rx), let sy = solve3(m, ry) {
            return DetectedFace(cells: cells, origin: Vec2(x: sx[0], y: sy[0]),
                                colStep: Vec2(x: sx[1], y: sy[1]), rowStep: Vec2(x: sx[2], y: sy[2]))
        }
        return DetectedFace(cells: cells, origin: fit.origin, colStep: fit.a, rowStep: fit.b)
    }

    private func solve3(_ m: [[Double]], _ r: [Double]) -> [Double]? {
        func det(_ a: [[Double]]) -> Double {
            a[0][0] * (a[1][1] * a[2][2] - a[1][2] * a[2][1])
          - a[0][1] * (a[1][0] * a[2][2] - a[1][2] * a[2][0])
          + a[0][2] * (a[1][0] * a[2][1] - a[1][1] * a[2][0])
        }
        let d = det(m)
        guard abs(d) > 1e-9 else { return nil }
        return (0..<3).map { col in
            var mc = m
            for row in 0..<3 { mc[row][col] = r[row] }
            return det(mc) / d
        }
    }
}
