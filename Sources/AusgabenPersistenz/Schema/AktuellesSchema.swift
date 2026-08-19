import Foundation
import SwiftData

/// Bündelt die aktuell verwendete Schemaversion an einer Stelle. `SwiftDataSpeicher` und die
/// Mapping-Schicht arbeiten ausschließlich über diese Typaliase, nicht direkt über `SchemaV4` –
/// ein künftiges `SchemaV5` ändert dadurch nur diese Datei, nicht jede Verwendungsstelle.
typealias SDKategorie = SchemaV4.SDKategorie
typealias SDUnterkategorie = SchemaV4.SDUnterkategorie
typealias SDHaendler = SchemaV4.SDHaendler
typealias SDZahlungsquelle = SchemaV4.SDZahlungsquelle
typealias SDAusgabe = SchemaV4.SDAusgabe
typealias SDInstallationszustand = SchemaV4.SDInstallationszustand
typealias SDGrabstein = SchemaV4.SDGrabstein
