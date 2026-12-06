import SwiftUI
import AVFoundation

@main
struct CubeMimicApp: App {
    var body: some Scene { WindowGroup { ContentView() } }
}

extension CubeColor {
    var swiftUIColor: Color {
        switch self {
        case .white: return .white
        case .red: return .red
        case .blue: return Color(red: 0.12, green: 0.53, blue: 1)
        case .orange: return Color(red: 1, green: 0.43, blue: 0)
        case .green: return .green
        case .yellow: return .yellow
        }
    }
}

struct ContentView: View {
    @StateObject private var model = AppModel()

    var body: some View {
        ZStack {
            CameraPreview(session: model.camera.session).ignoresSafeArea()
            OverlayView(faces: model.overlayFaces, tilePoints: model.tilePoints, guideRect: model.guideRect,
                        imageAspect: model.imageAspect).ignoresSafeArea()
            VStack(spacing: 10) {
                BLEStatusView(ble: model.ble)
                Spacer()
                if let warning = model.warning {
                    Text(warning)
                        .font(.callout)
                        .foregroundStyle(.white)
                        .padding(8)
                        .background(Color.red.opacity(0.85), in: RoundedRectangle(cornerRadius: 8))
                }
                panel
            }
            .padding()
        }
        .onAppear { model.start() }
    }

    @ViewBuilder private var panel: some View {
        VStack(alignment: .leading, spacing: 8) {
            if model.mode == .calibrating {
                Text("Colour calibration").font(.headline)
                Text("Hold the SOLVED cube. The app asks for each side by name. Captured \(model.calibrationCount)/6.")
                    .font(.callout)
                Text(model.calibrationHint)
                    .font(.caption)
                    .foregroundStyle(.yellow)
                SwatchRow(swatches: model.swatches, captured: model.capturedFlags)
                HStack {
                    Button("Capture side") { model.captureSide() }
                        .buttonStyle(.borderedProminent)
                    Button("Skip (use default colours)") { model.useDefaultColors() }
                        .buttonStyle(.bordered)
                }
            } else {
                HStack(alignment: .top, spacing: 12) {
                    VStack(spacing: 2) {
                        CubeNetView(state: model.provisionalState ?? model.cubeState).frame(width: 144, height: 108)
                        if model.provisionalState != nil {
                            Text("Unconfirmed guess – not sent yet").font(.system(size: 9)).foregroundStyle(.orange)
                        }
                    }
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Moves: \(model.moveHistory.count)").font(.headline)
                        Text(model.moveHistory.suffix(20).joined(separator: " "))
                            .font(.system(.callout, design: .monospaced))
                            .lineLimit(3)
                        if model.branchCount > 1 {
                            Text("\(model.branchCount) possibilities – keep going or show another side")
                                .font(.caption)
                                .foregroundStyle(.orange)
                        }
                    }
                }
                HStack(alignment: .top, spacing: 10) {
                    VStack(spacing: 2) {
                        SeenFaceView(cells: model.seenCells).frame(width: 42, height: 42)
                        Text("Seeing").font(.system(size: 9))
                    }
                    VStack(alignment: .leading, spacing: 2) {
                        Text(model.trackerStatus).font(.caption).fixedSize(horizontal: false, vertical: true)
                        if !model.seenReferences.isEmpty {
                            Text("Centres seen: \(model.seenReferences)").font(.caption2).foregroundStyle(.secondary)
                        }
                        ForEach(model.eventLog.indices.reversed(), id: \.self) { i in
                            Text(model.eventLog[i])
                                .font(.system(size: 10, design: .monospaced))
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                        }
                    }
                }
                HStack(spacing: 4) {
                    SwatchRow(swatches: model.swatches, captured: model.capturedFlags)
                    Spacer()
                    Button("Recalibrate") { model.recalibrate() }.buttonStyle(.bordered)
                    Button("Reset (solved)") { model.resetToSolved() }.buttonStyle(.borderedProminent)
                }
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 14))
    }
}

struct BLEStatusView: View {
    @ObservedObject var ble: BLEManager

    var body: some View {
        HStack {
            Circle().fill(ble.isConnected ? Color.green : Color.red).frame(width: 10, height: 10)
            Text(ble.status).font(.caption).lineLimit(1)
            Spacer()
            Button(ble.isConnected ? "Disconnect" : "Connect ESP32") {
                if ble.isConnected { ble.disconnect() } else { ble.connect() }
            }
            .buttonStyle(.borderedProminent)
        }
        .padding(10)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 14))
    }
}

struct CameraPreview: UIViewRepresentable {
    let session: AVCaptureSession

    final class PreviewView: UIView {
        override class var layerClass: AnyClass { AVCaptureVideoPreviewLayer.self }
        var previewLayer: AVCaptureVideoPreviewLayer { layer as! AVCaptureVideoPreviewLayer }
    }

    func makeUIView(context: Context) -> PreviewView {
        let view = PreviewView()
        view.previewLayer.session = session
        view.previewLayer.videoGravity = .resizeAspectFill
        return view
    }

    func updateUIView(_ uiView: PreviewView, context: Context) {}
}

/// Draws detected faces on top of the aspect-filled camera preview.
struct OverlayView: View {
    let faces: [OverlayFace]
    let tilePoints: [CGPoint]  // every square-shaped colour patch found (helps tuning)
    let guideRect: CGRect?     // normalised; dashed square for manual calibration
    let imageAspect: CGFloat   // width / height of the camera image

    var body: some View {
        Canvas { ctx, size in
            let viewAspect = size.width / size.height
            var iw = size.width, ih = size.height, ox: CGFloat = 0, oy: CGFloat = 0
            if imageAspect > viewAspect { iw = ih * imageAspect; ox = (size.width - iw) / 2 }
            else { ih = iw / imageAspect; oy = (size.height - ih) / 2 }
            func map(_ p: CGPoint) -> CGPoint { CGPoint(x: ox + p.x * iw, y: oy + p.y * ih) }

            if let g = guideRect {
                let a = map(CGPoint(x: g.minX, y: g.minY)), b = map(CGPoint(x: g.maxX, y: g.maxY))
                let rect = CGRect(x: a.x, y: a.y, width: b.x - a.x, height: b.y - a.y)
                ctx.stroke(Path(roundedRect: rect, cornerRadius: 10), with: .color(.white.opacity(0.85)),
                           style: StrokeStyle(lineWidth: 2, dash: [8, 6]))
            }

            for t in tilePoints {
                let p = map(t)
                ctx.fill(Path(ellipseIn: CGRect(x: p.x - 3, y: p.y - 3, width: 6, height: 6)), with: .color(.cyan))
            }

            for face in faces {
                var outline = Path()
                outline.addLines(face.corners.map(map))
                outline.closeSubpath()
                ctx.stroke(outline, with: .color(face.isPrimary ? .green : .white), lineWidth: face.isPrimary ? 3 : 1.5)
                for cell in face.cells {
                    let p = map(cell.point)
                    let dot = Path(ellipseIn: CGRect(x: p.x - 7, y: p.y - 7, width: 14, height: 14))
                    ctx.fill(dot, with: .color(cell.color?.swiftUIColor ?? .white))
                    ctx.stroke(dot, with: .color(.black), lineWidth: 1)
                }
            }
        }
        .allowsHitTesting(false)
    }
}

/// The measured colour of each side (W R B O G Y). If a swatch doesn't look like its letter, recalibrate.
struct SwatchRow: View {
    let swatches: [Color]
    let captured: [Bool]

    var body: some View {
        HStack(spacing: 4) {
            ForEach(0..<min(swatches.count, 6), id: \.self) { i in
                let done = i < captured.count && captured[i]
                VStack(spacing: 1) {
                    RoundedRectangle(cornerRadius: 3)
                        .fill(done ? swatches[i] : Color.clear)
                        .overlay(RoundedRectangle(cornerRadius: 3).stroke(Color.gray, lineWidth: done ? 0 : 1))
                        .frame(width: 18, height: 18)
                    Text(String(CubeColor(rawValue: i)!.letter)).font(.system(size: 9, weight: .bold))
                }
            }
        }
    }
}

/// The 3x3 colours currently read on the main face (grey = not read, dark = no face).
struct SeenFaceView: View {
    let cells: [CubeColor?]

    var body: some View {
        Canvas { ctx, size in
            let s = min(size.width, size.height) / 3
            for i in 0..<9 {
                let rect = CGRect(x: CGFloat(i % 3) * s, y: CGFloat(i / 3) * s, width: s, height: s).insetBy(dx: 1, dy: 1)
                let color: Color = cells.count == 9 ? (cells[i]?.swiftUIColor ?? .gray) : Color.black.opacity(0.4)
                ctx.fill(Path(roundedRect: rect, cornerRadius: 2), with: .color(color))
            }
        }
    }
}

/// Flat net of the tracked cube: U on top, L F R B in the middle, D below.
struct CubeNetView: View {
    let state: CubeState
    private static let offsets: [Face: (Int, Int)] = [.U: (3, 0), .L: (0, 3), .F: (3, 3), .R: (6, 3), .B: (9, 3), .D: (3, 6)]

    var body: some View {
        Canvas { ctx, size in
            let s = min(size.width / 12, size.height / 9)
            for face in Face.allCases {
                let (ox, oy) = Self.offsets[face]!
                for r in 0..<3 { for c in 0..<3 {
                    let rect = CGRect(x: CGFloat(ox + c) * s, y: CGFloat(oy + r) * s, width: s, height: s).insetBy(dx: 0.5, dy: 0.5)
                    ctx.fill(Path(rect), with: .color(state.color(face, r, c).swiftUIColor))
                } }
            }
        }
    }
}
