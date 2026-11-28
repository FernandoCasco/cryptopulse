import CoreData
import SwiftUI

/// Capa de acceso a datos: todas las lecturas y escrituras a Core Data pasan por aquí.
final class DataRepository: ObservableObject {
    let context: NSManagedObjectContext

    private(set) var usuario: Usuario!
    private(set) var configuracion: ConfiguracionUsuario!

    @Published private(set) var watchlist: [WatchlistItem] = []
    @Published private(set) var alertas: [Alerta] = []
    @Published private(set) var mediciones: [MedicionRendimiento] = []

    // Espejos publicados de la configuración (ConfiguracionUsuario).
    @Published var nombreUsuario: String = "" {
        didSet { usuario.nombre = nombreUsuario; save() }
    }
    @Published var tema: String = "oscuro" {
        didSet { configuracion.tema = tema; save() }
    }
    @Published var monedaReferencia: String = "USD" {
        didSet { configuracion.monedaReferencia = monedaReferencia; save() }
    }
    @Published var notificacionesActivas: Bool = true {
        didSet { configuracion.notificacionesActivas = notificacionesActivas; save() }
    }
    @Published var intervaloGuardado: Int = 30 {
        didSet { configuracion.intervaloGuardado = Int32(intervaloGuardado); save() }
    }
    @Published var modoSimulacion: Bool = false {
        didSet { configuracion.modoSimulacion = modoSimulacion; save() }
    }

    var colorScheme: ColorScheme? {
        switch tema {
        case "claro": return .light
        case "sistema": return nil
        default: return .dark
        }
    }

    init(context: NSManagedObjectContext) {
        self.context = context

        let user = Self.fetchOrCreateUser(in: context)
        usuario = user
        configuracion = user.configuracion

        nombreUsuario = user.nombre ?? "Usuario"
        tema = configuracion.tema ?? "oscuro"
        monedaReferencia = configuracion.monedaReferencia ?? "USD"
        notificacionesActivas = configuracion.notificacionesActivas
        intervaloGuardado = Int(configuracion.intervaloGuardado)
        modoSimulacion = configuracion.modoSimulacion

        save()
        reloadWatchlist()
        reloadAlerts()
        reloadMeasurements()
        pruneHistory(olderThanDays: 30)
    }

    // MARK: - Utilidades

    private func insert<T: NSManagedObject>(_ entityName: String) -> T {
        // swiftlint:disable:next force_cast
        NSEntityDescription.insertNewObject(forEntityName: entityName, into: context) as! T
    }

    func save() {
        guard context.hasChanges else { return }
        do {
            try context.save()
        } catch {
            print("Core Data: error al guardar \(error)")
            context.rollback()
        }
    }

    func format(_ usd: Double, eurRate: Double) -> String {
        PriceFormatter.string(usd, currency: monedaReferencia, eurRate: eurRate)
    }

    // MARK: - Usuario y configuración

    private static func fetchOrCreateUser(in context: NSManagedObjectContext) -> Usuario {
        let request = NSFetchRequest<Usuario>(entityName: "Usuario")
        request.fetchLimit = 1
        if let existing = try? context.fetch(request).first {
            if existing.configuracion == nil {
                existing.configuracion = makeDefaultConfiguration(in: context)
            }
            return existing
        }

        // swiftlint:disable:next force_cast
        let user = NSEntityDescription.insertNewObject(forEntityName: "Usuario", into: context) as! Usuario
        user.id = UUID()
        user.nombre = "Usuario"
        user.fechaRegistro = Date()
        user.configuracion = makeDefaultConfiguration(in: context)
        return user
    }

    private static func makeDefaultConfiguration(in context: NSManagedObjectContext) -> ConfiguracionUsuario {
        // swiftlint:disable:next force_cast
        let config = NSEntityDescription.insertNewObject(forEntityName: "ConfiguracionUsuario",
                                                         into: context) as! ConfiguracionUsuario
        config.id = UUID()
        config.monedaReferencia = "USD"
        config.tema = "oscuro"
        config.notificacionesActivas = true
        config.intervaloGuardado = 30
        config.modoSimulacion = false
        return config
    }

    // MARK: - Watchlist

    func reloadWatchlist() {
        let request = NSFetchRequest<WatchlistItem>(entityName: "Watchlist")
        request.predicate = NSPredicate(format: "usuario == %@", usuario)
        request.sortDescriptors = [
            NSSortDescriptor(key: "orden", ascending: true),
            NSSortDescriptor(key: "fechaAgregado", ascending: true)
        ]
        watchlist = (try? context.fetch(request)) ?? []
    }

    func isInWatchlist(_ symbol: String) -> Bool {
        watchlist.contains { $0.simbolo == symbol }
    }

    func addToWatchlist(_ symbol: String) {
        guard !isInWatchlist(symbol) else { return }
        let item: WatchlistItem = insert("Watchlist")
        item.id = UUID()
        item.simbolo = symbol
        item.fechaAgregado = Date()
        item.orden = Int16(watchlist.count)
        item.usuario = usuario
        save()
        reloadWatchlist()
    }

    func removeFromWatchlist(_ symbol: String) {
        for item in watchlist where item.simbolo == symbol {
            context.delete(item)
        }
        save()
        reloadWatchlist()
    }

    func toggleWatchlist(_ symbol: String) {
        if isInWatchlist(symbol) {
            removeFromWatchlist(symbol)
        } else {
            addToWatchlist(symbol)
        }
    }

    func deleteWatchlist(at offsets: IndexSet) {
        offsets.map { watchlist[$0] }.forEach { context.delete($0) }
        save()
        reloadWatchlist()
        renumberWatchlist(watchlist)
    }

    func moveWatchlist(from source: IndexSet, to destination: Int) {
        var items = watchlist
        items.move(fromOffsets: source, toOffset: destination)
        renumberWatchlist(items)
    }

    private func renumberWatchlist(_ items: [WatchlistItem]) {
        for (index, item) in items.enumerated() {
            item.orden = Int16(index)
        }
        save()
        reloadWatchlist()
    }

    // MARK: - Alertas

    func reloadAlerts() {
        let request = NSFetchRequest<Alerta>(entityName: "Alerta")
        request.predicate = NSPredicate(format: "usuario == %@", usuario)
        request.sortDescriptors = [NSSortDescriptor(key: "fechaCreacion", ascending: false)]
        alertas = (try? context.fetch(request)) ?? []
    }

    func createAlert(symbol: String, target: Double, condition: AlertCondition) {
        let alert: Alerta = insert("Alerta")
        alert.id = UUID()
        alert.simbolo = symbol
        alert.precioObjetivo = target
        alert.condicion = condition.rawValue
        alert.activa = true
        alert.disparada = false
        alert.fechaCreacion = Date()
        alert.usuario = usuario
        save()
        reloadAlerts()
    }

    func setActive(_ alert: Alerta, _ active: Bool) {
        alert.activa = active
        if active && alert.disparada {
            // Reactivar una alerta disparada la deja lista para dispararse otra vez.
            alert.disparada = false
            alert.fechaDisparo = nil
            alert.precioDisparo = 0
        }
        save()
        reloadAlerts()
    }

    func deleteAlert(_ alert: Alerta) {
        context.delete(alert)
        save()
        reloadAlerts()
    }

    func activeAlertCount(for symbol: String) -> Int {
        alertas.filter { $0.simbolo == symbol && $0.activa && !$0.disparada }.count
    }

    /// Revisa las alertas activas de un activo y devuelve las que se dispararon con este precio.
    func evaluateAlerts(symbol: String, price: Double) -> [Alerta] {
        var triggered: [Alerta] = []
        for alert in alertas where alert.activa && !alert.disparada && alert.simbolo == symbol {
            let hit: Bool
            switch alert.conditionValue {
            case .above: hit = price >= alert.precioObjetivo
            case .below: hit = price <= alert.precioObjetivo
            }
            if hit {
                alert.disparada = true
                alert.activa = false
                alert.fechaDisparo = Date()
                alert.precioDisparo = price
                triggered.append(alert)
            }
        }
        if !triggered.isEmpty {
            save()
            reloadAlerts()
        }
        return triggered
    }

    // MARK: - Historial de precios

    func savePrice(symbol: String, price: Double, change: Double, source: String) {
        let record: HistorialPrecio = insert("HistorialPrecio")
        record.id = UUID()
        record.simbolo = symbol
        record.precio = price
        record.variacion24h = change
        record.fecha = Date()
        record.fuente = source
        save()
    }

    func fetchHistory(symbol: String?, since: Date? = nil, limit: Int = 500, ascending: Bool = false) -> [HistorialPrecio] {
        let request = NSFetchRequest<HistorialPrecio>(entityName: "HistorialPrecio")
        var predicates: [NSPredicate] = []
        if let symbol = symbol {
            predicates.append(NSPredicate(format: "simbolo == %@", symbol))
        }
        if let since = since {
            predicates.append(NSPredicate(format: "fecha >= %@", since as NSDate))
        }
        if !predicates.isEmpty {
            request.predicate = NSCompoundPredicate(andPredicateWithSubpredicates: predicates)
        }
        request.sortDescriptors = [NSSortDescriptor(key: "fecha", ascending: false)]
        request.fetchLimit = limit
        let results = (try? context.fetch(request)) ?? []
        return ascending ? results.reversed() : results
    }

    func historyCount(symbol: String? = nil) -> Int {
        let request = NSFetchRequest<HistorialPrecio>(entityName: "HistorialPrecio")
        if let symbol = symbol {
            request.predicate = NSPredicate(format: "simbolo == %@", symbol)
        }
        return (try? context.count(for: request)) ?? 0
    }

    func deleteAllHistory() {
        let request = NSFetchRequest<HistorialPrecio>(entityName: "HistorialPrecio")
        let records = (try? context.fetch(request)) ?? []
        records.forEach { context.delete($0) }
        save()
    }

    private func pruneHistory(olderThanDays days: Int) {
        guard let limit = Calendar.current.date(byAdding: .day, value: -days, to: Date()) else { return }
        let request = NSFetchRequest<HistorialPrecio>(entityName: "HistorialPrecio")
        request.predicate = NSPredicate(format: "fecha < %@", limit as NSDate)
        let old = (try? context.fetch(request)) ?? []
        old.forEach { context.delete($0) }
        save()
    }

    // MARK: - Mediciones de rendimiento

    func reloadMeasurements() {
        let request = NSFetchRequest<MedicionRendimiento>(entityName: "MedicionRendimiento")
        request.sortDescriptors = [NSSortDescriptor(key: "fecha", ascending: false)]
        mediciones = (try? context.fetch(request)) ?? []
    }

    func addMeasurement(technology: String,
                        averageFPS: Double,
                        minimumFPS: Double,
                        jankPercent: Double,
                        eventsPerSecond: Double,
                        duration: Double,
                        environment: String,
                        notes: String?) {
        let measurement: MedicionRendimiento = insert("MedicionRendimiento")
        measurement.id = UUID()
        measurement.fecha = Date()
        measurement.tecnologia = technology
        measurement.fpsPromedio = averageFPS
        measurement.fpsMinimo = minimumFPS
        measurement.jankPorcentaje = jankPercent
        measurement.eventosPorSegundo = eventsPerSecond
        measurement.duracionSegundos = duration
        measurement.entorno = environment
        measurement.notas = notes
        save()
        reloadMeasurements()
    }

    func deleteMeasurement(_ measurement: MedicionRendimiento) {
        context.delete(measurement)
        save()
        reloadMeasurements()
    }

    func latestMeasurement(for technology: String) -> MedicionRendimiento? {
        mediciones.first { $0.tecnologia == technology }
    }
}
