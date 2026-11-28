import Foundation
import QuartzCore
import UIKit

struct PerformanceResult {
    let averageFPS: Double
    let minimumFPS: Double
    let jankPercent: Double
    let duration: Double
    let frames: Int
}

/// Mide los cuadros por segundo (FPS) y los cuadros con "jank" usando CADisplayLink.
/// Un cuadro se cuenta como jank cuando tarda más de 1.5 veces lo esperado.
final class PerformanceMonitor: NSObject, ObservableObject {
    @Published private(set) var currentFPS: Double = 0
    @Published private(set) var isRecording = false
    @Published private(set) var progress: Double = 0
    @Published var showHUD = false

    private var displayLink: CADisplayLink?
    private var lastTimestamp: CFTimeInterval = 0
    private var windowStart: CFTimeInterval = 0
    private var windowFrames = 0

    private var recordStart: CFTimeInterval = 0
    private var recordDuration: Double = 0
    private var recordFrames = 0
    private var recordJank = 0
    private var recordMinFPS = Double.infinity
    private var completion: ((PerformanceResult) -> Void)?

    var maximumFPS: Int { UIScreen.main.maximumFramesPerSecond }

    func start() {
        guard displayLink == nil else { return }
        let link = CADisplayLink(target: self, selector: #selector(tick(_:)))
        link.add(to: .main, forMode: .common)
        displayLink = link
        lastTimestamp = 0
        windowStart = 0
    }

    func stop() {
        displayLink?.invalidate()
        displayLink = nil
    }

    func startRecording(duration: Double, completion: @escaping (PerformanceResult) -> Void) {
        start()
        recordStart = 0
        recordDuration = duration
        recordFrames = 0
        recordJank = 0
        recordMinFPS = .infinity
        progress = 0
        self.completion = completion
        isRecording = true
    }

    func cancelRecording() {
        isRecording = false
        completion = nil
        progress = 0
    }

    @objc private func tick(_ link: CADisplayLink) {
        let now = link.timestamp

        if windowStart == 0 { windowStart = now }

        if lastTimestamp > 0 {
            let delta = now - lastTimestamp
            let expected = link.duration > 0 ? link.duration : 1.0 / 60.0
            if isRecording {
                if recordStart == 0 { recordStart = lastTimestamp }
                recordFrames += 1
                if delta > expected * 1.5 { recordJank += 1 }
            }
        }
        lastTimestamp = now
        windowFrames += 1

        let elapsedWindow = now - windowStart
        if elapsedWindow >= 0.5 {
            let fps = Double(windowFrames) / elapsedWindow
            if abs(fps - currentFPS) >= 0.5 { currentFPS = fps }
            if isRecording && recordStart > 0 {
                recordMinFPS = min(recordMinFPS, fps)
                progress = min(1, (now - recordStart) / recordDuration)
            }
            windowFrames = 0
            windowStart = now
        }

        if isRecording && recordStart > 0 && now - recordStart >= recordDuration {
            finishRecording(at: now)
        }
    }

    private func finishRecording(at now: CFTimeInterval) {
        let elapsed = now - recordStart
        let average = elapsed > 0 ? Double(recordFrames) / elapsed : 0
        let jank = recordFrames > 0 ? Double(recordJank) / Double(recordFrames) * 100 : 0
        let result = PerformanceResult(averageFPS: average,
                                       minimumFPS: recordMinFPS.isFinite ? recordMinFPS : average,
                                       jankPercent: jank,
                                       duration: elapsed,
                                       frames: recordFrames)
        isRecording = false
        progress = 1
        let handler = completion
        completion = nil
        handler?(result)
    }

    /// Descripción del entorno donde se midió, para guardarla con la medición.
    static var environmentDescription: String {
        let version = UIDevice.current.systemVersion
        #if targetEnvironment(simulator)
        return "Simulador iOS \(version)"
        #else
        return "\(UIDevice.current.model) iOS \(version)"
        #endif
    }
}
