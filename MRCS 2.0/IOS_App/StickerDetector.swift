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
    var visibleCount: Int { cells.compactMap { $0 }.count }
    func point(row: Double, col: Double) -> Vec2 { origin + colStep * col + rowStep * row }
}

struct FrameDetection {
    var faces: [DetectedFace]   // most stickers first
    var width: Int              // size of the processed (downsampled) image
    var height: Int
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

/// Finds stickers (bright/saturated blobs separated by black plastic) and groups them into 3x3 faces.
final class StickerDetector {
    var targetWidth = 240
    var minStickersPerFace = 5

    private var rgb: [UInt8] = []
    private var mask: [Bool] = []
    private var visited: [Bool] = []
    private var stack: [Int] = []

    func detect(bgra base: UnsafePointer<UInt8>, width: Int, height: Int, bytesPerRow: Int) -> FrameDetection {
        let step = max(1, width / targetWidth)
        let w = width / step, h = height / step, n = w * h
        if mask.count != n {
            rgb = [UInt8](repeating: 0, count: n * 3)
            mask = [Bool](repeating: false, count: n)
            visited = [Bool](repeating: false, count: n)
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
                let mx = max(r, g, bl), mn = min(r, g, bl)
                let v = Double(mx) / 255
                let s = mx > 0 ? Double(mx - mn) / Double(mx) : 0
                mask[i] = (v > 0.22 && s > 0.40) || (v > 0.40 && s < 0.22)   // coloured or white sticker
            }
        }
        return FrameDetection(faces: fitFaces(findBlobs(w: w, h: h)), width: w, height: h)
    }

    // MARK: blobs

    private func findBlobs(w: Int, h: Int) -> [Blob] {
        let n = w * h
        for i in 0..<n { visited[i] = false }
        let minArea = Double(max(20, n / 4000)), maxArea = Double(n / 25)
        var blobs: [Blob] = []
        for start in 0..<n where mask[start] && !visited[start] {
            visited[start] = true
            stack.removeAll(keepingCapacity: true)
            stack.append(start)
            var cnt = 0.0, sx = 0.0, sy = 0.0, sxx = 0.0, syy = 0.0, sxy = 0.0, sr = 0.0, sg = 0.0, sb = 0.0
            var minX = w, maxX = 0, minY = h, maxY = 0
            while let i = stack.popLast() {
                let x = i % w, y = i / w, fx = Double(x), fy = Double(y)
                cnt += 1; sx += fx; sy += fy; sxx += fx * fx; syy += fy * fy; sxy += fx * fy
                sr += Double(rgb[3 * i]); sg += Double(rgb[3 * i + 1]); sb += Double(rgb[3 * i + 2])
                minX = min(minX, x); maxX = max(maxX, x); minY = min(minY, y); maxY = max(maxY, y)
                if x > 0 { visit(i - 1, from: i) }
                if x < w - 1 { visit(i + 1, from: i) }
                if y > 0 { visit(i - w, from: i) }
                if y < h - 1 { visit(i + w, from: i) }
            }
            guard cnt >= minArea, cnt <= maxArea,
                  minX > 0, minY > 0, maxX < w - 1, maxY < h - 1 else { continue }
            let mx = sx / cnt, my = sy / cnt
            let cxx = sxx / cnt - mx * mx + 1.0 / 12, cyy = syy / cnt - my * my + 1.0 / 12, cxy = sxy / cnt - mx * my
            let det = cxx * cyy - cxy * cxy
            guard det > 0 else { continue }
            let sd = det.squareRoot()
            let fill = cnt / (12 * sd)                     // ≈1 for any (perspective) parallelogram
            guard fill > 0.72, fill < 1.2 else { continue }
            let tr = cxx + cyy, disc = ((cxx - cyy) * (cxx - cyy) / 4 + cxy * cxy).squareRoot()
            let l1 = tr / 2 + disc, l2 = tr / 2 - disc
            guard l2 > 0, l1 / l2 < 16 else { continue }   // not too elongated
            guard cnt / Double((maxX - minX + 1) * (maxY - minY + 1)) > 0.3 else { continue }
            blobs.append(Blob(center: Vec2(x: mx + 0.5, y: my + 0.5), area: cnt,
                              shape: (cxx / sd, cxy / sd, cyy / sd),
                              lab: LabColor(red: sr / cnt, green: sg / cnt, blue: sb / cnt)))
        }
        return blobs
    }

    private func visit(_ j: Int, from i: Int) {
        guard mask[j], !visited[j] else { return }
        let d = abs(Int(rgb[3 * i]) - Int(rgb[3 * j])) + abs(Int(rgb[3 * i + 1]) - Int(rgb[3 * j + 1]))
              + abs(Int(rgb[3 * i + 2]) - Int(rgb[3 * j + 2]))
        guard d < 60 else { return }   // don't merge a sticker into a touching finger
        visited[j] = true
        stack.append(j)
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
                    let rho2 = cr / bi.area
                    if rho2 < 1.0 || rho2 > 3.0 { continue }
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
