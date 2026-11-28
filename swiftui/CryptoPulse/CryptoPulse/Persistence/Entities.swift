import CoreData

// MARK: - Entidades de Core Data
// Cada clase corresponde a una entidad del modelo definido en CoreDataModel.swift.

@objc(Usuario)
public class Usuario: NSManagedObject {
    @NSManaged public var id: UUID?
    @NSManaged public var nombre: String?
    @NSManaged public var fechaRegistro: Date?
    @NSManaged public var watchlist: NSSet?
    @NSManaged public var alertas: NSSet?
    @NSManaged public var configuracion: ConfiguracionUsuario?
}

/// Entidad "Watchlist": cada registro es un activo que el usuario sigue.
@objc(WatchlistItem)
public class WatchlistItem: NSManagedObject {
    @NSManaged public var id: UUID?
    @NSManaged public var simbolo: String?
    @NSManaged public var fechaAgregado: Date?
    @NSManaged public var orden: Int16
    @NSManaged public var usuario: Usuario?
}

@objc(Alerta)
public class Alerta: NSManagedObject {
    @NSManaged public var id: UUID?
    @NSManaged public var simbolo: String?
    @NSManaged public var precioObjetivo: Double
    @NSManaged public var condicion: String?
    @NSManaged public var activa: Bool
    @NSManaged public var disparada: Bool
    @NSManaged public var fechaCreacion: Date?
    @NSManaged public var fechaDisparo: Date?
    @NSManaged public var precioDisparo: Double
    @NSManaged public var usuario: Usuario?
}

@objc(HistorialPrecio)
public class HistorialPrecio: NSManagedObject {
    @NSManaged public var id: UUID?
    @NSManaged public var simbolo: String?
    @NSManaged public var precio: Double
    @NSManaged public var variacion24h: Double
    @NSManaged public var fecha: Date?
    @NSManaged public var fuente: String?
}

@objc(ConfiguracionUsuario)
public class ConfiguracionUsuario: NSManagedObject {
    @NSManaged public var id: UUID?
    @NSManaged public var monedaReferencia: String?
    @NSManaged public var tema: String?
    @NSManaged public var notificacionesActivas: Bool
    @NSManaged public var intervaloGuardado: Int32
    @NSManaged public var modoSimulacion: Bool
    @NSManaged public var usuario: Usuario?
}

@objc(MedicionRendimiento)
public class MedicionRendimiento: NSManagedObject {
    @NSManaged public var id: UUID?
    @NSManaged public var fecha: Date?
    @NSManaged public var tecnologia: String?
    @NSManaged public var fpsPromedio: Double
    @NSManaged public var fpsMinimo: Double
    @NSManaged public var jankPorcentaje: Double
    @NSManaged public var eventosPorSegundo: Double
    @NSManaged public var duracionSegundos: Double
    @NSManaged public var entorno: String?
    @NSManaged public var notas: String?
}

// MARK: - Tipos de apoyo

enum AlertCondition: String, CaseIterable, Identifiable {
    case above = "mayor"
    case below = "menor"

    var id: String { rawValue }

    var shortLabel: String {
        switch self {
        case .above: return "Sube por encima de"
        case .below: return "Baja por debajo de"
        }
    }

    var pickerLabel: String {
        switch self {
        case .above: return "Sube a"
        case .below: return "Baja a"
        }
    }

    var icon: String {
        switch self {
        case .above: return "arrow.up.right"
        case .below: return "arrow.down.right"
        }
    }
}

extension Alerta {
    var conditionValue: AlertCondition {
        AlertCondition(rawValue: condicion ?? "") ?? .above
    }
}
