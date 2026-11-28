import SwiftUI

/// Formulario "Nueva alerta" con validación del precio meta.
struct NewAlertView: View {
    let preselected: Asset?

    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var repository: DataRepository
    @EnvironmentObject private var market: MarketService

    @State private var symbol: String
    @State private var condition: AlertCondition = .above
    @State private var priceText = ""
    @State private var errorMessage: String?
    @FocusState private var priceFocused: Bool

    init(preselected: Asset?) {
        self.preselected = preselected
        _symbol = State(initialValue: preselected?.symbol ?? "BTC")
    }

    private var asset: Asset? { Asset.find(symbol) }
    private var currentPrice: Double? { market.tickers[symbol]?.price }

    /// Aviso (no bloquea) cuando la alerta se dispararía de inmediato.
    private var immediateWarning: String? {
        guard let target = PriceFormatter.parse(priceText), let current = currentPrice, target > 0 else { return nil }
        if condition == .above && current >= target {
            return "El precio actual ya está por encima de esa meta: la alerta se disparará de inmediato."
        }
        if condition == .below && current <= target {
            return "El precio actual ya está por debajo de esa meta: la alerta se disparará de inmediato."
        }
        return nil
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    assetField
                    conditionField
                    priceField
                    if let warning = immediateWarning {
                        Label(warning, systemImage: "exclamationmark.triangle.fill")
                            .font(.caption)
                            .foregroundColor(.orange)
                    }
                    Button("Crear alerta", action: save)
                        .buttonStyle(PrimaryButtonStyle())
                        .padding(.top, 8)
                }
                .padding()
            }
            .background(Theme.background.ignoresSafeArea())
            .navigationTitle("Nueva alerta")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancelar") { dismiss() }
                }
                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()
                    Button("Listo") { priceFocused = false }
                }
            }
        }
        .presentationDetents([.large])
    }

    // MARK: - Campos

    private var assetField: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Activo").font(.subheadline.weight(.semibold))
            HStack(spacing: 12) {
                if let asset = asset {
                    AssetIcon(asset: asset, size: 36)
                }
                if preselected == nil {
                    Picker("Activo", selection: $symbol) {
                        ForEach(Asset.catalog) { item in
                            Text("\(item.name) (\(item.symbol))").tag(item.symbol)
                        }
                    }
                    .pickerStyle(.menu)
                } else {
                    Text("\(asset?.name ?? symbol) (\(symbol))")
                        .font(.body.weight(.medium))
                }
                Spacer()
            }
            .cardStyle(padding: 12)

            if let current = currentPrice {
                Text("Precio actual: \(PriceFormatter.usd(current))")
                    .font(.caption)
                    .foregroundColor(.secondary)
                    .monospacedDigit()
            }
        }
    }

    private var conditionField: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Condición").font(.subheadline.weight(.semibold))
            Picker("Condición", selection: $condition) {
                ForEach(AlertCondition.allCases) { item in
                    Text(item.pickerLabel).tag(item)
                }
            }
            .pickerStyle(.segmented)
            Text("Avisarme cuando el precio \(condition == .above ? "suba hasta o por encima de" : "baje hasta o por debajo de") la meta.")
                .font(.caption)
                .foregroundColor(.secondary)
        }
    }

    private var priceField: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("Precio meta (USD)").font(.subheadline.weight(.semibold))
                Spacer()
                if let current = currentPrice {
                    Button("Usar precio actual") {
                        priceText = String(format: current >= 1 ? "%.2f" : "%.6f", current)
                        errorMessage = nil
                    }
                    .font(.caption.weight(.semibold))
                }
            }
            HStack {
                Text("$").foregroundColor(.secondary)
                TextField("0.00", text: $priceText)
                    .keyboardType(.decimalPad)
                    .focused($priceFocused)
                    .monospacedDigit()
            }
            .padding(14)
            .background(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(Theme.card)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .stroke(errorMessage == nil ? Theme.cardBorder : Theme.negative,
                            lineWidth: errorMessage == nil ? 1 : 2)
            )
            .onChange(of: priceText) { _ in
                if errorMessage != nil { errorMessage = nil }
            }

            if let message = errorMessage {
                Label(message, systemImage: "exclamationmark.circle.fill")
                    .font(.caption)
                    .foregroundColor(Theme.negative)
            }
        }
    }

    // MARK: - Guardar

    private func save() {
        guard let value = PriceFormatter.parse(priceText), value > 0 else {
            errorMessage = "Ingresa un precio válido"
            return
        }
        repository.createAlert(symbol: symbol, target: value, condition: condition)
        if repository.notificacionesActivas {
            NotificationManager.shared.requestAuthorization()
        }
        dismiss()
    }
}
