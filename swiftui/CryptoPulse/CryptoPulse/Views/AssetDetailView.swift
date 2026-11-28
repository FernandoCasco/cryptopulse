import Charts
import SwiftUI

struct AssetDetailView: View {
    let asset: Asset

    @EnvironmentObject private var market: MarketService
    @EnvironmentObject private var repository: DataRepository

    @State private var range: ChartRange = .day
    @State private var style: ChartStyle = .line
    @State private var candles: [Candle] = []
    @State private var isLoading = false
    @State private var usingLocalData = false
    @State private var showNewAlert = false

    private var ticker: Ticker? { market.tickers[asset.symbol] }

    /// Velas históricas + precio en vivo aplicado a la última vela.
    private var displayCandles: [Candle] {
        guard var last = candles.last, let live = ticker?.price, !usingLocalData else { return candles }
        var result = candles
        last.close = live
        last.high = max(last.high, live)
        last.low = min(last.low, live)
        result[result.count - 1] = last
        return result
    }

    private var yDomain: ClosedRange<Double> {
        let data = displayCandles
        var low = data.map { $0.low }.min() ?? 0
        var high = data.map { $0.high }.max() ?? 1
        if let live = ticker?.price {
            low = min(low, live)
            high = max(high, live)
        }
        if low == high {
            low *= 0.99
            high *= 1.01
        }
        let padding = (high - low) * 0.08
        return (low - padding)...(high + padding)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                header
                chartCard
                statsGrid
                historyLink
                actionButtons
            }
            .padding()
        }
        .background(Theme.background.ignoresSafeArea())
        .navigationTitle(asset.name)
        .navigationBarTitleDisplayMode(.inline)
        .task(id: range) {
            await loadCandles()
        }
        .sheet(isPresented: $showNewAlert) {
            NewAlertView(preselected: asset)
                .environmentObject(repository)
                .environmentObject(market)
        }
    }

    // MARK: - Secciones

    private var header: some View {
        HStack(alignment: .center, spacing: 14) {
            AssetIcon(asset: asset, size: 52)
            VStack(alignment: .leading, spacing: 4) {
                Text("\(asset.name) · \(asset.symbol)")
                    .font(.subheadline)
                    .foregroundColor(.secondary)
                if let ticker = ticker {
                    Text(repository.format(ticker.price, eurRate: market.eurRate))
                        .font(.system(size: 30, weight: .bold, design: .rounded))
                        .monospacedDigit()
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                    ChangeBadge(value: ticker.changePercent)
                } else {
                    Text("Cargando precio…")
                        .font(.title3.weight(.semibold))
                        .foregroundColor(.secondary)
                }
            }
            Spacer()
        }
    }

    private var chartCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Picker("Tipo de gráfico", selection: $style) {
                ForEach(ChartStyle.allCases) { item in
                    Text(item.rawValue).tag(item)
                }
            }
            .pickerStyle(.segmented)
            .disabled(usingLocalData)

            ZStack {
                if displayCandles.isEmpty && !isLoading {
                    EmptyStateView(icon: "chart.xyaxis.line",
                                   title: "Sin datos para graficar",
                                   message: "No hay conexión y aún no se ha guardado historial local de este activo.")
                } else {
                    priceChart
                }
                if isLoading {
                    ProgressView()
                }
            }
            .frame(height: 260)

            Picker("Rango", selection: $range) {
                ForEach(ChartRange.allCases) { item in
                    Text(item.rawValue).tag(item)
                }
            }
            .pickerStyle(.segmented)

            if usingLocalData {
                Label("Sin conexión: mostrando el historial guardado en el dispositivo",
                      systemImage: "internaldrive")
                    .font(.caption)
                    .foregroundColor(.orange)
            }
        }
        .cardStyle()
    }

    private var priceChart: some View {
        let data = displayCandles
        let domain = yDomain
        let lineColor = (data.last?.close ?? 0) >= (data.first?.open ?? 0) ? Theme.positive : Theme.negative
        let showCandles = style == .candles && !usingLocalData

        return Chart {
            if showCandles {
                ForEach(data) { candle in
                    RuleMark(x: .value("Fecha", candle.date),
                             yStart: .value("Mínimo", candle.low),
                             yEnd: .value("Máximo", candle.high))
                        .lineStyle(StrokeStyle(lineWidth: 1))
                        .foregroundStyle(candle.isBullish ? Theme.positive : Theme.negative)
                    BarMark(x: .value("Fecha", candle.date),
                            yStart: .value("Apertura", candle.open),
                            yEnd: .value("Cierre", candle.close),
                            width: .fixed(4))
                        .foregroundStyle(candle.isBullish ? Theme.positive : Theme.negative)
                }
            } else {
                ForEach(data) { candle in
                    AreaMark(x: .value("Fecha", candle.date),
                             yStart: .value("Base", domain.lowerBound),
                             yEnd: .value("Precio", candle.close))
                        .foregroundStyle(
                            LinearGradient(colors: [lineColor.opacity(0.35), lineColor.opacity(0.02)],
                                           startPoint: .top, endPoint: .bottom)
                        )
                        .interpolationMethod(.monotone)
                    LineMark(x: .value("Fecha", candle.date),
                             y: .value("Precio", candle.close))
                        .foregroundStyle(lineColor)
                        .lineStyle(StrokeStyle(lineWidth: 2))
                        .interpolationMethod(.monotone)
                }
            }

            if let live = ticker?.price {
                RuleMark(y: .value("Precio actual", live))
                    .foregroundStyle(Color.secondary.opacity(0.7))
                    .lineStyle(StrokeStyle(lineWidth: 1, dash: [4, 4]))
            }
        }
        .chartYScale(domain: domain)
        .chartYAxis {
            AxisMarks(position: .trailing) { _ in
                AxisGridLine()
                AxisValueLabel()
            }
        }
    }

    private var statsGrid: some View {
        let columns = [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)]
        return LazyVGrid(columns: columns, spacing: 10) {
            StatTile(title: "Máximo 24h",
                     value: ticker.map { repository.format($0.high, eurRate: market.eurRate) } ?? "--")
            StatTile(title: "Mínimo 24h",
                     value: ticker.map { repository.format($0.low, eurRate: market.eurRate) } ?? "--")
            StatTile(title: "Volumen 24h (USDT)",
                     value: ticker.map { PriceFormatter.compact($0.quoteVolume) } ?? "--")
            StatTile(title: "Alertas activas",
                     value: "\(repository.activeAlertCount(for: asset.symbol))",
                     tint: Theme.accent)
        }
    }

    private var historyLink: some View {
        NavigationLink {
            HistoryView(initialSymbol: asset.symbol)
        } label: {
            HStack {
                Image(systemName: "clock.arrow.circlepath")
                    .foregroundColor(Theme.accent)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Historial guardado")
                        .font(.subheadline.weight(.semibold))
                    Text("Precios almacenados con Core Data, disponibles sin conexión")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
                Spacer()
                Image(systemName: "chevron.right")
                    .font(.caption.weight(.bold))
                    .foregroundColor(.secondary)
            }
            .cardStyle()
        }
        .buttonStyle(.plain)
    }

    private var actionButtons: some View {
        let inWatchlist = repository.isInWatchlist(asset.symbol)
        return VStack(spacing: 10) {
            Button {
                repository.toggleWatchlist(asset.symbol)
            } label: {
                Label(inWatchlist ? "Quitar de watchlist" : "Agregar a watchlist",
                      systemImage: inWatchlist ? "star.slash" : "star")
            }
            .buttonStyle(PrimaryButtonStyle(color: Theme.accent, filled: false))

            Button {
                showNewAlert = true
            } label: {
                Label("Crear alerta", systemImage: "bell.badge")
            }
            .buttonStyle(PrimaryButtonStyle())
        }
    }

    // MARK: - Datos

    private func loadCandles() async {
        isLoading = true
        defer { isLoading = false }

        if !market.state.isSimulated {
            do {
                let result = try await BinanceREST.klines(symbol: asset.symbol, range: range)
                candles = result
                usingLocalData = false
                return
            } catch {
                // Sin conexión: se usa el historial local.
            }
        }

        let since = Date().addingTimeInterval(-range.seconds)
        let records = repository.fetchHistory(symbol: asset.symbol, since: since, limit: 1_000, ascending: true)
        candles = records.compactMap { record in
            guard let date = record.fecha else { return nil }
            return Candle(date: date, open: record.precio, high: record.precio,
                          low: record.precio, close: record.precio)
        }
        usingLocalData = true
    }
}
