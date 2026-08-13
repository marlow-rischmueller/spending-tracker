import Foundation
import SwiftData

/// Schemaversion 1 der lokalen Persistenz (ADR-003, ADR-004).
///
/// Bildet die fünf Entitäten aus `AusgabenDomain` sowie den Installationszustand (ADR-009 §4.2) als
/// SwiftData-`@Model`-Klassen ab. Jedes Modell ist ab dieser ersten Version CloudKit-tauglich
/// (ADR-004 §4): kein `@Attribute(.unique)`, jedes Attribut trägt einen Vorgabewert, es gibt keine
/// `@Relationship` und damit auch keine `.deny`-Löschregeln.
///
/// **Bewusst keine SwiftData-`@Relationship`, sondern flache `UUID`-Fremdschlüssel** (z. B.
/// `SDAusgabe.kategorieID`): Referenzielle Integrität (`StammdatenLoeschFehler.nochReferenziert`,
/// Namenseindeutigkeit innerhalb einer Elternkategorie) ist laut ADR-003/ADR-004 „Aufgabe der
/// Repository-Schicht, nicht der Datenbank". Eine SwiftData-Beziehung würde diese Prüfung nicht
/// ersetzen, aber zusätzliche CloudKit-Auflagen (verpflichtende Inverse, keine `.deny`-Regel)
/// einführen, ohne einen Vorteil zu bieten – die Fremdschlüssel bleiben deshalb einfache Werte,
/// genau wie in den Domänen-Entitäten selbst (`kategorieID: UUID`, nicht `Kategorie`).
///
/// `Aenderungskennung` (ADR-009 §4.2) wird auf zwei flache Felder abgebildet (`revision`,
/// `geraeteID`) statt als eingebetteter Wertetyp – SwiftData modelliert zusammengesetzte
/// Wertetypen nicht als eigenständige Query-fähige Attribute. `Kalendertag` wird über
/// `alsUTCDatum()`/`init(ausUTCDatum:)` (ADR-006) als `Date` auf UTC-Mitternacht gespeichert; die
/// Umwandlung findet ausschließlich in der Mapping-Schicht dieses Targets statt.
public enum SchemaV1: VersionedSchema {
    public static var versionIdentifier: Schema.Version { Schema.Version(1, 0, 0) }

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

    /// SwiftData-Abbildung von `Kategorie` (F-06, F-07).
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

    /// SwiftData-Abbildung von `Unterkategorie` (F-06). `elternKategorieID` ist ein flacher
    /// Fremdschlüssel, keine Beziehung – siehe Typdokumentation oben.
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

    /// SwiftData-Abbildung von `Haendler` (F-05). `normalisierterSuchwert()` wird bewusst **nicht**
    /// gespeichert – er ist laut `Haendler`-Dokumentation eine reine Funktion des Anzeigenamens, die
    /// bei jeder Suche neu berechnet wird, statt bei Umbenennung mit dem Namen auseinanderzulaufen.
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

    /// SwiftData-Abbildung von `Zahlungsquelle` (F-08).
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

    /// SwiftData-Abbildung von `Ausgabe` (F-02, F-09, F-10). `herkunft` wird als `String`-Rohwert
    /// (`"manuell"`/`"wiederkehrend"`) gespeichert statt als SwiftData-Enum-Attribut, damit ein
    /// künftiger zusätzlicher Fall (etwa eine weitere Herkunftsart) ohne Schemamigration eingelesen
    /// werden könnte, solange die Mapping-Schicht ihn kennt – analog zur bestehenden `Codable`-Kodierung
    /// von `Herkunft` in `AusgabenDomain`.
    @Model
    public final class SDAusgabe {
        public var id: UUID = UUID()
        public var erstelltAm: Date = Date(timeIntervalSince1970: 0)
        public var geaendertAm: Date = Date(timeIntervalSince1970: 0)
        public var revision: Int64 = 0
        public var geraeteID: UUID = UUID()
        public var betragCent: Int64 = 0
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

    /// SwiftData-Abbildung des Installationszustands (ADR-009 §4.2). Es existiert genau eine Zeile je
    /// Installation; die Repository-Schicht (`SwiftDataSpeicher`) stellt das sicher, nicht das Schema
    /// – ein Vorgabewert-Attribut kann keine Kardinalität „genau eine Zeile" ausdrücken.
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
