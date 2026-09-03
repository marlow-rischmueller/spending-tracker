import Foundation
import SwiftData

/// Schemaversion 5 der lokalen Persistenz – historische Version, seit P9.1 durch `SchemaV6` abgelöst
/// (siehe `AktuellesSchema`). Bleibt als Migrationsausgangspunkt und für den eingecheckten
/// `SchemaV5`-Fixture-Store erhalten.
///
/// Sieben Modelle unverändert aus `SchemaV4` (SwiftData verlangt eine eigene Deklaration je
/// `VersionedSchema`) + vier neue `@Model`-Klassen für wiederkehrende Ausgaben (P7, F-11 bis F-16,
/// ADR-005): `SDWiederholungsSerie`, `SDWiederholungsRegelVersion`, `SDWiederholungsVorkommnis`,
/// `SDWiederholungspause`. Flache `UUID`-Fremdschlüssel, keine `@Relationship`, jedes Attribut mit
/// CloudKit-tauglichem Vorgabewert (ADR-004 §4) – konsistent mit den bestehenden sieben Modellen.
///
/// `intervall`/`anker` werden als flache Attribute abgebildet statt als kodierter Blob (konsistent mit
/// der bestehenden „flache Attribute statt eingebetteter Wertetypen"-Linie, `Aenderungskennung` in
/// `persistenz-schema.md`): `intervallEinheit`/`intervallVielfaches` sowie vier optionale
/// Anker-Felder, von denen `ankerTagImMonat` sowohl für `.tagImMonat` als auch für den Tag-Anteil von
/// `.monatUndTag` wiederverwendet wird (siehe `WiederholungsRegelVersionMapping.swift`). Ebenso wird
/// `WiederholungsVorlage` flach in `SDWiederholungsRegelVersion` eingebettet statt als eigenes Modell.
///
/// Migration `SchemaV4` → `SchemaV5`: `.lightweight` (vier neue, leere Tabellen, keine
/// Datenwert-Transformation an bestehenden Zeilen).
public enum SchemaV5: VersionedSchema {
    public static var versionIdentifier: Schema.Version { Schema.Version(5, 0, 0) }

    public static var models: [any PersistentModel.Type] {
        [
            SDKategorie.self,
            SDUnterkategorie.self,
            SDHaendler.self,
            SDZahlungsquelle.self,
            SDAusgabe.self,
            SDInstallationszustand.self,
            SDGrabstein.self,
            SDWiederholungsSerie.self,
            SDWiederholungsRegelVersion.self,
            SDWiederholungsVorkommnis.self,
            SDWiederholungspause.self,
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
        public var istAngeheftet: Bool = false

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
            archiviert: Bool,
            istAngeheftet: Bool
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
            self.istAngeheftet = istAngeheftet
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

    @Model
    public final class SDGrabstein {
        public var id: UUID = UUID()
        public var entitaetsTyp: String = "ausgabe"
        public var revision: Int64 = 0
        public var geraeteID: UUID = UUID()

        public init(id: UUID, entitaetsTyp: String, revision: Int64, geraeteID: UUID) {
            self.id = id
            self.entitaetsTyp = entitaetsTyp
            self.revision = revision
            self.geraeteID = geraeteID
        }
    }

    /// Neu in `SchemaV5` (P7, F-11): eine Serie wiederkehrender Ausgaben.
    @Model
    public final class SDWiederholungsSerie {
        public var id: UUID = UUID()
        public var erstelltAm: Date = Date(timeIntervalSince1970: 0)
        public var geaendertAm: Date = Date(timeIntervalSince1970: 0)
        public var revision: Int64 = 0
        public var geraeteID: UUID = UUID()
        public var name: String?
        public var erzeugungAb: Date = Date(timeIntervalSince1970: 0)
        public var beendetAm: Date?

        public init(
            id: UUID,
            erstelltAm: Date,
            geaendertAm: Date,
            revision: Int64,
            geraeteID: UUID,
            name: String?,
            erzeugungAb: Date,
            beendetAm: Date?
        ) {
            self.id = id
            self.erstelltAm = erstelltAm
            self.geaendertAm = geaendertAm
            self.revision = revision
            self.geraeteID = geraeteID
            self.name = name
            self.erzeugungAb = erzeugungAb
            self.beendetAm = beendetAm
        }
    }

    /// Neu in `SchemaV5` (P7, F-13, ADR-005 §4.2): eine versionierte Zeitplan-/Inhaltsregel.
    @Model
    public final class SDWiederholungsRegelVersion {
        public var id: UUID = UUID()
        public var erstelltAm: Date = Date(timeIntervalSince1970: 0)
        public var geaendertAm: Date = Date(timeIntervalSince1970: 0)
        public var revision: Int64 = 0
        public var geraeteID: UUID = UUID()
        public var serieID: UUID = UUID()
        public var wirksamAb: Date = Date(timeIntervalSince1970: 0)
        public var wirksamBis: Date?
        public var intervallEinheit: String = "tage"
        public var intervallVielfaches: Int = 1
        public var ankerTyp: String?
        public var ankerWochentag: Int?
        public var ankerTagImMonat: Int?
        public var ankerMonat: Int?
        public var vorlageBetragCent: Int64 = 0
        public var vorlageWaehrungscode: String = "EUR"
        public var vorlageKategorieID: UUID = UUID()
        public var vorlageUnterkategorieID: UUID?
        public var vorlageHaendlerID: UUID?
        public var vorlageZahlungsquelleID: UUID?
        public var vorlageNotiz: String?

        public init(
            id: UUID,
            erstelltAm: Date,
            geaendertAm: Date,
            revision: Int64,
            geraeteID: UUID,
            serieID: UUID,
            wirksamAb: Date,
            wirksamBis: Date?,
            intervallEinheit: String,
            intervallVielfaches: Int,
            ankerTyp: String?,
            ankerWochentag: Int?,
            ankerTagImMonat: Int?,
            ankerMonat: Int?,
            vorlageBetragCent: Int64,
            vorlageWaehrungscode: String,
            vorlageKategorieID: UUID,
            vorlageUnterkategorieID: UUID?,
            vorlageHaendlerID: UUID?,
            vorlageZahlungsquelleID: UUID?,
            vorlageNotiz: String?
        ) {
            self.id = id
            self.erstelltAm = erstelltAm
            self.geaendertAm = geaendertAm
            self.revision = revision
            self.geraeteID = geraeteID
            self.serieID = serieID
            self.wirksamAb = wirksamAb
            self.wirksamBis = wirksamBis
            self.intervallEinheit = intervallEinheit
            self.intervallVielfaches = intervallVielfaches
            self.ankerTyp = ankerTyp
            self.ankerWochentag = ankerWochentag
            self.ankerTagImMonat = ankerTagImMonat
            self.ankerMonat = ankerMonat
            self.vorlageBetragCent = vorlageBetragCent
            self.vorlageWaehrungscode = vorlageWaehrungscode
            self.vorlageKategorieID = vorlageKategorieID
            self.vorlageUnterkategorieID = vorlageUnterkategorieID
            self.vorlageHaendlerID = vorlageHaendlerID
            self.vorlageZahlungsquelleID = vorlageZahlungsquelleID
            self.vorlageNotiz = vorlageNotiz
        }
    }

    /// Neu in `SchemaV5` (P7, ADR-005 §4.1): ein materialisierter Termin. Eindeutigkeitsschlüssel
    /// `(serieID, faelligkeitsdatum)` (K1) wird von der Repository-Schicht durchgesetzt, nicht über ein
    /// SwiftData-`.unique`-Attribut (CloudKit-Gründe, wie bei den bestehenden sieben Modellen).
    @Model
    public final class SDWiederholungsVorkommnis {
        public var id: UUID = UUID()
        public var erstelltAm: Date = Date(timeIntervalSince1970: 0)
        public var geaendertAm: Date = Date(timeIntervalSince1970: 0)
        public var revision: Int64 = 0
        public var geraeteID: UUID = UUID()
        public var serieID: UUID = UUID()
        public var faelligkeitsdatum: Date = Date(timeIntervalSince1970: 0)
        public var status: String = "erzeugt"
        public var erzeugendeVersionID: UUID = UUID()
        public var ausgabeID: UUID?
        public var istAusnahme: Bool = false

        public init(
            id: UUID,
            erstelltAm: Date,
            geaendertAm: Date,
            revision: Int64,
            geraeteID: UUID,
            serieID: UUID,
            faelligkeitsdatum: Date,
            status: String,
            erzeugendeVersionID: UUID,
            ausgabeID: UUID?,
            istAusnahme: Bool
        ) {
            self.id = id
            self.erstelltAm = erstelltAm
            self.geaendertAm = geaendertAm
            self.revision = revision
            self.geraeteID = geraeteID
            self.serieID = serieID
            self.faelligkeitsdatum = faelligkeitsdatum
            self.status = status
            self.erzeugendeVersionID = erzeugendeVersionID
            self.ausgabeID = ausgabeID
            self.istAusnahme = istAusnahme
        }
    }

    /// Neu in `SchemaV5` (P7, F-15, ADR-005 §4.4): eine Pause einer Serie.
    @Model
    public final class SDWiederholungspause {
        public var id: UUID = UUID()
        public var erstelltAm: Date = Date(timeIntervalSince1970: 0)
        public var geaendertAm: Date = Date(timeIntervalSince1970: 0)
        public var revision: Int64 = 0
        public var geraeteID: UUID = UUID()
        public var serieID: UUID = UUID()
        public var von: Date = Date(timeIntervalSince1970: 0)
        public var bis: Date?

        public init(
            id: UUID,
            erstelltAm: Date,
            geaendertAm: Date,
            revision: Int64,
            geraeteID: UUID,
            serieID: UUID,
            von: Date,
            bis: Date?
        ) {
            self.id = id
            self.erstelltAm = erstelltAm
            self.geaendertAm = geaendertAm
            self.revision = revision
            self.geraeteID = geraeteID
            self.serieID = serieID
            self.von = von
            self.bis = bis
        }
    }
}
