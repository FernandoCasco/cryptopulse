import Foundation

/// Recibe los precios en tiempo real por WebSocket (Binance) o los genera en modo simulado.
/// También dispara las alertas y guarda el historial en Core Data.
final class MarketService: ObservableObject {
    @Published private(set) var tickers: [String: Ticker] = [:]
    @Published private(set) var sparklines: [String: [Double]] = [:]
    @Published private(set) var state: ConnectionState = .idle
    @Published private(set) var eventsPerSecond: Double = 0
    /// Dólares por euro (par EURUSDT), usado para mostrar precios en EUR.
    @Published private(set) var eurRate: Double = 1.08
    /// Mensaje que se muestra arriba de la pantalla (alerta disparada, cambio de conexión...).
    @Published var banner: String?
    /// Actualizaciones por segundo de cada activo en modo simulado.
    @Published private(set) var simulationRate: Double = 2

    /// Total de eventos recibidos desde que abrió la app (para las pruebas de rendimiento).
    private(set) var totalEvents = 0

    private let repository: DataRepository
    private let session = URLSession(configuration: .default)
    private static let endpoints = ["wss://stream.binance.com:9443", "wss://data-stream.binance.vision"]

    private var socketTask: URLSessionWebSocketTask?
    private var receiveTask: Task<Void, Never>?
    private var watchdogTask: Task<Void, Never>?
    private var simulationTask: Task<Void, Never>?
    private var retryTask: Task<Void, Never>?
    private var rateTask: Task<Void, Never>?

    private var socketHasData = false
    private var eventsInWindow = 0
    private var lastSaved: [String: Date] = [:]
    private var lastSparklinePoint: [String: Date] = [:]
    private var stressTestActive = false

    init(repository: DataRepository) {
        self.repository = repository
        startRateCounter()
        start()
    }

    // MARK: - Control

    /// Inicia según la configuración: datos reales o simulados.
    func start() {
        stopEverything()
        if repository.modoSimulacion {
            startSimulation(reason: nil)
        } else {
            seedSparklines()
            connect(endpointIndex: 0)
        }
    }

    func restart() {
        start()
    }

    private func stopEverything() {
        retryTask?.cancel()
        retryTask = nil
        stopSocket()
        simulationTask?.cancel()
        simulationTask = nil
    }

    private func stopSocket() {
        watchdogTask?.cancel()
        watchdogTask = nil
        receiveTask?.cancel()
        receiveTask = nil
        socketTask?.cancel(with: .goingAway, reason: nil)
        socketTask = nil
    }

    // MARK: - WebSocket

    private func connect(endpointIndex: Int) {
        stopSocket()

        guard endpointIndex < Self.endpoints.count else {
            startSimulation(reason: "Sin conexión con Binance. Mostrando datos simulados.")
            scheduleRetry()
            return
        }

        let streams = (Asset.catalog.map { $0.streamName } + ["eurusdt@ticker"]).joined(separator: "/")
        let host = Self.endpoints[endpointIndex]
        guard let url = URL(string: "\(host)/stream?streams=\(streams)") else { return }

        state = .connecting(host)
        socketHasData = false

        let task = session.webSocketTask(with: url)
        socketTask = task
        task.resume()

        receiveTask = Task { @MainActor [weak self] in
            await self?.receiveLoop(task: task, endpointIndex: endpointIndex)
        }

        // Si en 10 segundos no llega ningún dato, se prueba el siguiente servidor.
        watchdogTask = Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: 10_000_000_000)
            guard let self = self, !Task.isCancelled, self.socketTask === task, !self.socketHasData else { return }
            task.cancel(with: .goingAway, reason: nil)
        }
    }

    @MainActor
    private func receiveLoop(task: URLSessionWebSocketTask, endpointIndex: Int) async {
        while !Task.isCancelled {
            do {
                let message = try await task.receive()
                guard socketTask === task else { return }
                switch message {
                case .string(let text):
                    handle(data: Data(text.utf8))
                case .data(let data):
                    handle(data: data)
                @unknown default:
                    break
                }
                if !socketHasData {
                    socketHasData = true
                    let host = URL(string: Self.endpoints[endpointIndex])?.host ?? "Binance"
                    state = .live(host)
                }
            } catch {
                guard socketTask === task, !Task.isCancelled else { return }
                if socketHasData {
                    // Estaba conectado y se cayó: reintenta el mismo servidor.
                    state = .connecting(Self.endpoints[endpointIndex])
                    try? await Task.sleep(nanoseconds: 2_000_000_000)
                    guard socketTask === task else { return }
                    connect(endpointIndex: endpointIndex)
                } else {
                    connect(endpointIndex: endpointIndex + 1)
                }
                return
            }
        }
    }

    private func scheduleRetry() {
        retryTask?.cancel()
        retryTask = Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: 30_000_000_000)
            guard let self = self, !Task.isCancelled,
                  !self.repository.modoSimulacion, !self.stressTestActive else { return }
            self.simulationTask?.cancel()
            self.simulationTask = nil
            self.connect(endpointIndex: 0)
        }
    }

    private struct StreamEnvelope: Decodable {
        let data: TickerPayload
    }

    // Campos del stream @ticker de Binance: s = par, c = último precio, P = % cambio 24h,
    // h = máximo 24h, l = mínimo 24h, q = volumen en USDT.
    private struct TickerPayload: Decodable {
        let s: String
        let c: String
        let P: String
        let h: String
        let l: String
        let q: String
    }

    private let decoder = JSONDecoder()

    private func handle(data: Data) {
        guard let envelope = try? decoder.decode(StreamEnvelope.self, from: data) else { return }
        let payload = envelope.data
        guard let price = Double(payload.c) else { return }

        if payload.s == "EURUSDT" {
            if price > 0 { eurRate = price }
            return
        }

        let symbol = payload.s.replacingOccurrences(of: "USDT", with: "")
        apply(symbol: symbol,
              price: price,
              change: Double(payload.P) ?? 0,
              high: Double(payload.h) ?? price,
              low: Double(payload.l) ?? price,
              volume: Double(payload.q) ?? 0,
              source: "binance")
    }

    // MARK: - Procesamiento común

    private func apply(symbol: String, price: Double, change: Double,
                       high: Double, low: Double, volume: Double, source: String) {
        let now = Date()
        tickers[symbol] = Ticker(symbol: symbol, price: price, changePercent: change,
                                 high: high, low: low, quoteVolume: volume,
                                 updatedAt: now, source: source)
        updateSparkline(symbol: symbol, price: price, now: now)

        totalEvents += 1
        eventsInWindow += 1

        let triggered = repository.evaluateAlerts(symbol: symbol, price: price)
        for alert in triggered {
            notify(alert: alert, price: price)
        }

        persistIfNeeded(symbol: symbol, price: price, change: change, source: source, now: now)
    }

    /// El mini gráfico guarda un punto por minuto; el último punto se mueve con el precio en vivo.
    private func updateSparkline(symbol: String, price: Double, now: Date) {
        var points = sparklines[symbol] ?? []
        let last = lastSparklinePoint[symbol] ?? .distantPast
        if points.isEmpty || now.timeIntervalSince(last) >= 60 {
            points.append(price)
            lastSparklinePoint[symbol] = now
            if points.count > 60 { points.removeFirst(points.count - 60) }
        } else {
            points[points.count - 1] = price
        }
        sparklines[symbol] = points
    }

    private func persistIfNeeded(symbol: String, price: Double, change: Double, source: String, now: Date) {
        let interval = TimeInterval(max(5, repository.intervaloGuardado))
        let last = lastSaved[symbol] ?? .distantPast
        guard now.timeIntervalSince(last) >= interval else { return }
        lastSaved[symbol] = now
        repository.savePrice(symbol: symbol, price: price, change: change, source: source)
    }

    private func notify(alert: Alerta, price: Double) {
        let symbol = alert.simbolo ?? ""
        let name = Asset.find(symbol)?.name ?? symbol
        let text = "\(name) \(alert.conditionValue.shortLabel.lowercased()) \(PriceFormatter.usd(alert.precioObjetivo)). Precio actual: \(PriceFormatter.usd(price))"
        banner = "🔔 " + text
        if repository.notificacionesActivas {
            NotificationManager.shared.send(title: "Alerta de \(name)", body: text)
        }
    }

    /// Carga los últimos 60 minutos de cada activo para que los mini gráficos no inicien vacíos.
    private func seedSparklines() {
        for asset in Asset.catalog where (sparklines[asset.symbol]?.count ?? 0) < 2 {
            Task { @MainActor [weak self] in
                guard let candles = try? await BinanceREST.klines(symbol: asset.symbol, range: .hour) else { return }
                guard let self = self else { return }
                var points = candles.map { $0.close }
                if let live = self.tickers[asset.symbol]?.price, !points.isEmpty {
                    points[points.count - 1] = live
                }
                self.sparklines[asset.symbol] = points
                self.lastSparklinePoint[asset.symbol] = Date()
            }
        }
    }

    // MARK: - Medidor de eventos por segundo

    private func startRateCounter() {
        rateTask = Task { @MainActor [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 1_000_000_000)
                guard let self = self else { return }
                let value = Double(self.eventsInWindow)
                self.eventsInWindow = 0
                if value != self.eventsPerSecond { self.eventsPerSecond = value }
            }
        }
    }

    // MARK: - Modo simulado

    func startSimulation(reason: String?) {
        stopSocket()
        simulationTask?.cancel()
        state = .simulated
        if let reason = reason { banner = reason }
        simulationTask = Task { @MainActor [weak self] in
            await self?.simulationLoop()
        }
    }

    @MainActor
    private func simulationLoop() async {
        var prices: [String: Double] = [:]
        var opens: [String: Double] = [:]
        var highs: [String: Double] = [:]
        var lows: [String: Double] = [:]

        for asset in Asset.catalog {
            let start = tickers[asset.symbol]?.price ?? asset.seedPrice
            let change = tickers[asset.symbol]?.changePercent ?? Double.random(in: -3...3)
            prices[asset.symbol] = start
            opens[asset.symbol] = start / (1 + change / 100)
            highs[asset.symbol] = tickers[asset.symbol]?.high ?? start * 1.02
            lows[asset.symbol] = tickers[asset.symbol]?.low ?? start * 0.98

            if (sparklines[asset.symbol]?.count ?? 0) < 2 {
                var walk: [Double] = []
                var value = start
                for _ in 0..<60 {
                    value *= 1 + Double.random(in: -0.002...0.002)
                    walk.append(value)
                }
                walk[walk.count - 1] = start
                sparklines[asset.symbol] = walk
                lastSparklinePoint[asset.symbol] = Date()
            }
        }

        while !Task.isCancelled {
            let rate = max(0.5, simulationRate)
            try? await Task.sleep(nanoseconds: UInt64(1_000_000_000 / rate))
            guard !Task.isCancelled else { return }

            for asset in Asset.catalog {
                guard var price = prices[asset.symbol], let open = opens[asset.symbol] else { continue }
                price *= 1 + Double.random(in: -0.0015...0.0015)
                prices[asset.symbol] = price
                let high = max(highs[asset.symbol] ?? price, price)
                let low = min(lows[asset.symbol] ?? price, price)
                highs[asset.symbol] = high
                lows[asset.symbol] = low
                let change = (price - open) / open * 100
                let volume = (tickers[asset.symbol]?.quoteVolume ?? price * 50_000) + price * Double.random(in: 0...2)
                apply(symbol: asset.symbol, price: price, change: change,
                      high: high, low: low, volume: volume, source: "simulado")
            }
        }
    }

    // MARK: - Prueba de estrés (módulo de Análisis Comparativo)

    /// Cambia temporalmente a datos simulados a la frecuencia indicada (actualizaciones por segundo por activo).
    func beginStressTest(rate: Double) {
        stressTestActive = true
        retryTask?.cancel()
        simulationRate = rate
        startSimulation(reason: nil)
    }

    func endStressTest() {
        stressTestActive = false
        simulationRate = 2
        start()
    }
}
