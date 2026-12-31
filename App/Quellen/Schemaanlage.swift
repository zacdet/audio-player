#if DEBUG
import Foundation
import Kern

/// Einmaliger Schritt für die iCloud-Sicherung (#116): legt das Datenbankschema in der
/// Entwicklungsumgebung von CloudKit an. Läuft nur, wenn `scripts/icloud/schema.sh` die App mit dem
/// Startargument `-icloudSchemaAnlegen YES` startet, und fasst die Daten der App nicht an.
enum Schemaanlage {
    static func startenWennGewuenscht() {
        guard UserDefaults.standard.bool(forKey: "icloudSchemaAnlegen") else { return }
        guard let container = Bundle.main.object(forInfoDictionaryKey: "LauscherIcloudContainer") as? String, !container.isEmpty else {
            print("SCHEMA FEHLER: Build ohne iCloud-Berechtigung")
            exit(1)
        }
        // Nebenher: iOS beendet Apps, deren Start zu lange dauert.
        Thread.detachNewThread {
            do {
                try Sicherungsschema.anlegen(container: container)
                print("SCHEMA ANGELEGT")
                exit(0)
            } catch {
                print("SCHEMA FEHLER: \(error)")
                exit(1)
            }
        }
    }
}
#endif
