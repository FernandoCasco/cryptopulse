import SwiftUI

/// Historial de precios guardado localmente con Core Data (consultable sin conexión).
struct HistoryView: View {
    let initialSymbol: String?

    @EnvironmentObject private var repository: DataRepository

    @State private var filter: String?
    @State private var records: [HistorialPrecio] = []
    @State private var total = 0
    @State private var confirmDelete = false
    @State private var didSetInitialFilter = false

    private struct DayGroup: Identifiable {
        let day: Date
        let items: [HistorialPrecio]
        var id: Date { day }
    }

    private static let dayFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "es_SV")
        formatter.dateFormat = "EEEE d 'de' MMMM yyyy"
        return formatter
    }()

    private static let timeFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "es_SV")
        formatter.dateFormat = "HH:mm:ss"
        return formatter
    }()

    private var groups: [DayGroup] {
        let calendar = Calendar.current
        let grouped = Dictionary(grouping: records) { record in
            calendar.startOfDay(for: record.fecha ?? Date.distantPast)
        }
        return grouped
            .map { DayGroup(day: $0.key, items: $0.value) }
            .sorted { $0.day > $1.day }
    }

    var body: some View {
        List {
            Section {
                HStack(spacing: 12) {
                    Image(systemName: "internaldrive.fill")
                        .font(.title3)
                        .foregroundColor(Theme.positive)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Disponible sin conexión")
                            .font(.subheadline.weight(.semibold))
                        Text("\(total) registros guardados en el dispositivo · se guarda un precio cada \(intervalText)")
                            .font(.caption)
                            .foregroundColor(.secondary)
                    }
                }
                .padding(.vertical, 4)

                Picker("Activo", selection: $filter) {
                    Text("Todos").tag(String?.none)
                    ForEach(Asset.catalog) { asset in
                        Text(asset.name).tag(String?.some(asset.symbol))
                    }
                }
            }
            .listRowBackground(Theme.card)

            if records.isEmpty {
                EmptyStateView(icon: "clock",
                               title: "Aún no hay registros",
                               message: "Los precios se guardan automáticamente mientras la app recibe datos.")
                    .listRowBackground(Color.clear)
            }

            ForEach(groups) { group in
                Section(Self.dayFormatter.string(from: group.day).capitalized) {
                    ForEach(group.items, id: \.objectID) { record in
                        HistoryRow(record: record, timeText: Self.timeFormatter.string(from: record.fecha ?? Date()))
                    }
                }
                .listRowBackground(Theme.card)
            }
        }
        .scrollContentBackground(.hidden)
        .background(Theme.background.ignoresSafeArea())
        .navigationTitle("Historial")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .navigationBarTrailing) {
                Button(role: .destructive) {
                    confirmDelete = true
                } label: {
                    Image(systemName: "trash")
                }
                .disabled(total == 0)
            }
        }
        .confirmationDialog("¿Borrar todo el historial de precios?",
                            isPresented: $confirmDelete,
                            titleVisibility: .visible) {
            Button("Borrar historial", role: .destructive) {
                repository.deleteAllHistory()
                load()
            }
        }
        .onAppear {
            if !didSetInitialFilter {
                filter = initialSymbol
                didSetInitialFilter = true
            }
            load()
        }
        .onChange(of: filter) { _ in load() }
        .refreshable { load() }
    }

    private var intervalText: String {
        let seconds = repository.intervaloGuardado
        return seconds >= 60 ? "\(seconds / 60) min" : "\(seconds) s"
    }

    private func load() {
        records = repository.fetchHistory(symbol: filter, limit: 500)
        total = repository.historyCount(symbol: filter)
    }
}

private struct HistoryRow: View {
    let record: HistorialPrecio
    let timeText: String

    var body: some View {
        HStack(spacing: 12) {
            if let asset = Asset.find(record.simbolo) {
                AssetIcon(asset: asset, size: 30)
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(record.simbolo ?? "-")
                    .font(.subheadline.weight(.semibold))
                HStack(spacing: 6) {
                    Text(timeText)
                    if record.fuente == "simulado" {
                        Text("SIMULADO")
                            .font(.caption2.weight(.bold))
                            .foregroundColor(Theme.analysis)
                    }
                }
                .font(.caption)
                .foregroundColor(.secondary)
            }
            Spacer()
            VStack(alignment: .trailing, spacing: 2) {
                Text(PriceFormatter.usd(record.precio))
                    .font(.subheadline.weight(.semibold))
                    .monospacedDigit()
                Text(PriceFormatter.percent(record.variacion24h))
                    .font(.caption)
                    .monospacedDigit()
                    .foregroundColor(Theme.changeColor(record.variacion24h))
            }
        }
    }
}
