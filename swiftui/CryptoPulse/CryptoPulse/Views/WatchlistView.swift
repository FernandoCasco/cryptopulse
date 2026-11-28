import SwiftUI

struct WatchlistView: View {
    @EnvironmentObject private var repository: DataRepository
    @EnvironmentObject private var market: MarketService
    @State private var query = ""

    private var searchResults: [Asset] {
        let text = query.trimmingCharacters(in: .whitespaces).lowercased()
        guard !text.isEmpty else { return [] }
        return Asset.catalog.filter {
            $0.name.lowercased().contains(text) || $0.symbol.lowercased().contains(text)
        }
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    HStack {
                        Image(systemName: "magnifyingglass")
                            .foregroundColor(.secondary)
                        TextField("Buscar activo para agregar (ej. BTC, Solana)", text: $query)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                        if !query.isEmpty {
                            Button {
                                query = ""
                            } label: {
                                Image(systemName: "xmark.circle.fill")
                                    .foregroundColor(.secondary)
                            }
                            .buttonStyle(.plain)
                        }
                    }

                    ForEach(searchResults) { asset in
                        SearchResultRow(asset: asset)
                    }

                    if !query.isEmpty && searchResults.isEmpty {
                        Text("No se encontró \"\(query)\" en el catálogo.")
                            .font(.footnote)
                            .foregroundColor(.secondary)
                    }
                }
                .listRowBackground(Theme.card)

                Section("Mis activos (\(repository.watchlist.count))") {
                    if repository.watchlist.isEmpty {
                        EmptyStateView(icon: "star",
                                       title: "Tu watchlist está vacía",
                                       message: "Busca un activo arriba o agrégalo desde su pantalla de detalle.")
                    } else {
                        ForEach(repository.watchlist, id: \.objectID) { item in
                            if let asset = Asset.find(item.simbolo) {
                                NavigationLink(value: asset) {
                                    WatchlistRow(asset: asset)
                                }
                            }
                        }
                        .onDelete { offsets in
                            repository.deleteWatchlist(at: offsets)
                        }
                        .onMove { source, destination in
                            repository.moveWatchlist(from: source, to: destination)
                        }
                    }
                }
                .listRowBackground(Theme.card)
            }
            .scrollContentBackground(.hidden)
            .background(Theme.background.ignoresSafeArea())
            .navigationTitle("Watchlist")
            .toolbar {
                if !repository.watchlist.isEmpty {
                    EditButton()
                }
            }
            .navigationDestination(for: Asset.self) { asset in
                AssetDetailView(asset: asset)
            }
        }
    }
}

private struct SearchResultRow: View {
    let asset: Asset
    @EnvironmentObject private var repository: DataRepository

    var body: some View {
        let added = repository.isInWatchlist(asset.symbol)
        HStack(spacing: 12) {
            AssetIcon(asset: asset, size: 32)
            VStack(alignment: .leading) {
                Text(asset.name).font(.subheadline.weight(.semibold))
                Text(asset.symbol).font(.caption).foregroundColor(.secondary)
            }
            Spacer()
            Button {
                repository.toggleWatchlist(asset.symbol)
            } label: {
                Image(systemName: added ? "checkmark.circle.fill" : "plus.circle.fill")
                    .font(.title2)
                    .foregroundColor(added ? Theme.positive : Theme.accent)
            }
            .buttonStyle(.plain)
        }
    }
}

private struct WatchlistRow: View {
    let asset: Asset
    @EnvironmentObject private var market: MarketService
    @EnvironmentObject private var repository: DataRepository

    var body: some View {
        let ticker = market.tickers[asset.symbol]
        HStack(spacing: 12) {
            AssetIcon(asset: asset)
            VStack(alignment: .leading, spacing: 2) {
                Text(asset.name).font(.subheadline.weight(.semibold))
                Text(asset.symbol).font(.caption).foregroundColor(.secondary)
            }
            Spacer()
            VStack(alignment: .trailing, spacing: 4) {
                if let ticker = ticker {
                    Text(repository.format(ticker.price, eurRate: market.eurRate))
                        .font(.subheadline.weight(.semibold))
                        .monospacedDigit()
                    ChangeBadge(value: ticker.changePercent)
                } else {
                    ProgressView().scaleEffect(0.8)
                }
            }
        }
        .padding(.vertical, 4)
    }
}
