import AusgabenPersistenz
import Foundation
import SwiftData

/// Feste, dokumentierte IDs und Werte des `SchemaV4`-Fixture-Stores unter
/// `Fixtures/SchemaV4/ausgaben-schema-v4.store`. Migrationstests vergleichen die migrierten Zeilen
/// gegen genau diese Werte – deshalb müssen sie mit `erzeugeSchemaV4FixtureStore(an:)` unten
/// übereinstimmen.
///
/// Ergänzt `SchemaV1FixtureDaten`/`SchemaV2FixtureDaten`/`SchemaV3FixtureDaten` um einen vierten,
/// dauerhaften Ausgangsstand direkt in `SchemaV4` – notwendig, weil der Migrationsplan mit `SchemaV5`
/// (P7, vier neue Wiederholungs-Tabellen) erstmals vier Stufen umfasst und ADR-003 §6 verlangt, dass
/// **jeder** eingecheckte Fixture-Stand migriert und anhand von Datenwerten geprüft wird. Enthält auch
/// einen Grabstein, da dieses Konzept seit `SchemaV4` existiert.
///
/// **Nicht Teil der regulären Testausführung:** `erzeugeSchemaV4FixtureStore(an:)` erzeugt einen neuen
/// Store und wird nur einmalig manuell aufgerufen, um den eingecheckten Fixture-Store zu
/// (re-)generieren.
enum SchemaV4FixtureDaten {
    private static func feststehendeID(_ zeichenkette: String) -> UUID {
        UUID(uuidString: zeichenkette) ?? UUID()
    }

    static let installationsGeraeteID = feststehendeID("00000000-0000-0000-0000-000000000004")
    static let installationsZaehler: Int64 = 7

    static let sonstigesID = feststehendeID("00000000-0000-0000-0000-000000000101")
    static let wohnenID = feststehendeID("00000000-0000-0000-0000-000000000102")
    static let mieteID = feststehendeID("00000000-0000-0000-0000-000000000103")
    static let vermieterID = feststehendeID("00000000-0000-0000-0000-000000000104")
    static let girokontoID = feststehendeID("00000000-0000-0000-0000-000000000105")

    static let ausgabeRegulaerID = feststehendeID("00000000-0000-0000-0000-000000000201")
    static let ausgabeImPapierkorbID = feststehendeID("00000000-0000-0000-0000-000000000202")

    static let grabsteinID = feststehendeID("00000000-0000-0000-0000-000000000301")

    static let erstelltAm = Date(timeIntervalSince1970: 1_757_000_000)
    static let geaendertAm = Date(timeIntervalSince1970: 1_757_600_000)

    /// Baut den `SchemaV4`-Fixture-Inhalt in einem frischen, nur an `SchemaV4` gebundenen Container an
    /// `url` auf und schließt ihn danach sauber, damit ein späterer Öffner (gebunden an `SchemaV5` +
    /// `AusgabenMigrationPlan`) eine echte Migration durchläuft statt einen bereits aktuellen Store
    /// vorzufinden.
    static func erzeugeSchemaV4FixtureStore(an url: URL) throws {
        let konfiguration = ModelConfiguration(url: url)
        let container = try ModelContainer(
            for: Schema(versionedSchema: SchemaV4.self),
            migrationPlan: EmptyMigrationPlanV4.self,
            configurations: [konfiguration]
        )
        let context = ModelContext(container)

        context.insert(
            SchemaV4.SDInstallationszustand(
                id: UUID(),
                geraeteID: installationsGeraeteID,
                lokalerZaehler: installationsZaehler
            )
        )

        context.insert(
            SchemaV4.SDKategorie(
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
            SchemaV4.SDKategorie(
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
            SchemaV4.SDUnterkategorie(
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
            SchemaV4.SDHaendler(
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
            SchemaV4.SDZahlungsquelle(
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
            SchemaV4.SDAusgabe(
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
            SchemaV4.SDAusgabe(
                id: ausgabeImPapierkorbID,
                erstelltAm: erstelltAm,
                geaendertAm: geaendertAm,
                revision: 7,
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

        context.insert(
            SchemaV4.SDGrabstein(
                id: grabsteinID,
                entitaetsTyp: "ausgabe",
                revision: 8,
                geraeteID: installationsGeraeteID
            )
        )

        try context.save()
    }
}

/// Leerer Migrationsplan mit genau `SchemaV4` als einziger (aktueller) Version – für die einmalige
/// Neuanlage des Fixture-Stores, der selbst noch keine Migration durchlaufen soll.
enum EmptyMigrationPlanV4: SchemaMigrationPlan {
    static var schemas: [any VersionedSchema.Type] { [SchemaV4.self] }
    static var stages: [MigrationStage] { [] }
}
