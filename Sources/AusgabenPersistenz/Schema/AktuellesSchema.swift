import Foundation
import SwiftData

/// Bündelt die aktuell verwendete Schemaversion an einer Stelle. `SwiftDataSpeicher` und die
/// Mapping-Schicht arbeiten ausschließlich über diese Typaliase, nicht direkt über `SchemaV3` –
/// ein künftiges `SchemaV4` ändert dadurch nur diese Datei, nicht jede Verwendungsstelle.
typealias SDKategorie = SchemaV3.SDKategorie
typealias SDUnterkategorie = SchemaV3.SDUnterkategorie
typealias SDHaendler = SchemaV3.SDHaendler
typealias SDZahlungsquelle = SchemaV3.SDZahlungsquelle
typealias SDAusgabe = SchemaV3.SDAusgabe
typealias SDInstallationszustand = SchemaV3.SDInstallationszustand
