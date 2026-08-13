import Foundation
import SwiftData

/// Bündelt die aktuell verwendete Schemaversion an einer Stelle. `SwiftDataSpeicher` und die
/// Mapping-Schicht arbeiten ausschließlich über diese Typaliase, nicht direkt über `SchemaV2` –
/// ein künftiges `SchemaV3` ändert dadurch nur diese Datei, nicht jede Verwendungsstelle.
typealias SDKategorie = SchemaV2.SDKategorie
typealias SDUnterkategorie = SchemaV2.SDUnterkategorie
typealias SDHaendler = SchemaV2.SDHaendler
typealias SDZahlungsquelle = SchemaV2.SDZahlungsquelle
typealias SDAusgabe = SchemaV2.SDAusgabe
typealias SDInstallationszustand = SchemaV2.SDInstallationszustand
