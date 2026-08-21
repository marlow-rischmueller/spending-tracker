import Foundation
import SwiftData

/// Bündelt die aktuell verwendete Schemaversion an einer Stelle. `SwiftDataSpeicher` und die
/// Mapping-Schicht arbeiten ausschließlich über diese Typaliase, nicht direkt über `SchemaV5` –
/// ein künftiges `SchemaV6` ändert dadurch nur diese Datei, nicht jede Verwendungsstelle.
typealias SDKategorie = SchemaV5.SDKategorie
typealias SDUnterkategorie = SchemaV5.SDUnterkategorie
typealias SDHaendler = SchemaV5.SDHaendler
typealias SDZahlungsquelle = SchemaV5.SDZahlungsquelle
typealias SDAusgabe = SchemaV5.SDAusgabe
typealias SDInstallationszustand = SchemaV5.SDInstallationszustand
typealias SDGrabstein = SchemaV5.SDGrabstein
typealias SDWiederholungsSerie = SchemaV5.SDWiederholungsSerie
typealias SDWiederholungsRegelVersion = SchemaV5.SDWiederholungsRegelVersion
typealias SDWiederholungsVorkommnis = SchemaV5.SDWiederholungsVorkommnis
typealias SDWiederholungspause = SchemaV5.SDWiederholungspause
