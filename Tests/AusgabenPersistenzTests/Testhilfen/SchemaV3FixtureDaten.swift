import AusgabenPersistenz
import Foundation
import SwiftData

/// Feste, dokumentierte IDs und Werte des `SchemaV3`-Fixture-Stores unter
/// `Fixtures/SchemaV3/ausgaben-schema-v3.store`. Migrationstests vergleichen die migrierten Zeilen
/// gegen genau diese Werte – deshalb müssen sie mit `erzeugeSchemaV3FixtureStore(an:)` unten
/// übereinstimmen.
///
/// Ergänzt `SchemaV1FixtureDaten`/`SchemaV2FixtureDaten` um einen dritten, dauerhaften Ausgangsstand
/// direkt in `SchemaV3` – notwendig, weil der Migrationsplan mit `SchemaV4` (P6, `SDGrabstein`)
/// erstmals drei Stufen umfasst und ADR-003 §6 verlangt, dass **jeder** eingecheckte Fixture-Stand
/// migriert und anhand von Datenwerten geprüft wird. Grabstein-frei, weil Grabsteine als Konzept erst
/// ab `SchemaV4` existieren – die Migration prüft hier die reine additive Struktur-Erweiterung.
///
/// **Nicht Teil der regulären Testausführung:** `erzeugeSchemaV3FixtureStore(an:)` erzeugt einen
/// neuen Store und wird nur einmalig manuell aufgerufen, um den eingecheckten Fixture-Store zu
/// (re-)generieren.
enum SchemaV3FixtureDaten {
    private static func feststehendeID(_ zeichenkette: String) -> UUID {
        UUID(uuidString: zeichenkette) ?? UUID()
    }

    static let installationsGeraeteID = feststehendeID("00000000-0000-0000-0000-000000000003")
    static let installationsZaehler: Int64 = 6

    static let sonstigesID = feststehendeID("00000000-0000-0000-0000-0000000000E1")
    static let wohnenID = feststehendeID("00000000-0000-0000-0000-0000000000E2")
    static let mieteID = feststehendeID("00000000-0000-0000-0000-0000000000E3")
    static let vermieterID = feststehendeID("00000000-0000-0000-0000-0000000000E4")
    static let girokontoID = feststehendeID("00000000-0000-0000-0000-0000000000E5")

    static let ausgabeRegulaerID = feststehendeID("00000000-0000-0000-0000-0000000000F1")
    static let ausgabeWiederkehrendID = feststehendeID("00000000-0000-0000-0000-0000000000F2")
    static let ausgabeImPapierkorbID = feststehendeID("00000000-0000-0000-0000-0000000000F3")

    static let erstelltAm = Date(timeIntervalSince1970: 1_756_000_000)
    static let geaendertAm = Date(timeIntervalSince1970: 1_756_600_000)

    /// Baut den `SchemaV3`-Fixture-Inhalt in einem frischen, nur an `SchemaV3` gebundenen Container an
    /// `url` auf und schließt ihn danach sauber, damit ein späterer Öffner (gebunden an `SchemaV4` +
    /// `AusgabenMigrationPlan`) eine echte Migration durchläuft statt einen bereits aktuellen Store
    /// vorzufinden.
    static func erzeugeSchemaV3FixtureStore(an url: URL) throws {
        let konfiguration = ModelConfiguration(url: url)
        let container = try ModelContainer(
            for: Schema(versionedSchema: SchemaV3.self),
            migrationPlan: EmptyMigrationPlanV3.self,
            configurations: [konfiguration]
        )
        let context = ModelContext(container)

        context.insert(
            SchemaV3.SDInstallationszustand(
                id: UUID(),
                geraeteID: installationsGeraeteID,
                lokalerZaehler: installationsZaehler
            )
        )

        context.insert(
            SchemaV3.SDKategorie(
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
            SchemaV3.SDKategorie(
                id: wohnenID,
                erstelltAm: erstelltAm,
                geaendertAm: erstelltAm,
                revision: 2,
                geraeteID: installationsGeraeteID,
                name: "Wohnen",
                symbol: "🏠",
                farbe: "#2196F3",
                sortierung: 0,
                istSystemkategorie: false,
                archiviert: false,
                istAngeheftet: true
            )
        )
        context.insert(
            SchemaV3.SDUnterkategorie(
                id: mieteID,
                erstelltAm: erstelltAm,
                geaendertAm: erstelltAm,
                revision: 3,
                geraeteID: installationsGeraeteID,
                elternKategorieID: wohnenID,
                name: "Miete",
                symbol: nil,
                farbe: nil,
                sortierung: 0,
                archiviert: false
            )
        )
        context.insert(
            SchemaV3.SDHaendler(
                id: vermieterID,
                erstelltAm: erstelltAm,
                geaendertAm: erstelltAm,
                revision: 4,
                geraeteID: installationsGeraeteID,
                anzeigename: "Hausverwaltung",
                archiviert: false
            )
        )
        context.insert(
            SchemaV3.SDZahlungsquelle(
                id: girokontoID,
                erstelltAm: erstelltAm,
                geaendertAm: erstelltAm,
                revision: 5,
                geraeteID: installationsGeraeteID,
                name: "Girokonto",
                symbol: "creditcard",
                sortierung: 0,
                archiviert: false
            )
        )

        context.insert(
            SchemaV3.SDAusgabe(
                id: ausgabeRegulaerID,
                erstelltAm: erstelltAm,
                geaendertAm: geaendertAm,
                revision: 6,
                geraeteID: installationsGeraeteID,
                betragCent: 89000,
                waehrungscode: "EUR",
                datum: erstelltAm,
                kategorieID: wohnenID,
                unterkategorieID: mieteID,
                haendlerID: vermieterID,
                zahlungsquelleID: girokontoID,
                notiz: "August",
                herkunft: "manuell",
                geloeschtAm: nil
            )
        )
        context.insert(
            SchemaV3.SDAusgabe(
                id: ausgabeWiederkehrendID,
                erstelltAm: erstelltAm,
                geaendertAm: geaendertAm,
                revision: 7,
                geraeteID: installationsGeraeteID,
                betragCent: 999,
                waehrungscode: "EUR",
                datum: erstelltAm,
                kategorieID: sonstigesID,
                unterkategorieID: nil,
                haendlerID: nil,
                zahlungsquelleID: nil,
                notiz: nil,
                herkunft: "wiederkehrend",
                geloeschtAm: nil
            )
        )
        context.insert(
            SchemaV3.SDAusgabe(
                id: ausgabeImPapierkorbID,
                erstelltAm: erstelltAm,
                geaendertAm: geaendertAm,
                revision: 8,
                geraeteID: installationsGeraeteID,
                betragCent: 350,
                waehrungscode: "EUR",
                datum: erstelltAm,
                kategorieID: wohnenID,
                unterkategorieID: nil,
                haendlerID: nil,
                zahlungsquelleID: nil,
                notiz: nil,
                herkunft: "manuell",
                geloeschtAm: geaendertAm
            )
        )

        try context.save()
    }
}

/// Leerer Migrationsplan mit genau `SchemaV3` als einziger (aktueller) Version – für die einmalige
/// Neuanlage des Fixture-Stores, der selbst noch keine Migration durchlaufen soll.
enum EmptyMigrationPlanV3: SchemaMigrationPlan {
    static var schemas: [any VersionedSchema.Type] { [SchemaV3.self] }
    static var stages: [MigrationStage] { [] }
}
