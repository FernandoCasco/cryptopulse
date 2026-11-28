import CoreData

/// Modelo de datos de CryptoPulse construido en código.
/// Equivale a un archivo .xcdatamodeld con estas entidades:
/// Usuario, Watchlist, Alerta, HistorialPrecio, ConfiguracionUsuario y MedicionRendimiento.
enum CoreDataModel {
    static let shared: NSManagedObjectModel = build()

    private static func attribute(_ name: String,
                                  _ type: NSAttributeType,
                                  optional: Bool = true,
                                  defaultValue: Any? = nil) -> NSAttributeDescription {
        let attribute = NSAttributeDescription()
        attribute.name = name
        attribute.attributeType = type
        attribute.isOptional = optional
        if let defaultValue = defaultValue {
            attribute.defaultValue = defaultValue
        }
        return attribute
    }

    private static func entity(_ name: String,
                               _ cls: AnyClass,
                               _ attributes: [NSAttributeDescription]) -> NSEntityDescription {
        let entity = NSEntityDescription()
        entity.name = name
        entity.managedObjectClassName = NSStringFromClass(cls)
        entity.properties = attributes
        return entity
    }

    private static func relationship(_ name: String,
                                     to destination: NSEntityDescription,
                                     toMany: Bool,
                                     deleteRule: NSDeleteRule) -> NSRelationshipDescription {
        let relationship = NSRelationshipDescription()
        relationship.name = name
        relationship.destinationEntity = destination
        relationship.minCount = 0
        relationship.maxCount = toMany ? 0 : 1
        relationship.deleteRule = deleteRule
        relationship.isOptional = true
        return relationship
    }

    private static func link(_ a: NSRelationshipDescription, _ b: NSRelationshipDescription) {
        a.inverseRelationship = b
        b.inverseRelationship = a
    }

    private static func build() -> NSManagedObjectModel {
        let usuario = entity("Usuario", Usuario.self, [
            attribute("id", .UUIDAttributeType),
            attribute("nombre", .stringAttributeType),
            attribute("fechaRegistro", .dateAttributeType)
        ])

        let watchlist = entity("Watchlist", WatchlistItem.self, [
            attribute("id", .UUIDAttributeType),
            attribute("simbolo", .stringAttributeType),
            attribute("fechaAgregado", .dateAttributeType),
            attribute("orden", .integer16AttributeType, optional: false, defaultValue: 0)
        ])

        let alerta = entity("Alerta", Alerta.self, [
            attribute("id", .UUIDAttributeType),
            attribute("simbolo", .stringAttributeType),
            attribute("precioObjetivo", .doubleAttributeType, optional: false, defaultValue: 0.0),
            attribute("condicion", .stringAttributeType),
            attribute("activa", .booleanAttributeType, optional: false, defaultValue: true),
            attribute("disparada", .booleanAttributeType, optional: false, defaultValue: false),
            attribute("fechaCreacion", .dateAttributeType),
            attribute("fechaDisparo", .dateAttributeType),
            attribute("precioDisparo", .doubleAttributeType, optional: false, defaultValue: 0.0)
        ])

        let historial = entity("HistorialPrecio", HistorialPrecio.self, [
            attribute("id", .UUIDAttributeType),
            attribute("simbolo", .stringAttributeType),
            attribute("precio", .doubleAttributeType, optional: false, defaultValue: 0.0),
            attribute("variacion24h", .doubleAttributeType, optional: false, defaultValue: 0.0),
            attribute("fecha", .dateAttributeType),
            attribute("fuente", .stringAttributeType)
        ])

        let configuracion = entity("ConfiguracionUsuario", ConfiguracionUsuario.self, [
            attribute("id", .UUIDAttributeType),
            attribute("monedaReferencia", .stringAttributeType),
            attribute("tema", .stringAttributeType),
            attribute("notificacionesActivas", .booleanAttributeType, optional: false, defaultValue: true),
            attribute("intervaloGuardado", .integer32AttributeType, optional: false, defaultValue: 30),
            attribute("modoSimulacion", .booleanAttributeType, optional: false, defaultValue: false)
        ])

        let medicion = entity("MedicionRendimiento", MedicionRendimiento.self, [
            attribute("id", .UUIDAttributeType),
            attribute("fecha", .dateAttributeType),
            attribute("tecnologia", .stringAttributeType),
            attribute("fpsPromedio", .doubleAttributeType, optional: false, defaultValue: 0.0),
            attribute("fpsMinimo", .doubleAttributeType, optional: false, defaultValue: 0.0),
            attribute("jankPorcentaje", .doubleAttributeType, optional: false, defaultValue: 0.0),
            attribute("eventosPorSegundo", .doubleAttributeType, optional: false, defaultValue: 0.0),
            attribute("duracionSegundos", .doubleAttributeType, optional: false, defaultValue: 0.0),
            attribute("entorno", .stringAttributeType),
            attribute("notas", .stringAttributeType)
        ])

        // Usuario 1 — N Watchlist
        let usuarioWatchlist = relationship("watchlist", to: watchlist, toMany: true, deleteRule: .cascadeDeleteRule)
        let watchlistUsuario = relationship("usuario", to: usuario, toMany: false, deleteRule: .nullifyDeleteRule)
        link(usuarioWatchlist, watchlistUsuario)

        // Usuario 1 — N Alerta
        let usuarioAlertas = relationship("alertas", to: alerta, toMany: true, deleteRule: .cascadeDeleteRule)
        let alertaUsuario = relationship("usuario", to: usuario, toMany: false, deleteRule: .nullifyDeleteRule)
        link(usuarioAlertas, alertaUsuario)

        // Usuario 1 — 1 ConfiguracionUsuario
        let usuarioConfig = relationship("configuracion", to: configuracion, toMany: false, deleteRule: .cascadeDeleteRule)
        let configUsuario = relationship("usuario", to: usuario, toMany: false, deleteRule: .nullifyDeleteRule)
        link(usuarioConfig, configUsuario)

        usuario.properties += [usuarioWatchlist, usuarioAlertas, usuarioConfig]
        watchlist.properties += [watchlistUsuario]
        alerta.properties += [alertaUsuario]
        configuracion.properties += [configUsuario]

        let model = NSManagedObjectModel()
        model.entities = [usuario, watchlist, alerta, historial, configuracion, medicion]
        return model
    }
}

/// Contenedor de Core Data (base de datos SQLite local).
final class PersistenceController {
    static let shared = PersistenceController()

    let container: NSPersistentContainer

    init(inMemory: Bool = false) {
        container = NSPersistentContainer(name: "CryptoPulse", managedObjectModel: CoreDataModel.shared)
        if inMemory {
            container.persistentStoreDescriptions.first?.url = URL(fileURLWithPath: "/dev/null")
        }

        var loadError: Error?
        container.loadPersistentStores { _, error in
            loadError = error
        }

        // Si el modelo cambió durante el desarrollo y no se puede migrar, se recrea la base.
        if let error = loadError {
            print("Core Data: no se pudo cargar la base (\(error)). Se recreará.")
            if let url = container.persistentStoreDescriptions.first?.url {
                try? container.persistentStoreCoordinator.destroyPersistentStore(at: url,
                                                                                 ofType: NSSQLiteStoreType,
                                                                                 options: nil)
            }
            container.loadPersistentStores { _, error in
                if let error = error {
                    fatalError("Core Data no pudo iniciar: \(error)")
                }
            }
        }

        container.viewContext.automaticallyMergesChangesFromParent = true
        container.viewContext.mergePolicy = NSMergeByPropertyObjectTrumpMergePolicy
    }
}
