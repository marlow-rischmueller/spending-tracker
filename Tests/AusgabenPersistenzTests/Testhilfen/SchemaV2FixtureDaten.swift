import AusgabenPersistenz
import Foundation
import SwiftData

/// Feste, dokumentierte IDs und Werte des `SchemaV2`-Fixture-Stores unter
/// `Fixtures/SchemaV2/ausgaben-schema-v2.store`. Migrationstests vergleichen die migrierten Zeilen
/// gegen genau diese Werte – deshalb müssen sie mit `erzeugeSchemaV2FixtureStore(an:)` unten
/// übereinstimmen.
///
/// Ergänzt `SchemaV1FixtureDaten` um einen zweiten, dauerhaften Ausgangsstand direkt in `SchemaV2` –
/// notwendig, weil der Migrationsplan mit `SchemaV3` (P5, `Kategorie.istAngeheftet`) erstmals zwei
/// Stufen umfasst (`SchemaV1` → `SchemaV2` → `SchemaV3`) und ADR-003 §6 verlangt, dass **jeder**
/// eingecheckte Fixture-Stand migriert und anhand von Datenwerten geprüft wird – nicht nur der
/// älteste. Ohne einen eigenen `SchemaV2`-Stand würde die zweite Migrationsstufe ausschließlich über
/// den bereits von `SchemaV1` aus migrierten Zwischenstand geprüft, nie über einen Store, der genau
/// an `SchemaV2` beginnt.
///
/// **Nicht Teil der regulären Testausführung:** `erzeugeSchemaV2FixtureStore(an:)` erzeugt einen
/// neuen Store und wird nur einmalig manuell aufgerufen, um den eingecheckten Fixture-Store zu
/// (re-)generieren – analog zu `SchemaV1FixtureDaten.erzeugeSchemaV1FixtureStore(an:)`.
enum SchemaV2FixtureDaten {
    private static func feststehendeID(_ zeichenkette: String) -> UUID {
        UUID(uuidString: zeichenkette) ?? UUID()
    }

    static let installationsGeraeteID = feststehendeID("00000000-0000-0000-0000-000000000002")
    static let installationsZaehler: Int64 = 4

    static let sonstigesID = feststehendeID("00000000-0000-0000-0000-0000000000C1")
    static let freizeitID = feststehendeID("00000000-0000-0000-0000-0000000000C2")
    static let kinoID = feststehendeID("00000000-0000-0000-0000-0000000000C3")
    static let cineplexID = feststehendeID("00000000-0000-0000-0000-0000000000C4")
    static let girokontoID = feststehendeID("00000000-0000-0000-0000-0000000000C5")

    /// Reguläre, manuell erfasste Ausgabe – muss nach der Migration unverändert bleiben und
    /// zusätzlich `istAngeheftet == false` an ihrer Kategorie tragen (Kernprüfung der
    /// `.lightweight`-Migrationsstufe `SchemaV2` → `SchemaV3`).
    static let ausgabeRegulaerID = feststehendeID("00000000-0000-0000-0000-0000000000D1")
    static let ausgabeWiederkehrendID = feststehendeID("00000000-0000-0000-0000-0000000000D2")
    static let ausgabeImPapierkorbID = feststehendeID("00000000-0000-0000-0000-0000000000D3")

    static let erstelltAm = Date(timeIntervalSince1970: 1_755_000_000)
    static let geaendertAm = Date(timeIntervalSince1970: 1_755_600_000)

    /// Baut den `SchemaV2`-Fixture-Inhalt in einem frischen, nur an `SchemaV2` gebundenen Container
    /// an `url` auf und schließt ihn danach sauber, damit ein späterer Öffner
    /// (`AusgabenModelContainer.erzeugeAnURL`, gebunden an `SchemaV3` + `AusgabenMigrationPlan`) eine
    /// echte Migration durchläuft statt einen bereits aktuellen Store vorzufinden.
    static func erzeugeSchemaV2FixtureStore(an url: URL) throws {
        let konfiguration = ModelConfiguration(url: url)
        let container = try ModelContainer(
            for: Schema(versionedSchema: SchemaV2.self),
            migrationPlan: EmptyMigrationPlanV2.self,
            configurations: [konfiguration]
        )
        let context = ModelContext(container)

        context.insert(
            SchemaV2.SDInstallationszustand(
                id: UUID(),
                geraeteID: installationsGeraeteID,
                lokalerZaehler: installationsZaehler
            )
        )

        context.insert(
            SchemaV2.SDKategorie(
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
                archiviert: false
            )
        )
        context.insert(
            SchemaV2.SDKategorie(
                id: freizeitID,
                erstelltAm: erstelltAm,
                geaendertAm: erstelltAm,
                revision: 2,
                geraeteID: installationsGeraeteID,
                name: "Freizeit",
                symbol: "🎬",
                farbe: "#AF52DE",
                sortierung: 0,
                istSystemkategorie: false,
                archiviert: false
            )
        )
        context.insert(
            SchemaV2.SDUnterkategorie(
                id: kinoID,
                erstelltAm: erstelltAm,
                geaendertAm: erstelltAm,
                revision: 3,
                geraeteID: installationsGeraeteID,
                elternKategorieID: freizeitID,
                name: "Kino",
                symbol: nil,
                farbe: nil,
                sortierung: 0,
                archiviert: false
            )
        )
        context.insert(
            SchemaV2.SDHaendler(
                id: cineplexID,
                erstelltAm: erstelltAm,
                geaendertAm: erstelltAm,
                revision: 4,
                geraeteID: installationsGeraeteID,
                anzeigename: "Cineplex",
                archiviert: false
            )
        )
        context.insert(
            SchemaV2.SDZahlungsquelle(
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
            SchemaV2.SDAusgabe(
                id: ausgabeRegulaerID,
                erstelltAm: erstelltAm,
                geaendertAm: geaendertAm,
                revision: 6,
                geraeteID: installationsGeraeteID,
                betragCent: 1550,
                waehrungscode: "EUR",
                datum: erstelltAm,
                kategorieID: freizeitID,
                unterkategorieID: kinoID,
                haendlerID: cineplexID,
                zahlungsquelleID: girokontoID,
                notiz: "Filmabend",
                herkunft: "manuell",
                geloeschtAm: nil
            )
        )
        context.insert(
            SchemaV2.SDAusgabe(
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
            SchemaV2.SDAusgabe(
                id: ausgabeImPapierkorbID,
                erstelltAm: erstelltAm,
                geaendertAm: geaendertAm,
                revision: 8,
                geraeteID: installationsGeraeteID,
                betragCent: 250,
                waehrungscode: "EUR",
                datum: erstelltAm,
                kategorieID: freizeitID,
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

/// Leerer Migrationsplan mit genau `SchemaV2` als einziger (aktueller) Version – für die einmalige
/// Neuanlage des Fixture-Stores, der selbst noch keine Migration durchlaufen soll.
enum EmptyMigrationPlanV2: SchemaMigrationPlan {
    static var schemas: [any VersionedSchema.Type] { [SchemaV2.self] }
    static var stages: [MigrationStage] { [] }
}
