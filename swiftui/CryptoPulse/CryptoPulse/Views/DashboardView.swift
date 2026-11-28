import SwiftUI

struct DashboardView: View {
    @EnvironmentObject private var market: MarketService

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    HStack {
                        ConnectionBadge(state: market.state)
                        Spacer()
                        Text("\(Int(market.eventsPerSecond)) act./s")
                            .font(.caption)
                            .monospacedDigit()
                            .foregroundColor(.secondary)
                    }

                    Text("Market Watch")
                        .font(.title3.weight(.bold))

                    LazyVStack(spacing: 10) {
                        ForEach(Asset.catalog) { asset in
                            NavigationLink(value: asset) {
                                AssetRow(asset: asset)
                            }
                            .buttonStyle(.plain)
                        }
                    }

                    Text("Fuente: API pública de Binance (WebSocket). Precios en USDT.")
                        .font(.caption2)
                        .foregroundColor(.secondary)
                        .padding(.top, 4)
                }
                .padding()
            }
            .background(Theme.background.ignoresSafeArea())
            .navigationTitle("CryptoPulse")
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    NavigationLink {
                        HistoryView(initialSymbol: nil)
                    } label: {
                        Image(systemName: "clock.arrow.circlepath")
                    }
                }
            }
            .navigationDestination(for: Asset.self) { asset in
                AssetDetailView(asset: asset)
            }
            .refreshable {
                market.restart()
            }
        }
    }
}

struct AssetRow: View {
    let asset: Asset
    @EnvironmentObject private var market: MarketService
    @EnvironmentObject private var repository: DataRepository

    var body: some View {
        let ticker = market.tickers[asset.symbol]
        HStack(spacing: 12) {
            AssetIcon(asset: asset)

            VStack(alignment: .leading, spacing: 2) {
                Text(asset.name)
                    .font(.subheadline.weight(.semibold))
                    .lineLimit(1)
                Text(asset.symbol)
                    .font(.caption)
                    .foregroundColor(.secondary)
            }
            .frame(width: 92, alignment: .leading)

            SparklineView(values: market.sparklines[asset.symbol] ?? [])
                .frame(height: 30)
                .frame(maxWidth: .infinity)

            VStack(alignment: .trailing, spacing: 4) {
                if let ticker = ticker {
                    Text(repository.format(ticker.price, eurRate: market.eurRate))
                        .font(.subheadline.weight(.semibold))
                        .monospacedDigit()
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                    Text(PriceFormatter.percent(ticker.changePercent))
                        .font(.caption.weight(.semibold))
                        .monospacedDigit()
                        .foregroundColor(Theme.changeColor(ticker.changePercent))
                } else {
                    ProgressView()
                        .scaleEffect(0.8)
                }
            }
            .frame(width: 100, alignment: .trailing)
        }
        .cardStyle(padding: 12)
        .contentShape(Rectangle())
    }
}
