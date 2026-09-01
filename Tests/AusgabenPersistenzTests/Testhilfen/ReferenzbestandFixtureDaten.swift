import AusgabenDomain
import AusgabenPersistenz
import AusgabenTestunterstuetzung
import Foundation
import SwiftData

/// Baut den eingecheckten K14-Referenzbestand-Fixture-Store unter
/// `Fixtures/Referenzbestand/ausgaben-referenzbestand.store` (P9-Akzeptanzmatrix Entscheidung 11).
///
/// **Nicht Teil der regulären Testausführung:** `erzeugeReferenzbestandFixtureStore(an:)` erzeugt
/// einen neuen Store und wird nur einmalig manuell aufgerufen, um den eingecheckten Store zu
/// (re-)generieren – analog `SchemaV1FixtureDaten.erzeugeSchemaV1FixtureStore(an:)`. Ein Test, der
/// diese Funktion aufruft, würde bei jedem Lauf die eingecheckte Datei überschreiben.
///
/// Schreibt die Zeilen direkt über die `SchemaV5`-Modelltypen statt über die einzeln vergebenden
/// `AusgabeRepository`/`KategorieRepository`-Methoden: 25.365 einzelne, aktor-isolierte
/// `speichern(_:heute:)`-Aufrufe (je einer eigenen `save()`-Transaktion) wären für eine einmalige
/// Fixture-Erzeugung unnötig langsam. Die Werte selbst stammen unverändert aus
/// `ReferenzbestandGenerator.erzeugen()` – dieselben Metadaten (`id`, Änderungskennung), die auch ein
/// Repository-Aufruf vergeben hätte, hier nur direkt eingesetzt statt neu berechnet.
enum ReferenzbestandFixtureDaten {
    static let ressourcenname = "ausgaben-referenzbestand"
    static let unterverzeichnis = "Fixtures/Referenzbestand"

    static func erzeugeReferenzbestandFixtureStore(an url: URL) throws {
        let bestand = try ReferenzbestandGenerator.erzeugen()
        let konfiguration = ModelConfiguration(url: url)
        let container = try ModelContainer(
            for: Schema(versionedSchema: SchemaV5.self),
            migrationPlan: LeererReferenzbestandMigrationsplan.self,
            configurations: [konfiguration]
        )
        let context = ModelContext(container)

        for kategorie in bestand.kategorien {
            context.insert(
                SchemaV5.SDKategorie(
                    id: kategorie.metadaten.id,
                    erstelltAm: kategorie.metadaten.erstelltAm.alsUTCDatum(),
                    geaendertAm: kategorie.metadaten.geaendertAm.alsUTCDatum(),
                    revision: kategorie.metadaten.aenderungskennung.revision,
                    geraeteID: kategorie.metadaten.aenderungskennung.geraeteID,
                    name: kategorie.name,
                    symbol: kategorie.symbol,
                    farbe: kategorie.farbe,
                    sortierung: kategorie.sortierung,
                    istSystemkategorie: kategorie.istSystemkategorie,
                    archiviert: kategorie.archiviert,
                    istAngeheftet: kategorie.istAngeheftet
                )
            )
        }

        for unterkategorie in bestand.unterkategorien {
            context.insert(
                SchemaV5.SDUnterkategorie(
                    id: unterkategorie.metadaten.id,
                    erstelltAm: unterkategorie.metadaten.erstelltAm.alsUTCDatum(),
                    geaendertAm: unterkategorie.metadaten.geaendertAm.alsUTCDatum(),
                    revision: unterkategorie.metadaten.aenderungskennung.revision,
                    geraeteID: unterkategorie.metadaten.aenderungskennung.geraeteID,
                    elternKategorieID: unterkategorie.elternKategorieID,
                    name: unterkategorie.name,
                    symbol: unterkategorie.symbol,
                    farbe: unterkategorie.farbe,
                    sortierung: unterkategorie.sortierung,
                    archiviert: unterkategorie.archiviert
                )
            )
        }

        for haendler in bestand.haendler {
            context.insert(
                SchemaV5.SDHaendler(
                    id: haendler.metadaten.id,
                    erstelltAm: haendler.metadaten.erstelltAm.alsUTCDatum(),
                    geaendertAm: haendler.metadaten.geaendertAm.alsUTCDatum(),
                    revision: haendler.metadaten.aenderungskennung.revision,
                    geraeteID: haendler.metadaten.aenderungskennung.geraeteID,
                    anzeigename: haendler.anzeigename,
                    archiviert: haendler.archiviert
                )
            )
        }

        for ausgabe in bestand.ausgaben {
            context.insert(
                SchemaV5.SDAusgabe(
                    id: ausgabe.metadaten.id,
                    erstelltAm: ausgabe.metadaten.erstelltAm.alsUTCDatum(),
                    geaendertAm: ausgabe.metadaten.geaendertAm.alsUTCDatum(),
                    revision: ausgabe.metadaten.aenderungskennung.revision,
                    geraeteID: ausgabe.metadaten.aenderungskennung.geraeteID,
                    betragCent: ausgabe.betrag.cent,
                    waehrungscode: Geldbetrag.waehrung,
                    datum: ausgabe.datum.alsUTCDatum(),
                    kategorieID: ausgabe.kategorieID,
                    unterkategorieID: ausgabe.unterkategorieID,
                    haendlerID: ausgabe.haendlerID,
                    zahlungsquelleID: ausgabe.zahlungsquelleID,
                    notiz: ausgabe.notiz,
                    herkunft: ausgabe.herkunft == .wiederkehrend ? "wiederkehrend" : "manuell",
                    geloeschtAm: nil
                )
            )
        }

        try context.save()
    }
}

/// Leerer Migrationsplan mit `SchemaV5` als einziger (aktueller) Version – für die einmalige Neuanlage
/// des Fixture-Stores, der bereits im aktuellen Schema entsteht und keine Migration durchlaufen soll.
enum LeererReferenzbestandMigrationsplan: SchemaMigrationPlan {
    static var schemas: [any VersionedSchema.Type] { [SchemaV5.self] }
    static var stages: [MigrationStage] { [] }
}
