import Charts
import SwiftUI

/// Módulo de Análisis Comparativo: mide el rendimiento real de esta app en SwiftUI y lo compara
/// con las mediciones que el equipo registre de las versiones en Flutter y React Native.
struct ComparativeAnalysisView: View {
    @EnvironmentObject private var repository: DataRepository
    @EnvironmentObject private var market: MarketService
    @EnvironmentObject private var performance: PerformanceMonitor

    @State private var rate: Double = 30
    @State private var duration: Double = 30
    @State private var showExternalForm = false
    @State private var lastResultText: String?

    private let technologies = ["SwiftUI", "Flutter", "React Native"]
    private let rates: [Double] = [0, 10, 30, 60]
    private let durations: [Double] = [15, 30, 60]

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    headerCard
                    liveMonitorCard
                    stressTestCard
                    comparisonCard
                    measurementsList
                    conclusionCard
                }
                .padding()
            }
            .background(Theme.background.ignoresSafeArea())
            .navigationTitle("Análisis")
            .sheet(isPresented: $showExternalForm) {
                ExternalMeasurementView()
                    .environmentObject(repository)
            }
        }
        .tint(Theme.analysis)
    }

    // MARK: - Tarjetas

    private var headerCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("SwiftUI vs React Native / Flutter")
                .font(.title3.weight(.bold))
            Text("Mide los cuadros por segundo (FPS) y los cuadros con retraso (jank) mientras la app procesa precios en tiempo real.")
                .font(.subheadline)
                .foregroundColor(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .background(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(LinearGradient(colors: [Theme.analysis.opacity(0.35), Theme.analysis.opacity(0.08)],
                                     startPoint: .topLeading, endPoint: .bottomTrailing))
        )
    }

    private var liveMonitorCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Monitor en vivo").font(.headline)
            HStack(spacing: 10) {
                StatTile(title: "FPS actual",
                         value: "\(Int(performance.currentFPS.rounded())) / \(performance.maximumFPS)",
                         tint: Theme.analysis)
                StatTile(title: "Actualizaciones/s",
                         value: "\(Int(market.eventsPerSecond))")
            }
            Toggle("Mostrar medidor flotante en toda la app", isOn: $performance.showHUD)
                .font(.subheadline)
            Text("Fuente de datos: \(market.state.label)")
                .font(.caption)
                .foregroundColor(.secondary)
        }
        .cardStyle()
    }

    private var stressTestCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Prueba de rendimiento").font(.headline)

            Text("Frecuencia por activo")
                .font(.caption)
                .foregroundColor(.secondary)
            Picker("Frecuencia", selection: $rate) {
                ForEach(rates, id: \.self) { value in
                    Text(value == 0 ? "En vivo" : "\(Int(value)) Hz").tag(value)
                }
            }
            .pickerStyle(.segmented)
            .disabled(performance.isRecording)

            Text("Duración")
                .font(.caption)
                .foregroundColor(.secondary)
            Picker("Duración", selection: $duration) {
                ForEach(durations, id: \.self) { value in
                    Text("\(Int(value)) s").tag(value)
                }
            }
            .pickerStyle(.segmented)
            .disabled(performance.isRecording)

            Text(rate > 0
                 ? "Carga simulada: \(Int(rate * Double(Asset.catalog.count))) actualizaciones por segundo (\(Asset.catalog.count) activos × \(Int(rate)) Hz)."
                 : "Usa los datos reales que llegan de Binance (aprox. 1 actualización por segundo por activo).")
                .font(.caption)
                .foregroundColor(.secondary)

            if performance.isRecording {
                ProgressView(value: performance.progress)
                    .tint(Theme.analysis)
                Text("Midiendo… Puedes ir a la pestaña Inicio para medir el Dashboard mientras se actualiza.")
                    .font(.caption)
                    .foregroundColor(.secondary)
                Button("Cancelar prueba") { cancelTest() }
                    .buttonStyle(PrimaryButtonStyle(color: Theme.negative, filled: false))
            } else {
                Button {
                    startTest()
                } label: {
                    Label("Iniciar prueba", systemImage: "play.fill")
                }
                .buttonStyle(PrimaryButtonStyle(color: Theme.analysis))
            }

            if let text = lastResultText {
                Text(text)
                    .font(.subheadline.weight(.medium))
                    .foregroundColor(Theme.positive)
            }
        }
        .cardStyle()
    }

    private struct ComparisonPoint: Identifiable {
        let technology: String
        let averageFPS: Double
        let jank: Double
        var id: String { technology }
    }

    private var comparisonPoints: [ComparisonPoint] {
        technologies.compactMap { tech in
            guard let measurement = repository.latestMeasurement(for: tech) else { return nil }
            return ComparisonPoint(technology: tech,
                                   averageFPS: measurement.fpsPromedio,
                                   jank: measurement.jankPorcentaje)
        }
    }

    private func color(for technology: String) -> Color {
        switch technology {
        case "SwiftUI": return Theme.analysis
        case "Flutter": return Color(hex: 0x02569B)
        default: return Color(hex: 0x61DAFB)
        }
    }

    private var comparisonCard: some View {
        let points = comparisonPoints
        let missing = technologies.filter { tech in !points.contains { $0.technology == tech } }

        return VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("FPS promedio por tecnología").font(.headline)
                Spacer()
                Button {
                    showExternalForm = true
                } label: {
                    Image(systemName: "plus.circle.fill")
                        .font(.title3)
                }
                .accessibilityLabel("Registrar medición")
            }

            if points.isEmpty {
                EmptyStateView(icon: "chart.bar",
                               title: "Sin mediciones todavía",
                               message: "Ejecuta una prueba para medir SwiftUI y registra con + los resultados de Flutter y React Native.")
            } else {
                Chart(points) { point in
                    BarMark(x: .value("Tecnología", point.technology),
                            y: .value("FPS", point.averageFPS))
                        .foregroundStyle(color(for: point.technology))
                        .annotation(position: .top) {
                            Text(PriceFormatter.decimal(point.averageFPS))
                                .font(.caption.weight(.bold))
                        }
                }
                .chartYScale(domain: 0...Double(max(60, performance.maximumFPS)))
                .frame(height: 200)

                ForEach(points) { point in
                    HStack {
                        Circle().fill(color(for: point.technology)).frame(width: 10, height: 10)
                        Text(point.technology).font(.subheadline)
                        Spacer()
                        Text("Jank: \(PriceFormatter.decimal(point.jank))%")
                            .font(.caption)
                            .monospacedDigit()
                            .foregroundColor(.secondary)
                    }
                }
            }

            if !missing.isEmpty {
                Text("Sin medición registrada: \(missing.joined(separator: ", ")).")
                    .font(.caption)
                    .foregroundColor(.secondary)
            }
        }
        .cardStyle()
    }

    private static let dateFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "es_SV")
        formatter.dateStyle = .short
        formatter.timeStyle = .short
        return formatter
    }()

    private var measurementsList: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Mediciones guardadas").font(.headline)
            if repository.mediciones.isEmpty {
                Text("Aquí aparecerán las pruebas guardadas en Core Data.")
                    .font(.caption)
                    .foregroundColor(.secondary)
            }
            ForEach(repository.mediciones.prefix(10), id: \.objectID) { measurement in
                VStack(alignment: .leading, spacing: 4) {
                    HStack {
                        Text(measurement.tecnologia ?? "-")
                            .font(.subheadline.weight(.semibold))
                            .foregroundColor(color(for: measurement.tecnologia ?? ""))
                        Spacer()
                        Text(Self.dateFormatter.string(from: measurement.fecha ?? Date()))
                            .font(.caption)
                            .foregroundColor(.secondary)
                    }
                    Text("Prom. \(PriceFormatter.decimal(measurement.fpsPromedio)) FPS · Mín. \(PriceFormatter.decimal(measurement.fpsMinimo)) FPS · Jank \(PriceFormatter.decimal(measurement.jankPorcentaje))% · \(Int(measurement.eventosPorSegundo)) ev/s")
                        .font(.caption)
                        .monospacedDigit()
                    Text([measurement.entorno, measurement.notas].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · "))
                        .font(.caption2)
                        .foregroundColor(.secondary)
                }
                .padding(.vertical, 6)
                .contextMenu {
                    Button(role: .destructive) {
                        repository.deleteMeasurement(measurement)
                    } label: {
                        Label("Eliminar medición", systemImage: "trash")
                    }
                }
                Divider()
            }
        }
        .cardStyle()
    }

    private var conclusionCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Cómo leer estos resultados").font(.headline)
            Text("SwiftUI dibuja la interfaz con los componentes nativos de iOS, sin una capa intermedia de renderizado (Flutter) ni un puente con JavaScript (React Native). Para que la comparación sea justa, las tres versiones deben medirse en el mismo equipo, con la misma carga de actualizaciones y la misma duración. Las mediciones hechas en el simulador dentro de una máquina virtual sirven para comparar entre sí, pero no representan el rendimiento de un iPhone real.")
                .font(.subheadline)
                .foregroundColor(.secondary)
        }
        .cardStyle()
    }

    // MARK: - Prueba

    private func startTest() {
        lastResultText = nil
        let selectedRate = rate
        let eventsAtStart = market.totalEvents
        if selectedRate > 0 {
            market.beginStressTest(rate: selectedRate)
        }
        performance.startRecording(duration: duration) { result in
            let events = result.duration > 0 ? Double(market.totalEvents - eventsAtStart) / result.duration : 0
            if selectedRate > 0 {
                market.endStressTest()
            }
            let notes = selectedRate > 0
                ? "Carga simulada \(Int(selectedRate)) Hz por activo"
                : "Datos en vivo de Binance"
            repository.addMeasurement(technology: "SwiftUI",
                                      averageFPS: result.averageFPS,
                                      minimumFPS: result.minimumFPS,
                                      jankPercent: result.jankPercent,
                                      eventsPerSecond: events,
                                      duration: result.duration,
                                      environment: PerformanceMonitor.environmentDescription,
                                      notes: notes)
            lastResultText = "Prueba guardada: \(PriceFormatter.decimal(result.averageFPS)) FPS promedio, \(PriceFormatter.decimal(result.jankPercent))% de jank."
        }
    }

    private func cancelTest() {
        performance.cancelRecording()
        if rate > 0 {
            market.endStressTest()
        }
    }
}

/// Formulario para registrar mediciones hechas con las versiones en Flutter o React Native.
struct ExternalMeasurementView: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var repository: DataRepository

    @State private var technology = "Flutter"
    @State private var averageText = ""
    @State private var minimumText = ""
    @State private var jankText = ""
    @State private var eventsText = ""
    @State private var environment = "Simulador iOS"
    @State private var notes = ""
    @State private var errorMessage: String?

    var body: some View {
        NavigationStack {
            Form {
                Section("Tecnología") {
                    Picker("Tecnología", selection: $technology) {
                        Text("SwiftUI").tag("SwiftUI")
                        Text("Flutter").tag("Flutter")
                        Text("React Native").tag("React Native")
                    }
                    .pickerStyle(.segmented)
                }
                Section("Resultados") {
                    numberField("FPS promedio *", text: $averageText)
                    numberField("FPS mínimo", text: $minimumText)
                    numberField("Jank (%)", text: $jankText)
                    numberField("Actualizaciones por segundo", text: $eventsText)
                }
                Section("Contexto") {
                    TextField("Entorno (ej. Simulador iPhone 14)", text: $environment)
                    TextField("Notas (herramienta usada, carga, etc.)", text: $notes)
                }
                if let message = errorMessage {
                    Section {
                        Label(message, systemImage: "exclamationmark.circle.fill")
                            .foregroundColor(Theme.negative)
                    }
                }
            }
            .navigationTitle("Registrar medición")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancelar") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Guardar", action: save)
                }
            }
        }
    }

    private func numberField(_ title: String, text: Binding<String>) -> some View {
        HStack {
            Text(title)
            Spacer()
            TextField("0", text: text)
                .keyboardType(.decimalPad)
                .multilineTextAlignment(.trailing)
                .frame(maxWidth: 110)
        }
    }

    private func save() {
        guard let average = PriceFormatter.parse(averageText), average > 0, average <= 240 else {
            errorMessage = "Ingresa un FPS promedio válido (entre 1 y 240)."
            return
        }
        let minimum = PriceFormatter.parse(minimumText) ?? average
        let jank = PriceFormatter.parse(jankText) ?? 0
        guard (0...100).contains(jank) else {
            errorMessage = "El jank debe estar entre 0 y 100 %."
            return
        }
        repository.addMeasurement(technology: technology,
                                  averageFPS: average,
                                  minimumFPS: minimum,
                                  jankPercent: jank,
                                  eventsPerSecond: PriceFormatter.parse(eventsText) ?? 0,
                                  duration: 0,
                                  environment: environment,
                                  notes: notes.isEmpty ? "Registrada manualmente" : notes)
        dismiss()
    }
}
