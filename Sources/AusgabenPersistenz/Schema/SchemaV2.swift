import Foundation
import SwiftData

/// Schemaversion 2 der lokalen Persistenz – aktuell verwendete Version (siehe `AktuellesSchema`).
///
/// Einziger fachlicher Unterschied zu `SchemaV1`: `SDAusgabe` erhält das zusätzliche Attribut
/// `waehrungscode`. Diese Version existiert **innerhalb von P3** ausdrücklich dafür, ADR-003 zu
/// erfüllen: „Ein Migrationstest lädt jeden [Fixture-]Stand und prüft nach der Migration die
/// Datenwerte – nicht nur, dass das Öffnen gelingt." Ohne eine zweite Version gäbe es nichts zu
/// migrieren. Die Änderung ist bewusst realistisch statt beliebig gewählt: ADR-006 §7 nennt
/// Mehrwährungsfähigkeit ausdrücklich als plausible spätere Erweiterung von `Geldbetrag`
/// (`Geldbetrag.waehrung` ist heute intern bereits eine Konstante `"EUR"`, die auch in der
/// `Codable`-Kodierung mitgeführt wird). `AusgabenDomain` selbst bleibt unverändert – `Ausgabe`
/// bekommt kein neues Feld; `waehrungscode` ist eine rein persistenzinterne Vorbereitung, die die
/// Mapping-Schicht beim Schreiben konstant auf `Geldbetrag.waehrung` setzt und beim Lesen gegen
/// diesen Wert validiert (`AusgabeMappingFehler.unbekannteWaehrung`, falls eine Zeile abweicht),
/// statt ihn stillschweigend zu verwerfen.
///
/// Alle übrigen fünf Modelle sind gegenüber `SchemaV1` unverändert, müssen aber wie bei SwiftData
/// üblich als eigene Typen dieser Schemaversion erneut deklariert werden (jede `VersionedSchema`
/// trägt ihre eigenen `@Model`-Typen).
public enum SchemaV2: VersionedSchema {
    public static var versionIdentifier: Schema.Version { Schema.Version(2, 0, 0) }

    public static var models: [any PersistentModel.Type] {
        [
            SDKategorie.self,
            SDUnterkategorie.self,
            SDHaendler.self,
            SDZahlungsquelle.self,
            SDAusgabe.self,
            SDInstallationszustand.self,
        ]
    }

    @Model
    public final class SDKategorie {
        public var id: UUID = UUID()
        public var erstelltAm: Date = Date(timeIntervalSince1970: 0)
        public var geaendertAm: Date = Date(timeIntervalSince1970: 0)
        public var revision: Int64 = 0
        public var geraeteID: UUID = UUID()
        public var name: String = ""
        public var symbol: String?
        public var farbe: String?
        public var sortierung: Int = 0
        public var istSystemkategorie: Bool = false
        public var archiviert: Bool = false

        public init(
            id: UUID,
            erstelltAm: Date,
            geaendertAm: Date,
            revision: Int64,
            geraeteID: UUID,
            name: String,
            symbol: String?,
            farbe: String?,
            sortierung: Int,
            istSystemkategorie: Bool,
            archiviert: Bool
        ) {
            self.id = id
            self.erstelltAm = erstelltAm
            self.geaendertAm = geaendertAm
            self.revision = revision
            self.geraeteID = geraeteID
            self.name = name
            self.symbol = symbol
            self.farbe = farbe
            self.sortierung = sortierung
            self.istSystemkategorie = istSystemkategorie
            self.archiviert = archiviert
        }
    }

    @Model
    public final class SDUnterkategorie {
        public var id: UUID = UUID()
        public var erstelltAm: Date = Date(timeIntervalSince1970: 0)
        public var geaendertAm: Date = Date(timeIntervalSince1970: 0)
        public var revision: Int64 = 0
        public var geraeteID: UUID = UUID()
        public var elternKategorieID: UUID = UUID()
        public var name: String = ""
        public var symbol: String?
        public var farbe: String?
        public var sortierung: Int = 0
        public var archiviert: Bool = false

        public init(
            id: UUID,
            erstelltAm: Date,
            geaendertAm: Date,
            revision: Int64,
            geraeteID: UUID,
            elternKategorieID: UUID,
            name: String,
            symbol: String?,
            farbe: String?,
            sortierung: Int,
            archiviert: Bool
        ) {
            self.id = id
            self.erstelltAm = erstelltAm
            self.geaendertAm = geaendertAm
            self.revision = revision
            self.geraeteID = geraeteID
            self.elternKategorieID = elternKategorieID
            self.name = name
            self.symbol = symbol
            self.farbe = farbe
            self.sortierung = sortierung
            self.archiviert = archiviert
        }
    }

    @Model
    public final class SDHaendler {
        public var id: UUID = UUID()
        public var erstelltAm: Date = Date(timeIntervalSince1970: 0)
        public var geaendertAm: Date = Date(timeIntervalSince1970: 0)
        public var revision: Int64 = 0
        public var geraeteID: UUID = UUID()
        public var anzeigename: String = ""
        public var archiviert: Bool = false

        public init(
            id: UUID,
            erstelltAm: Date,
            geaendertAm: Date,
            revision: Int64,
            geraeteID: UUID,
            anzeigename: String,
            archiviert: Bool
        ) {
            self.id = id
            self.erstelltAm = erstelltAm
            self.geaendertAm = geaendertAm
            self.revision = revision
            self.geraeteID = geraeteID
            self.anzeigename = anzeigename
            self.archiviert = archiviert
        }
    }

    @Model
    public final class SDZahlungsquelle {
        public var id: UUID = UUID()
        public var erstelltAm: Date = Date(timeIntervalSince1970: 0)
        public var geaendertAm: Date = Date(timeIntervalSince1970: 0)
        public var revision: Int64 = 0
        public var geraeteID: UUID = UUID()
        public var name: String = ""
        public var symbol: String?
        public var sortierung: Int = 0
        public var archiviert: Bool = false

        public init(
            id: UUID,
            erstelltAm: Date,
            geaendertAm: Date,
            revision: Int64,
            geraeteID: UUID,
            name: String,
            symbol: String?,
            sortierung: Int,
            archiviert: Bool
        ) {
            self.id = id
            self.erstelltAm = erstelltAm
            self.geaendertAm = geaendertAm
            self.revision = revision
            self.geraeteID = geraeteID
            self.name = name
            self.symbol = symbol
            self.sortierung = sortierung
            self.archiviert = archiviert
        }
    }

    /// Gegenüber `SchemaV1.SDAusgabe` um `waehrungscode` erweitert (siehe Typdokumentation oben).
    @Model
    public final class SDAusgabe {
        public var id: UUID = UUID()
        public var erstelltAm: Date = Date(timeIntervalSince1970: 0)
        public var geaendertAm: Date = Date(timeIntervalSince1970: 0)
        public var revision: Int64 = 0
        public var geraeteID: UUID = UUID()
        public var betragCent: Int64 = 0
        public var waehrungscode: String = "EUR"
        public var datum: Date = Date(timeIntervalSince1970: 0)
        public var kategorieID: UUID = UUID()
        public var unterkategorieID: UUID?
        public var haendlerID: UUID?
        public var zahlungsquelleID: UUID?
        public var notiz: String?
        public var herkunft: String = "manuell"
        public var geloeschtAm: Date?

        public init(
            id: UUID,
            erstelltAm: Date,
            geaendertAm: Date,
            revision: Int64,
            geraeteID: UUID,
            betragCent: Int64,
            waehrungscode: String,
            datum: Date,
            kategorieID: UUID,
            unterkategorieID: UUID?,
            haendlerID: UUID?,
            zahlungsquelleID: UUID?,
            notiz: String?,
            herkunft: String,
            geloeschtAm: Date?
        ) {
            self.id = id
            self.erstelltAm = erstelltAm
            self.geaendertAm = geaendertAm
            self.revision = revision
            self.geraeteID = geraeteID
            self.betragCent = betragCent
            self.waehrungscode = waehrungscode
            self.datum = datum
            self.kategorieID = kategorieID
            self.unterkategorieID = unterkategorieID
            self.haendlerID = haendlerID
            self.zahlungsquelleID = zahlungsquelleID
            self.notiz = notiz
            self.herkunft = herkunft
            self.geloeschtAm = geloeschtAm
        }
    }

    @Model
    public final class SDInstallationszustand {
        public var id: UUID = UUID()
        public var geraeteID: UUID = UUID()
        public var lokalerZaehler: Int64 = 0

        public init(id: UUID, geraeteID: UUID, lokalerZaehler: Int64) {
            self.id = id
            self.geraeteID = geraeteID
            self.lokalerZaehler = lokalerZaehler
        }
    }
}
