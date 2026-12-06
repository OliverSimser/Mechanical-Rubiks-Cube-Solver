import SwiftUI
import UIKit
import Combine

@MainActor
final class AppModel: ObservableObject {
    @Published private(set) var overlayFaces: [OverlayFace] = []
    @Published private(set) var imageAspect: CGFloat = 9.0 / 16.0
    @Published private(set) var mode = CubeProcessor.Mode.calibrating
    @Published private(set) var calibrationCount = 0
    @Published private(set) var calibrationHint = ""
    @Published private(set) var tilePoints: [CGPoint] = []
    @Published private(set) var guideRect: CGRect?
    @Published private(set) var seenCells: [CubeColor?] = []
    @Published private(set) var seenReferences = ""
    @Published private(set) var trackerStatus = ""
    @Published private(set) var eventLog: [String] = []
    @Published private(set) var provisionalState: CubeState?
    @Published private(set) var swatches: [Color] = []
    @Published private(set) var capturedFlags: [Bool] = []
    @Published private(set) var cubeState = CubeState.solved
    @Published private(set) var moveHistory: [String] = []
    @Published private(set) var branchCount = 1
    @Published private(set) var warning: String?

    let camera: CameraManager
    let ble = BLEManager()
    private let processor: CubeProcessor

    init() {
        let camera = CameraManager()
        let processor = CubeProcessor(queue: camera.frameQueue)
        self.camera = camera
        self.processor = processor
        camera.onFrame = { processor.process($0) }
        processor.onUpdate = { [weak self] update in
            DispatchQueue.main.async { self?.apply(update) }
        }
        ble.onConnected = { [weak self] in
            guard let self = self else { return }
            self.send("SYNC", self.cubeState)
        }
    }

    func start() {
        UIApplication.shared.isIdleTimerDisabled = true
        camera.start()
    }

    func recalibrate() {
        processor.startCalibration()
        camera.relockWhiteBalance()
    }

    func useDefaultColors() { processor.useDefaultCalibration() }

    func captureSide() { processor.captureSideManually() }

    /// User confirms the cube is solved again.
    func resetToSolved() {
        processor.resetTracking()
        startFresh()
    }

    private func startFresh() {
        moveHistory.removeAll()
        eventLog.removeAll()
        cubeState = .solved
        send("RESET", .solved)
    }

    private func apply(_ u: CubeProcessor.Update) {
        overlayFaces = u.overlayFaces
        imageAspect = CGFloat(u.imageAspect)
        calibrationCount = u.calibrationCount
        calibrationHint = u.calibrationHint
        if u.capturedFlags != capturedFlags || u.mode != mode {
            capturedFlags = u.capturedFlags
            swatches = u.prototypes.map { lab -> Color in
                let c = lab.rgb
                return Color(red: c.r, green: c.g, blue: c.b)
            }
        }
        tilePoints = u.tilePoints
        guideRect = u.guideRect
        seenCells = u.seenCells
        seenReferences = u.seenReferences
        trackerStatus = u.trackerStatus
        if let e = u.event {
            eventLog.append(e)
            if eventLog.count > 4 { eventLog.removeFirst(eventLog.count - 4) }
        }
        if u.mode != mode {
            mode = u.mode
            if mode == .tracking {
                startFresh()
            }
        }
        for c in u.commits {
            moveHistory.append(c.move)
            cubeState = c.state
            send(c.move, c.state)
        }
        branchCount = u.branchCount
        provisionalState = u.provisional
        warning = u.unexplainedStreak >= 3
            ? "Can't explain what the camera sees. Show the side you last turned, or tap Reset if the cube is solved."
            : nil
    }

    private func send(_ move: String, _ state: CubeState) {
        ble.send("\(move),\(state.stateString)")
    }
}
