import SwiftUI

struct AlertsView: View {
    @EnvironmentObject private var repository: DataRepository
    @EnvironmentObject private var market: MarketService
    @State private var showNewAlert = false

    private var active: [Alerta] { repository.alertas.filter { $0.activa && !$0.disparada } }
    private var paused: [Alerta] { repository.alertas.filter { !$0.activa && !$0.disparada } }
    private var triggered: [Alerta] { repository.alertas.filter { $0.disparada } }

    var body: some View {
        NavigationStack {
            ZStack(alignment: .bottomTrailing) {
                List {
                    if repository.alertas.isEmpty {
                        EmptyStateView(icon: "bell",
                                       title: "No tienes alertas",
                                       message: "Toca + para avisarte cuando un activo llegue al precio que elijas.")
                            .listRowBackground(Color.clear)
                    }
                    section("Activas", alerts: active)
                    section("Pausadas", alerts: paused)
                    section("Disparadas", alerts: triggered)
                }
                .scrollContentBackground(.hidden)

                Button {
                    showNewAlert = true
                } label: {
                    Image(systemName: "plus")
                        .font(.title2.weight(.bold))
                        .foregroundColor(.white)
                        .frame(width: 58, height: 58)
                        .background(Circle().fill(Theme.accent))
                        .shadow(color: Theme.accent.opacity(0.4), radius: 10, y: 4)
                }
                .padding(20)
                .accessibilityLabel("Nueva alerta")
            }
            .background(Theme.background.ignoresSafeArea())
            .navigationTitle("Alertas")
            .sheet(isPresented: $showNewAlert) {
                NewAlertView(preselected: nil)
                    .environmentObject(repository)
                    .environmentObject(market)
            }
        }
    }

    @ViewBuilder
    private func section(_ title: String, alerts: [Alerta]) -> some View {
        if !alerts.isEmpty {
            Section(title) {
                ForEach(alerts, id: \.objectID) { alert in
                    AlertRow(alert: alert)
                        .swipeActions {
                            Button(role: .destructive) {
                                repository.deleteAlert(alert)
                            } label: {
                                Label("Eliminar", systemImage: "trash")
                            }
                        }
                }
            }
            .listRowBackground(Theme.card)
        }
    }
}

private struct AlertRow: View {
    let alert: Alerta
    @EnvironmentObject private var repository: DataRepository
    @EnvironmentObject private var market: MarketService

    private static let dateFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "es_SV")
        formatter.dateStyle = .medium
        formatter.timeStyle = .short
        return formatter
    }()

    var body: some View {
        let asset = Asset.find(alert.simbolo)
        let condition = alert.conditionValue
        HStack(spacing: 12) {
            if let asset = asset {
                AssetIcon(asset: asset, size: 36)
            }
            VStack(alignment: .leading, spacing: 3) {
                Text(asset?.name ?? (alert.simbolo ?? "-"))
                    .font(.subheadline.weight(.semibold))
                HStack(spacing: 4) {
                    Image(systemName: condition.icon)
                    Text("\(condition.shortLabel) \(PriceFormatter.usd(alert.precioObjetivo))")
                }
                .font(.caption)
                .foregroundColor(condition == .above ? Theme.positive : Theme.negative)

                if alert.disparada, let date = alert.fechaDisparo {
                    Text("Se disparó el \(Self.dateFormatter.string(from: date)) a \(PriceFormatter.usd(alert.precioDisparo))")
                        .font(.caption2)
                        .foregroundColor(.orange)
                } else if let price = market.tickers[alert.simbolo ?? ""]?.price {
                    Text("Precio actual: \(PriceFormatter.usd(price))")
                        .font(.caption2)
                        .foregroundColor(.secondary)
                        .monospacedDigit()
                }
            }
            Spacer()
            Toggle("", isOn: Binding(
                get: { alert.activa },
                set: { repository.setActive(alert, $0) }
            ))
            .labelsHidden()
            .tint(Theme.accent)
        }
        .padding(.vertical, 4)
    }
}
