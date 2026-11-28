// CryptoPulse (SwiftUI) - versión MÍNIMA para la comparativa de rendimiento.
// Hace exactamente lo mismo que la versión mínima en Flutter: 10 activos,
// frecuencia por activo (En vivo / 10 / 30 / 60 Hz), duración 15/30/60 s, y mide
// FPS promedio, FPS mínimo, % de jank y eventos por segundo con el mismo criterio
// que PerformanceMonitor.swift (CADisplayLink, jank = cuadro > 1.5 x lo esperado).
// Sin Core Data, sin alertas, sin gráficos: solo recibir eventos y actualizar filas.

import SwiftUI
import QuartzCore

let kSymbols = ["BTC", "ETH", "BNB", "SOL", "XRP", "ADA", "DOGE", "AVAX", "DOT", "LINK"]

let kBasePrice: [String: Double] = [
    "BTC": 67000, "ETH": 3400, "BNB": 580, "SOL": 160, "XRP": 0.52,
    "ADA": 0.45, "DOGE": 0.15, "AVAX": 36, "DOT": 7.2, "LINK": 14.5
]

struct Quote {
    var price: Double
    var changePct: Double
}

/// Un objeto observable por activo: solo se redibuja la fila que cambia
/// (equivalente a un ValueNotifier por activo en Flutter).
final class AssetModel: ObservableObject, Identifiable {
    let symbol: String
    let open: Double
    @Published var quote: Quote
    var id: String { symbol }

    init(symbol: String) {
        self.symbol = symbol
        let p = kBasePrice[symbol] ?? 1
        self.open = p
        self.quote = Quote(price: p, changePct: 0)
    }
}

final class MarketModel: ObservableObject {
    let assets: [AssetModel]
    private let bySymbol: [String: AssetModel]
    var events = 0
    var sourceLabel = "Detenido"

    private var timers: [Timer] = []
    private var socket: URLSessionWebSocketTask?
    private var gotData = false

    init() {
        let list = kSymbols.map { AssetModel(symbol: $0) }
        assets = list
        bySymbol = Dictionary(uniqueKeysWithValues: list.map { ($0.symbol, $0) })
    }

    private func emitSimulated(_ a: AssetModel) {
        let next = a.quote.price * (1 + (Double.random(in: 0..<1) - 0.5) * 0.0016)
        a.quote = Quote(price: next, changePct: (next - a.open) / a.open * 100)
        events += 1
    }

    private func addTimer(interval: TimeInterval, for a: AssetModel) {
        let t = Timer(timeInterval: interval, repeats: true) { [weak self, weak a] _ in
            guard let self = self, let a = a else { return }
            self.emitSimulated(a)
        }
        RunLoop.main.add(t, forMode: .common)
        timers.append(t)
    }

    /// hz > 0: simulado a hz eventos por segundo por activo. hz == 0: En vivo.
    func start(hz: Int) {
        stop()
        events = 0
        if hz > 0 {
            sourceLabel = "Simulado \(hz) Hz por activo"
            // Mismo redondeo a milisegundos que la versión Flutter.
            let ms = max(1, Int((1000.0 / Double(hz)).rounded()))
            for a in assets {
                addTimer(interval: Double(ms) / 1000.0, for: a)
            }
            return
        }
        connectLive()
    }

    private func connectLive() {
        let streams = kSymbols.map { "\($0.lowercased())usdt@ticker" }.joined(separator: "/")
        guard let url = URL(string: "wss://stream.binance.com:9443/stream?streams=\(streams)") else {
            fallback()
            return
        }
        let t = URLSession.shared.webSocketTask(with: url)
        socket = t
        gotData = false
        sourceLabel = "En vivo (Binance)"
        t.resume()
        receive(t)
        // Si en 5 s no llega ningún dato, se usa el respaldo simulado a 1 Hz.
        DispatchQueue.main.asyncAfter(deadline: .now() + 5) { [weak self] in
            guard let self = self, self.socket === t, !self.gotData else { return }
            t.cancel(with: .goingAway, reason: nil)
            self.fallback()
        }
    }

    private func receive(_ t: URLSessionWebSocketTask) {
        t.receive { [weak self] result in
            DispatchQueue.main.async {
                guard let self = self, self.socket === t else { return }
                switch result {
                case .success(let message):
                    self.gotData = true
                    switch message {
                    case .string(let text):
                        self.handle(text)
                    case .data(let d):
                        if let text = String(data: d, encoding: .utf8) { self.handle(text) }
                    @unknown default:
                        break
                    }
                    self.receive(t)
                case .failure:
                    self.fallback()
                }
            }
        }
    }

    private func handle(_ text: String) {
        guard let data = text.data(using: .utf8),
              let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let d = obj["data"] as? [String: Any],
              let s = d["s"] as? String,
              let c = d["c"] as? String,
              let p = d["P"] as? String,
              let price = Double(c),
              let pct = Double(p) else { return }
        let sym = s.replacingOccurrences(of: "USDT", with: "")
        guard let a = bySymbol[sym] else { return }
        a.quote = Quote(price: price, changePct: pct)
        events += 1
    }

    private func fallback() {
        guard timers.isEmpty else { return }
        sourceLabel = "Sin internet: datos simulados (1 Hz)"
        for a in assets {
            addTimer(interval: 1.0, for: a)
        }
    }

    func stop() {
        timers.forEach { $0.invalidate() }
        timers.removeAll()
        socket?.cancel(with: .goingAway, reason: nil)
        socket = nil
    }
}

struct BenchResult {
    let avgFps: Double
    let minFps: Double
    let jankPct: Double
    let eventsPerSec: Double
    let frames: Int
}

/// Misma lógica que PerformanceMonitor.swift de la app completa.
final class FrameMonitor: NSObject, ObservableObject {
    private var link: CADisplayLink?
    private var lastTimestamp: CFTimeInterval = 0
    private var windowStart: CFTimeInterval = 0
    private var windowFrames = 0
    private var recordStart: CFTimeInterval = 0
    private var lastNow: CFTimeInterval = 0
    private var frames = 0
    private var jank = 0
    private var minFps = Double.infinity

    func start() {
        stopLink()
        lastTimestamp = 0
        windowStart = 0
        windowFrames = 0
        recordStart = 0
        lastNow = 0
        frames = 0
        jank = 0
        minFps = .infinity
        let l = CADisplayLink(target: self, selector: #selector(tick(_:)))
        l.add(to: .main, forMode: .common)
        link = l
    }

    private func stopLink() {
        link?.invalidate()
        link = nil
    }

    @objc private func tick(_ l: CADisplayLink) {
        let now = l.timestamp
        if windowStart == 0 { windowStart = now }

        if lastTimestamp > 0 {
            let delta = now - lastTimestamp
            let expected = l.duration > 0 ? l.duration : 1.0 / 60.0
            if recordStart == 0 { recordStart = lastTimestamp }
            frames += 1
            if delta > expected * 1.5 { jank += 1 }
        }
        lastTimestamp = now
        lastNow = now
        windowFrames += 1

        let elapsedWindow = now - windowStart
        if elapsedWindow >= 0.5 {
            let fps = Double(windowFrames) / elapsedWindow
            if recordStart > 0 { minFps = min(minFps, fps) }
            windowFrames = 0
            windowStart = now
        }
    }

    func stop(events: Int, seconds: Int) -> BenchResult {
        stopLink()
        let elapsed = lastNow - recordStart
        guard recordStart > 0, frames > 0, elapsed > 0 else {
            return BenchResult(avgFps: 0, minFps: 0, jankPct: 0, eventsPerSec: 0, frames: 0)
        }
        let avg = Double(frames) / elapsed
        return BenchResult(avgFps: avg,
                           minFps: minFps.isFinite ? minFps : avg,
                           jankPct: Double(jank) / Double(frames) * 100,
                           eventsPerSec: Double(events) / elapsed,
                           frames: frames)
    }
}

struct AssetRow: View {
    @ObservedObject var asset: AssetModel

    var body: some View {
        let up = asset.quote.changePct >= 0
        let decimals = asset.quote.price < 10 ? 4 : 2
        HStack(spacing: 12) {
            ZStack {
                Circle().fill(Color.purple.opacity(0.5))
                Text(String(asset.symbol.prefix(1)))
            }
            .frame(width: 40, height: 40)
            VStack(alignment: .leading, spacing: 2) {
                Text(asset.symbol).font(.headline)
                Text(String(format: "%+.2f%%", asset.quote.changePct))
                    .font(.caption)
                    .foregroundColor(up ? .green : .red)
            }
            Spacer()
            Text(String(format: "$%.\(decimals)f", asset.quote.price))
                .font(.title3.weight(.semibold))
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
    }
}

struct BenchmarkView: View {
    @StateObject private var market = MarketModel()
    @StateObject private var monitor = FrameMonitor()

    @State private var hz = 60          // 0 = En vivo
    @State private var seconds = 30
    @State private var showList = true
    @State private var running = false
    @State private var remaining = 0
    @State private var result: BenchResult?

    var body: some View {
        VStack(spacing: 10) {
            Text("CryptoPulse · SwiftUI (mínima)")
                .font(.title3.weight(.semibold))
                .padding(.top, 8)

            Picker("Frecuencia", selection: $hz) {
                Text("En vivo").tag(0)
                Text("10 Hz").tag(10)
                Text("30 Hz").tag(30)
                Text("60 Hz").tag(60)
            }
            .pickerStyle(.segmented)
            .disabled(running)

            Picker("Duración", selection: $seconds) {
                Text("15 s").tag(15)
                Text("30 s").tag(30)
                Text("60 s").tag(60)
            }
            .pickerStyle(.segmented)
            .disabled(running)

            Toggle("Mostrar lista de precios", isOn: $showList)
                .disabled(running)

            Button(running ? "\(remaining) s" : "Iniciar") { run() }
                .buttonStyle(.borderedProminent)
                .disabled(running)

            if let r = result {
                VStack(alignment: .leading, spacing: 2) {
                    Text("FPS promedio: \(String(format: "%.1f", r.avgFps))")
                    Text("FPS mínimo: \(String(format: "%.1f", r.minFps))")
                    Text("Jank: \(String(format: "%.1f", r.jankPct)) %")
                    Text("Eventos/s: \(String(format: "%.0f", r.eventsPerSec))")
                    Text("Cuadros medidos: \(r.frames)")
                }
                .font(.footnote)
                .padding(10)
                .background(Color.gray.opacity(0.2))
                .cornerRadius(10)
            }

            Divider()

            if showList {
                ScrollView {
                    VStack(spacing: 0) {
                        ForEach(market.assets) { a in
                            AssetRow(asset: a)
                        }
                    }
                }
            } else {
                Spacer()
                Text("Lista oculta durante la prueba").foregroundColor(.secondary)
                Spacer()
            }
        }
        .padding(.horizontal, 16)
        .preferredColorScheme(.dark)
    }

    private func run() {
        running = true
        remaining = seconds
        result = nil
        let total = seconds
        let selectedHz = hz
        let listShown = showList
        market.start(hz: selectedHz)
        monitor.start()
        Task { @MainActor in
            for i in 0..<total {
                try? await Task.sleep(nanoseconds: 1_000_000_000)
                remaining = total - i - 1
            }
            let r = monitor.stop(events: market.events, seconds: total)
            market.stop()
            let label = selectedHz == 0 ? "En vivo" : "\(selectedHz) Hz"
            print("SWIFTUI-MIN | \(label) | \(total)s | lista \(listShown ? "visible" : "oculta") | FPS prom \(String(format: "%.1f", r.avgFps)) | FPS min \(String(format: "%.1f", r.minFps)) | jank \(String(format: "%.1f", r.jankPct))% | \(String(format: "%.0f", r.eventsPerSec)) ev/s")
            result = r
            running = false
        }
    }
}

@main
struct CryptoPulseBenchApp: App {
    var body: some Scene {
        WindowGroup {
            BenchmarkView()
        }
    }
}
