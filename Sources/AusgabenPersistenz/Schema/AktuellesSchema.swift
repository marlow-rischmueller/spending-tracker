import Foundation
import SwiftData

/// Bündelt die aktuell verwendete Schemaversion an einer Stelle. `SwiftDataSpeicher` und die
/// Mapping-Schicht arbeiten ausschließlich über diese Typaliase, nicht direkt über `SchemaV6` –
/// eine künftige `SchemaV7` ändert dadurch nur diese Datei, nicht jede Verwendungsstelle.
typealias SDKategorie = SchemaV6.SDKategorie
typealias SDUnterkategorie = SchemaV6.SDUnterkategorie
typealias SDHaendler = SchemaV6.SDHaendler
typealias SDZahlungsquelle = SchemaV6.SDZahlungsquelle
typealias SDAusgabe = SchemaV6.SDAusgabe
typealias SDInstallationszustand = SchemaV6.SDInstallationszustand
typealias SDGrabstein = SchemaV6.SDGrabstein
typealias SDWiederholungsSerie = SchemaV6.SDWiederholungsSerie
typealias SDWiederholungsRegelVersion = SchemaV6.SDWiederholungsRegelVersion
typealias SDWiederholungsVorkommnis = SchemaV6.SDWiederholungsVorkommnis
typealias SDWiederholungspause = SchemaV6.SDWiederholungspause
