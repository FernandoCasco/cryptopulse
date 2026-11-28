import SwiftUI

struct SettingsView: View {
    @EnvironmentObject private var repository: DataRepository

    @State private var historyCount = 0
    @State private var confirmDelete = false
    @State private var showPermissionAlert = false

    private let intervals: [Int] = [10, 30, 60, 300]
    private let team = [
        "Miguel Garay José Ricardo",
        "Orellana Zelaya Aristides Antonio",
        "Pérez Casco Fernando Miguel",
        "Vicente Beltan Mario Ernesto"
    ]

    var body: some View {
        NavigationStack {
            Form {
                Section("Perfil") {
                    TextField("Nombre", text: $repository.nombreUsuario)
                }

                Section("Preferencias") {
                    Toggle("Notificaciones de alertas", isOn: $repository.notificacionesActivas)
                        .onChange(of: repository.notificacionesActivas) { enabled in
                            guard enabled else { return }
                            NotificationManager.shared.requestAuthorization { granted in
                                if !granted {
                                    repository.notificacionesActivas = false
                                    showPermissionAlert = true
                                }
                            }
                        }

                    Picker("Moneda de referencia", selection: $repository.monedaReferencia) {
                        Text("Dólar (USD)").tag("USD")
                        Text("Euro (EUR)").tag("EUR")
                    }

                    Picker("Tema", selection: $repository.tema) {
                        Text("Oscuro").tag("oscuro")
                        Text("Claro").tag("claro")
                        Text("Según el sistema").tag("sistema")
                    }
                }

                Section {
                    Picker("Guardar precio cada", selection: $repository.intervaloGuardado) {
                        ForEach(intervals, id: \.self) { seconds in
                            Text(seconds >= 60 ? "\(seconds / 60) min" : "\(seconds) s").tag(seconds)
                        }
                    }

                    ConnectionControls()

                    HStack {
                        Text("Registros en historial")
                        Spacer()
                        Text("\(historyCount)")
                            .foregroundColor(.secondary)
                            .monospacedDigit()
                    }

                    Button("Borrar historial de precios", role: .destructive) {
                        confirmDelete = true
                    }
                } header: {
                    Text("Datos")
                } footer: {
                    Text("Los precios, la watchlist, las alertas y las mediciones se guardan en el dispositivo con Core Data. Las alertas siempre se configuran en USD.")
                }

                Section("Acerca de") {
                    LabeledContent("Aplicación", value: "CryptoPulse 1.0")
                    LabeledContent("Asignatura", value: "Diseño de la Plataforma WEB — ETPS4")
                    LabeledContent("Universidad", value: "UTEC")
                    LabeledContent("Ciclo", value: "02-2026")
                    LabeledContent("Catedrático", value: "Ing. José Orlando Girón Barrera")
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Proyecto")
                        Text("Análisis Comparativo del Desarrollo Nativo con SwiftUI vs. Multiplataforma (React Native/Flutter) para Aplicaciones iOS")
                            .font(.caption)
                            .foregroundColor(.secondary)
                    }
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Equipo")
                        ForEach(team, id: \.self) { member in
                            Text(member)
                                .font(.caption)
                                .foregroundColor(.secondary)
                        }
                    }
                    LabeledContent("Datos de mercado", value: "API pública de Binance")
                }
            }
            .navigationTitle("Ajustes")
            .onAppear { historyCount = repository.historyCount() }
            .confirmationDialog("¿Borrar todo el historial de precios?",
                                isPresented: $confirmDelete,
                                titleVisibility: .visible) {
                Button("Borrar historial", role: .destructive) {
                    repository.deleteAllHistory()
                    historyCount = repository.historyCount()
                }
            }
            .alert("Permiso de notificaciones", isPresented: $showPermissionAlert) {
                Button("Entendido", role: .cancel) { }
            } message: {
                Text("Para recibir avisos, permite las notificaciones de CryptoPulse en Ajustes del iPhone.")
            }
        }
    }
}

/// Controles de conexión separados para que solo esta parte se actualice con cada precio.
private struct ConnectionControls: View {
    @EnvironmentObject private var repository: DataRepository
    @EnvironmentObject private var market: MarketService

    var body: some View {
        Group {
            Toggle("Usar datos simulados", isOn: $repository.modoSimulacion)
                .onChange(of: repository.modoSimulacion) { _ in
                    market.restart()
                }

            HStack {
                Text("Estado de conexión")
                Spacer()
                ConnectionBadge(state: market.state)
            }

            Button("Reconectar") {
                market.restart()
            }
        }
    }
}
