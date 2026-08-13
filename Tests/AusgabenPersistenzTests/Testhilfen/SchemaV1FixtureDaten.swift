import AusgabenPersistenz
import Foundation
import SwiftData

/// Feste, dokumentierte IDs und Werte des `SchemaV1`-Fixture-Stores unter
/// `Fixtures/SchemaV1/ausgaben-schema-v1.store`. Migrationstests vergleichen die migrierten Zeilen
/// gegen genau diese Werte – deshalb müssen sie mit `erzeugeSchemaV1FixtureStore(an:)` unten
/// übereinstimmen.
///
/// **Nicht Teil der regulären Testausführung:** `erzeugeSchemaV1FixtureStore(an:)` erzeugt einen
/// neuen Store und wird nur einmalig manuell aufgerufen, um den eingecheckten Fixture-Store zu
/// (re-)generieren – z. B. wenn ein künftiges `SchemaV3` einen weiteren Fixture-Stand für `SchemaV2`
/// braucht. Ein Test, der diese Funktion aufruft, würde bei jedem Lauf die eingecheckte Datei
/// überschreiben, was den Sinn eines dauerhaften Fixtures (ADR-003 §6) zunichtemachen würde.
enum SchemaV1FixtureDaten {
    /// Erzeugt eine feste `UUID` aus einer bekannten, gültigen Zeichenkette. Der Vorgabewert
    /// `UUID()` in `??` ist reine Formsache für den Compiler (`UUID(uuidString:)` liefert ein
    /// Optional) – er kann für die unten fest verdrahteten, gültigen Zeichenketten nie greifen und
    /// ersetzt so einen sonst nötigen, von `NeverForceUnwrap` verbotenen `!`.
    private static func feststehendeID(_ zeichenkette: String) -> UUID {
        UUID(uuidString: zeichenkette) ?? UUID()
    }

    static let installationsGeraeteID = feststehendeID("00000000-0000-0000-0000-000000000001")
    static let installationsZaehler: Int64 = 5

    static let sonstigesID = feststehendeID("00000000-0000-0000-0000-0000000000A1")
    static let lebensmittelID = feststehendeID("00000000-0000-0000-0000-0000000000A2")
    static let supermarktID = feststehendeID("00000000-0000-0000-0000-0000000000A3")
    static let edekaID = feststehendeID("00000000-0000-0000-0000-0000000000A4")
    static let bargeldID = feststehendeID("00000000-0000-0000-0000-0000000000A5")

    /// Ausgabe mit nur aus Leerraum bestehender Notiz – muss nach der Migration `notiz == nil` tragen
    /// (Kernprüfung der `.custom`-Migrationsstufe, siehe `AusgabenMigrationPlan`).
    static let ausgabeMitLeererNotizID = feststehendeID("00000000-0000-0000-0000-0000000000B1")
    /// Wiederkehrend erzeugte Ausgabe mit nicht leerer Notiz – muss nach der Migration unverändert
    /// bleiben.
    static let ausgabeWiederkehrendID = feststehendeID("00000000-0000-0000-0000-0000000000B2")
    /// Ausgabe im Papierkorb (`geloeschtAm` gesetzt) – muss die Markierung über die Migration hinweg
    /// behalten.
    static let ausgabeImPapierkorbID = feststehendeID("00000000-0000-0000-0000-0000000000B3")

    static let erstelltAm = Date(timeIntervalSince1970: 1_754_000_000)  // 2025-08-01, UTC-Mitternacht-nah
    static let geaendertAm = Date(timeIntervalSince1970: 1_754_600_000)

    /// Baut den `SchemaV1`-Fixture-Inhalt in einem frischen, nur an `SchemaV1` gebundenen Container
    /// an `url` auf und schließt ihn danach (Prozessende/Deinit) sauber, damit ein späterer Öffner
    /// (`AusgabenModelContainer.erzeugeAnURL`, gebunden an `SchemaV2` + `AusgabenMigrationPlan`) eine
    /// echte Migration durchläuft statt einen bereits aktuellen Store vorzufinden.
    static func erzeugeSchemaV1FixtureStore(an url: URL) throws {
        let konfiguration = ModelConfiguration(url: url)
        let container = try ModelContainer(
            for: Schema(versionedSchema: SchemaV1.self),
            migrationPlan: EmptyMigrationPlan.self,
            configurations: [konfiguration]
        )
        let context = ModelContext(container)

        context.insert(
            SchemaV1.SDInstallationszustand(
                id: UUID(),
                geraeteID: installationsGeraeteID,
                lokalerZaehler: installationsZaehler
            )
        )

        context.insert(
            SchemaV1.SDKategorie(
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
            SchemaV1.SDKategorie(
                id: lebensmittelID,
                erstelltAm: erstelltAm,
                geaendertAm: erstelltAm,
                revision: 2,
                geraeteID: installationsGeraeteID,
                name: "Lebensmittel",
                symbol: "🛒",
                farbe: "#4CAF50",
                sortierung: 0,
                istSystemkategorie: false,
                archiviert: false
            )
        )
        context.insert(
            SchemaV1.SDUnterkategorie(
                id: supermarktID,
                erstelltAm: erstelltAm,
                geaendertAm: erstelltAm,
                revision: 3,
                geraeteID: installationsGeraeteID,
                elternKategorieID: lebensmittelID,
                name: "Supermarkt",
                symbol: nil,
                farbe: nil,
                sortierung: 0,
                archiviert: false
            )
        )
        context.insert(
            SchemaV1.SDHaendler(
                id: edekaID,
                erstelltAm: erstelltAm,
                geaendertAm: erstelltAm,
                revision: 4,
                geraeteID: installationsGeraeteID,
                anzeigename: "Edeka",
                archiviert: false
            )
        )
        context.insert(
            SchemaV1.SDZahlungsquelle(
                id: bargeldID,
                erstelltAm: erstelltAm,
                geaendertAm: erstelltAm,
                revision: 5,
                geraeteID: installationsGeraeteID,
                name: "Bargeld",
                symbol: "💶",
                sortierung: 0,
                archiviert: false
            )
        )

        context.insert(
            SchemaV1.SDAusgabe(
                id: ausgabeMitLeererNotizID,
                erstelltAm: erstelltAm,
                geaendertAm: geaendertAm,
                revision: 6,
                geraeteID: installationsGeraeteID,
                betragCent: 1234,
                datum: erstelltAm,
                kategorieID: lebensmittelID,
                unterkategorieID: supermarktID,
                haendlerID: edekaID,
                zahlungsquelleID: bargeldID,
                notiz: "   ",
                herkunft: "manuell",
                geloeschtAm: nil
            )
        )
        context.insert(
            SchemaV1.SDAusgabe(
                id: ausgabeWiederkehrendID,
                erstelltAm: erstelltAm,
                geaendertAm: geaendertAm,
                revision: 7,
                geraeteID: installationsGeraeteID,
                betragCent: 500,
                datum: erstelltAm,
                kategorieID: sonstigesID,
                unterkategorieID: nil,
                haendlerID: nil,
                zahlungsquelleID: nil,
                notiz: "Automatisch erzeugt",
                herkunft: "wiederkehrend",
                geloeschtAm: nil
            )
        )
        context.insert(
            SchemaV1.SDAusgabe(
                id: ausgabeImPapierkorbID,
                erstelltAm: erstelltAm,
                geaendertAm: geaendertAm,
                revision: 8,
                geraeteID: installationsGeraeteID,
                betragCent: 999,
                datum: erstelltAm,
                kategorieID: lebensmittelID,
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

/// Leerer Migrationsplan mit genau `SchemaV1` als einziger (aktueller) Version – für die einmalige
/// Neuanlage des Fixture-Stores, der selbst noch keine Migration durchlaufen soll.
enum EmptyMigrationPlan: SchemaMigrationPlan {
    static var schemas: [any VersionedSchema.Type] { [SchemaV1.self] }
    static var stages: [MigrationStage] { [] }
}
