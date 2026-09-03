import AusgabenPersistenz
import Foundation
import SwiftData

/// Feste, dokumentierte IDs und Werte des `SchemaV5`-Fixture-Stores unter
/// `Fixtures/SchemaV5/ausgaben-schema-v5.store`. Migrationstests vergleichen die migrierten Zeilen
/// gegen genau diese Werte – deshalb müssen sie mit `erzeugeSchemaV5FixtureStore(an:)` unten
/// übereinstimmen.
///
/// Ergänzt `SchemaV1`- bis `SchemaV4FixtureDaten` um einen fünften, dauerhaften Ausgangsstand direkt
/// in `SchemaV5` – notwendig, weil der Migrationsplan mit `SchemaV6` (P9.1) erstmals fünf Stufen
/// umfasst und ADR-003 §6 verlangt, dass **jeder** eingecheckte Fixture-Stand migriert und anhand von
/// Datenwerten geprüft wird.
///
/// Anders als die vier älteren Fixtures ist dieser Stand bewusst **vollständig belegt**: alle elf
/// `SchemaV5`-Tabellen tragen Zeilen, einschließlich Papierkorb, Grabstein und sämtlicher
/// Wiederholungsdaten. Grund ist I-15 (Update-Fähigkeit): Die Migration `SchemaV5` → `SchemaV6` ist
/// diejenige, die auf dem Gerät über einen echten, gewachsenen Bestand läuft; ein Fixture, das nur die
/// Stammdaten abdeckt, könnte einen Verlust in genau den Tabellen nicht aufdecken, die dort am meisten
/// wiegen (T-18, T-44).
///
/// **Erzeugung des eingecheckten Stores: nur manuell.** `erzeugeSchemaV5FixtureStore(an:)` schreibt
/// einen neuen Store an die übergebene URL. Um den eingecheckten Fixture-Store zu (re-)generieren,
/// wird sie einmalig von Hand gegen dessen Pfad aufgerufen; **kein laufender Test tut das jemals**.
/// Bestehende Fixture-Stores werden nie überschrieben – sie sind der historische Ausgangsstand, dessen
/// Neuerzeugung genau die Regression verdecken würde, die sie nachweisen sollen.
///
/// Die Update-Simulation T-44 (`MigrationTests.swift`) ruft die Funktion bewusst auf, jedoch
/// ausschließlich gegen ein **temporäres** Verzeichnis: Sie braucht einen im Testlauf frisch
/// entstandenen `SchemaV5`-Store und lässt den eingecheckten unberührt.
enum SchemaV5FixtureDaten {
    private static func feststehendeID(_ zeichenkette: String) -> UUID {
        UUID(uuidString: zeichenkette) ?? UUID()
    }

    static let installationsGeraeteID = feststehendeID("00000000-0000-0000-0000-000000000005")
    static let installationsZaehler: Int64 = 17

    // Stammdaten
    static let sonstigesID = feststehendeID("00000000-0000-0000-0000-000000000101")
    static let lebensmittelID = feststehendeID("00000000-0000-0000-0000-000000000102")
    static let archivierteKategorieID = feststehendeID("00000000-0000-0000-0000-000000000103")
    static let supermarktID = feststehendeID("00000000-0000-0000-0000-000000000104")
    static let edekaID = feststehendeID("00000000-0000-0000-0000-000000000105")
    static let archivierterHaendlerID = feststehendeID("00000000-0000-0000-0000-000000000106")
    static let girokontoID = feststehendeID("00000000-0000-0000-0000-000000000107")
    static let bargeldID = feststehendeID("00000000-0000-0000-0000-000000000108")

    // Ausgaben
    static let ausgabeRegulaerID = feststehendeID("00000000-0000-0000-0000-000000000201")
    static let ausgabeWiederkehrendID = feststehendeID("00000000-0000-0000-0000-000000000202")
    static let ausgabeImPapierkorbID = feststehendeID("00000000-0000-0000-0000-000000000203")

    // Grabstein
    static let grabsteinID = feststehendeID("00000000-0000-0000-0000-000000000301")
    static let grabsteinRevision: Int64 = 12

    // Wiederholungsdaten
    static let serieID = feststehendeID("00000000-0000-0000-0000-000000000401")
    static let regelVersionID = feststehendeID("00000000-0000-0000-0000-000000000402")
    static let vorkommnisErzeugtID = feststehendeID("00000000-0000-0000-0000-000000000403")
    static let vorkommnisUebersprungenID = feststehendeID("00000000-0000-0000-0000-000000000404")
    static let pauseID = feststehendeID("00000000-0000-0000-0000-000000000405")

    // Feste Zeitpunkte. Ausschließlich UTC-Mitternacht, weil `Kalendertag(ausUTCDatum:)` beim Lesen
    // Jahr/Monat/Tag über den UTC-Kalender extrahiert.
    static let erstelltAm = Date(timeIntervalSince1970: 1_756_857_600)  // 2025-09-03
    static let geaendertAm = Date(timeIntervalSince1970: 1_757_462_400)  // 2025-09-10
    static let ausgabeDatum = Date(timeIntervalSince1970: 1_757_030_400)  // 2025-09-05
    static let faelligkeitErzeugt = Date(timeIntervalSince1970: 1_757_030_400)  // 2025-09-05
    static let faelligkeitUebersprungen = Date(timeIntervalSince1970: 1_759_622_400)  // 2025-10-05
    static let erzeugungAb = Date(timeIntervalSince1970: 1_756_684_800)  // 2025-09-01
    static let pauseVon = Date(timeIntervalSince1970: 1_762_300_800)  // 2025-11-05
    static let pauseBis = Date(timeIntervalSince1970: 1_764_892_800)  // 2025-12-05

    /// Baut den `SchemaV5`-Fixture-Inhalt in einem frischen, nur an `SchemaV5` gebundenen Container an
    /// `url` auf und schließt ihn danach sauber, damit ein späterer Öffner (gebunden an `SchemaV6` +
    /// `AusgabenMigrationPlan`) eine echte Migration durchläuft statt einen bereits aktuellen Store
    /// vorzufinden.
    static func erzeugeSchemaV5FixtureStore(an url: URL) throws {
        let konfiguration = ModelConfiguration(url: url)
        let container = try ModelContainer(
            for: Schema(versionedSchema: SchemaV5.self),
            migrationPlan: EmptyMigrationPlanV5.self,
            configurations: [konfiguration]
        )
        let context = ModelContext(container)

        context.insert(
            SchemaV5.SDInstallationszustand(
                id: UUID(),
                geraeteID: installationsGeraeteID,
                lokalerZaehler: installationsZaehler
            )
        )

        context.insert(
            SchemaV5.SDKategorie(
                id: sonstigesID,
                erstelltAm: erstelltAm,
                geaendertAm: erstelltAm,
                revision: 1,
                geraeteID: installationsGeraeteID,
                name: "Sonstiges",
                symbol: nil,
                farbe: nil,
                sortierung: 99,
                istSystemkategorie: true,
                archiviert: false,
                istAngeheftet: false
            )
        )
        context.insert(
            SchemaV5.SDKategorie(
                id: lebensmittelID,
                erstelltAm: erstelltAm,
                geaendertAm: geaendertAm,
                revision: 2,
                geraeteID: installationsGeraeteID,
                name: "Lebensmittel",
                symbol: "🛒",
                farbe: "#4CAF50",
                sortierung: 0,
                istSystemkategorie: false,
                archiviert: false,
                istAngeheftet: true
            )
        )
        context.insert(
            SchemaV5.SDKategorie(
                id: archivierteKategorieID,
                erstelltAm: erstelltAm,
                geaendertAm: geaendertAm,
                revision: 3,
                geraeteID: installationsGeraeteID,
                name: "Alte Kategorie",
                symbol: nil,
                farbe: nil,
                sortierung: 5,
                istSystemkategorie: false,
                archiviert: true,
                istAngeheftet: false
            )
        )
        context.insert(
            SchemaV5.SDUnterkategorie(
                id: supermarktID,
                erstelltAm: erstelltAm,
                geaendertAm: erstelltAm,
                revision: 4,
                geraeteID: installationsGeraeteID,
                elternKategorieID: lebensmittelID,
                name: "Supermarkt",
                symbol: "🥕",
                farbe: "#8BC34A",
                sortierung: 0,
                archiviert: false
            )
        )
        context.insert(
            SchemaV5.SDHaendler(
                id: edekaID,
                erstelltAm: erstelltAm,
                geaendertAm: erstelltAm,
                revision: 5,
                geraeteID: installationsGeraeteID,
                anzeigename: "Edeka",
                archiviert: false
            )
        )
        context.insert(
            SchemaV5.SDHaendler(
                id: archivierterHaendlerID,
                erstelltAm: erstelltAm,
                geaendertAm: geaendertAm,
                revision: 6,
                geraeteID: installationsGeraeteID,
                anzeigename: "Alter Kiosk",
                archiviert: true
            )
        )
        context.insert(
            SchemaV5.SDZahlungsquelle(
                id: girokontoID,
                erstelltAm: erstelltAm,
                geaendertAm: erstelltAm,
                revision: 7,
                geraeteID: installationsGeraeteID,
                name: "Girokonto",
                symbol: "creditcard",
                sortierung: 0,
                archiviert: false
            )
        )
        context.insert(
            SchemaV5.SDZahlungsquelle(
                id: bargeldID,
                erstelltAm: erstelltAm,
                geaendertAm: geaendertAm,
                revision: 8,
                geraeteID: installationsGeraeteID,
                name: "Bargeld",
                symbol: "💶",
                sortierung: 1,
                archiviert: false
            )
        )

        context.insert(
            SchemaV5.SDAusgabe(
                id: ausgabeRegulaerID,
                erstelltAm: erstelltAm,
                geaendertAm: geaendertAm,
                revision: 9,
                geraeteID: installationsGeraeteID,
                betragCent: 4235,
                waehrungscode: "EUR",
                datum: ausgabeDatum,
                kategorieID: lebensmittelID,
                unterkategorieID: supermarktID,
                haendlerID: edekaID,
                zahlungsquelleID: girokontoID,
                notiz: "Wocheneinkauf",
                herkunft: "manuell",
                geloeschtAm: nil
            )
        )
        context.insert(
            SchemaV5.SDAusgabe(
                id: ausgabeWiederkehrendID,
                erstelltAm: erstelltAm,
                geaendertAm: erstelltAm,
                revision: 10,
                geraeteID: installationsGeraeteID,
                betragCent: 1299,
                waehrungscode: "EUR",
                datum: ausgabeDatum,
                kategorieID: sonstigesID,
                unterkategorieID: nil,
                haendlerID: nil,
                zahlungsquelleID: bargeldID,
                notiz: "Automatisch erzeugt",
                herkunft: "wiederkehrend",
                geloeschtAm: nil
            )
        )
        context.insert(
            SchemaV5.SDAusgabe(
                id: ausgabeImPapierkorbID,
                erstelltAm: erstelltAm,
                geaendertAm: geaendertAm,
                revision: 11,
                geraeteID: installationsGeraeteID,
                betragCent: 750,
                waehrungscode: "EUR",
                datum: ausgabeDatum,
                kategorieID: lebensmittelID,
                unterkategorieID: nil,
                haendlerID: edekaID,
                zahlungsquelleID: nil,
                notiz: nil,
                herkunft: "manuell",
                geloeschtAm: geaendertAm
            )
        )

        context.insert(
            SchemaV5.SDGrabstein(
                id: grabsteinID,
                entitaetsTyp: "ausgabe",
                revision: grabsteinRevision,
                geraeteID: installationsGeraeteID
            )
        )

        context.insert(
            SchemaV5.SDWiederholungsSerie(
                id: serieID,
                erstelltAm: erstelltAm,
                geaendertAm: geaendertAm,
                revision: 13,
                geraeteID: installationsGeraeteID,
                name: "Monatsabo",
                erzeugungAb: erzeugungAb,
                beendetAm: nil
            )
        )
        context.insert(
            SchemaV5.SDWiederholungsRegelVersion(
                id: regelVersionID,
                erstelltAm: erstelltAm,
                geaendertAm: erstelltAm,
                revision: 14,
                geraeteID: installationsGeraeteID,
                serieID: serieID,
                wirksamAb: erzeugungAb,
                wirksamBis: nil,
                intervallEinheit: "monate",
                intervallVielfaches: 1,
                ankerTyp: "tagImMonat",
                ankerWochentag: nil,
                ankerTagImMonat: 5,
                ankerMonat: nil,
                vorlageBetragCent: 1299,
                vorlageWaehrungscode: "EUR",
                vorlageKategorieID: sonstigesID,
                vorlageUnterkategorieID: nil,
                vorlageHaendlerID: nil,
                vorlageZahlungsquelleID: bargeldID,
                vorlageNotiz: "Automatisch erzeugt"
            )
        )
        context.insert(
            SchemaV5.SDWiederholungsVorkommnis(
                id: vorkommnisErzeugtID,
                erstelltAm: erstelltAm,
                geaendertAm: erstelltAm,
                revision: 15,
                geraeteID: installationsGeraeteID,
                serieID: serieID,
                faelligkeitsdatum: faelligkeitErzeugt,
                status: "erzeugt",
                erzeugendeVersionID: regelVersionID,
                ausgabeID: ausgabeWiederkehrendID,
                istAusnahme: false
            )
        )
        context.insert(
            SchemaV5.SDWiederholungsVorkommnis(
                id: vorkommnisUebersprungenID,
                erstelltAm: erstelltAm,
                geaendertAm: geaendertAm,
                revision: 16,
                geraeteID: installationsGeraeteID,
                serieID: serieID,
                faelligkeitsdatum: faelligkeitUebersprungen,
                status: "uebersprungen",
                erzeugendeVersionID: regelVersionID,
                ausgabeID: nil,
                istAusnahme: true
            )
        )
        context.insert(
            SchemaV5.SDWiederholungspause(
                id: pauseID,
                erstelltAm: erstelltAm,
                geaendertAm: erstelltAm,
                revision: 17,
                geraeteID: installationsGeraeteID,
                serieID: serieID,
                von: pauseVon,
                bis: pauseBis
            )
        )

        try context.save()
    }
}

/// Leerer Migrationsplan mit genau `SchemaV5` als einziger (aktueller) Version – für die einmalige
/// Neuanlage des Fixture-Stores, der selbst noch keine Migration durchlaufen soll.
enum EmptyMigrationPlanV5: SchemaMigrationPlan {
    static var schemas: [any VersionedSchema.Type] { [SchemaV5.self] }
    static var stages: [MigrationStage] { [] }
}
