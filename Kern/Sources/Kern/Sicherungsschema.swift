#if DEBUG
import CoreData
import Foundation
import SwiftData

/// Legt in der Entwicklungsumgebung von CloudKit an, was der `SwiftDataSpeicher` dort ablegt. Ohne
/// diesen Schritt kennt CloudKit nur Felder, die schon einmal einen Wert hatten, und die Produktion
/// legt nie selbst etwas an.
public enum Sicherungsschema {
    /// `nurPruefen`: das Modell gegen die Regeln von CloudKit prüfen, ohne etwas zu senden.
    public static func anlegen(container kennung: String, nurPruefen: Bool = false) throws {
        guard let modell = NSManagedObjectModel.makeManagedObjectModel(for: SwiftDataSpeicher.modelle) else {
            throw CocoaError(.persistentStoreIncompatibleSchema)
        }
        // Ein leerer Speicher zum Wegwerfen; die Bibliothek des Menschen bleibt unberührt.
        let ordner = FileManager.default.temporaryDirectory.appendingPathComponent("Schema-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: ordner, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: ordner) }
        let beschreibung = NSPersistentStoreDescription(url: ordner.appendingPathComponent("schema.store"))
        beschreibung.shouldAddStoreAsynchronously = false
        beschreibung.cloudKitContainerOptions = NSPersistentCloudKitContainerOptions(containerIdentifier: kennung)
        let container = NSPersistentCloudKitContainer(name: "Schema", managedObjectModel: modell)
        container.persistentStoreDescriptions = [beschreibung]
        var fehler: (any Error)?
        container.loadPersistentStores { fehler = $1 }
        if let fehler { throw fehler }
        try container.initializeCloudKitSchema(options: nurPruefen ? [.dryRun, .printSchema] : [])
        for speicher in container.persistentStoreCoordinator.persistentStores {
            try container.persistentStoreCoordinator.remove(speicher)
        }
    }
}
#endif
