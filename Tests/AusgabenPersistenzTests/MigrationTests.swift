import AusgabenDomain
import AusgabenPersistenz
import Foundation
import SwiftData
import Testing

/// Echte Migrationstests gegen den eingecheckten `SchemaV1`-Fixture-Store (ADR-003 §6: „Ein
/// Migrationstest lädt jeden dieser Stände und prüft nach der Migration die Datenwerte – nicht nur,
/// dass das Öffnen gelingt"). Die erwarteten Werte sind `SchemaV1FixtureDaten` entnommen, die
/// zugleich den Fixture-Store erzeugt hat.
@Suite("Migration SchemaV1 -> SchemaV2")
struct MigrationTests {
    /// Kopiert den eingecheckten, schreibgeschützten Fixture-Store in ein temporäres, beschreibbares
    /// Verzeichnis: Das Öffnen mit dem produktiven Migrationsplan schreibt (Migration, WAL-Dateien),
    /// was am Original im Testbundle weder nötig noch zulässig ist.
    private func migrierterSpeicher() throws -> SwiftDataSpeicher {
        guard
            let fixtureURL = Bundle.module.url(
                forResource: "ausgaben-schema-v1",
                withExtension: "store",
                subdirectory: "Fixtures/SchemaV1"
            )
        else {
            Issue.record("Fixture-Store nicht im Testbundle gefunden")
            throw MigrationTestFehler.fixtureFehlt
        }
        let arbeitsVerzeichnis = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: arbeitsVerzeichnis, withIntermediateDirectories: true)
        let arbeitsURL = arbeitsVerzeichnis.appendingPathComponent("ausgaben-schema-v1.store")
        try FileManager.default.copyItem(at: fixtureURL, to: arbeitsURL)

        let container = try AusgabenModelContainer.erzeugeAnURL(arbeitsURL)
        return SwiftDataSpeicher(container: container)
    }

    private enum MigrationTestFehler: Error {
        case fixtureFehlt
    }

    @Test("Installationszustand bleibt über die Migration hinweg unverändert erhalten")
    func testInstallationszustandUnveraendert() async throws {
        let speicher = try migrierterSpeicher()
        let zustand = try await speicher.lesen()
        #expect(zustand.geraeteID == SchemaV1FixtureDaten.installationsGeraeteID)
        #expect(zustand.lokalerZaehler == SchemaV1FixtureDaten.installationsZaehler)
    }

    @Test("Kategorien, Unterkategorie, Händler und Zahlungsquelle behalten ihre Werte")
    func testStammdatenWerteBleibenErhalten() async throws {
        let speicher = try migrierterSpeicher()
        let kategorieRepository: any KategorieRepository = speicher
        let unterkategorieRepository: any UnterkategorieRepository = speicher
        let haendlerRepository: any HaendlerRepository = speicher
        let zahlungsquelleRepository: any ZahlungsquelleRepository = speicher

        let sonstiges = try #require(await kategorieRepository.finden(id: SchemaV1FixtureDaten.sonstigesID))
        #expect(sonstiges.name == "Sonstiges")
        #expect(sonstiges.istSystemkategorie)

        let lebensmittel = try #require(await kategorieRepository.finden(id: SchemaV1FixtureDaten.lebensmittelID))
        #expect(lebensmittel.name == "Lebensmittel")
        #expect(lebensmittel.symbol == "🛒")
        #expect(lebensmittel.farbe == "#4CAF50")

        let alleKategorien = try await kategorieRepository.alle(einschliesslichArchivierter: true)
        #expect(alleKategorien.count == 2)

        let supermarkt = try #require(
            await unterkategorieRepository.finden(id: SchemaV1FixtureDaten.supermarktID)
        )
        #expect(supermarkt.name == "Supermarkt")
        #expect(supermarkt.elternKategorieID == SchemaV1FixtureDaten.lebensmittelID)

        let edeka = try #require(await haendlerRepository.finden(id: SchemaV1FixtureDaten.edekaID))
        #expect(edeka.anzeigename == "Edeka")

        let bargeld = try #require(
            await zahlungsquelleRepository.finden(id: SchemaV1FixtureDaten.bargeldID)
        )
        #expect(bargeld.name == "Bargeld")
        #expect(bargeld.symbol == "💶")
    }

    @Test("Die .custom-Migrationsstufe normalisiert eine nur aus Leerraum bestehende Notiz auf nil")
    func testLeereNotizWirdNormalisiert() async throws {
        let speicher = try migrierterSpeicher()
        let ausgabeRepository: any AusgabeRepository = speicher
        let ausgabe = try #require(
            await ausgabeRepository.finden(id: SchemaV1FixtureDaten.ausgabeMitLeererNotizID)
        )
        #expect(ausgabe.notiz == nil)
        #expect(ausgabe.betrag.cent == 1234)
        #expect(ausgabe.kategorieID == SchemaV1FixtureDaten.lebensmittelID)
        #expect(ausgabe.unterkategorieID == SchemaV1FixtureDaten.supermarktID)
        #expect(ausgabe.haendlerID == SchemaV1FixtureDaten.edekaID)
        #expect(ausgabe.zahlungsquelleID == SchemaV1FixtureDaten.bargeldID)
        #expect(ausgabe.herkunft == .manuell)
        #expect(ausgabe.geloeschtAm == nil)
    }

    @Test("Eine nicht leere Notiz bleibt über die Migration hinweg unverändert")
    func testNichtLeereNotizBleibtUnveraendert() async throws {
        let speicher = try migrierterSpeicher()
        let ausgabeRepository: any AusgabeRepository = speicher
        let ausgabe = try #require(
            await ausgabeRepository.finden(id: SchemaV1FixtureDaten.ausgabeWiederkehrendID)
        )
        #expect(ausgabe.notiz == "Automatisch erzeugt")
        #expect(ausgabe.betrag.cent == 500)
        #expect(ausgabe.herkunft == .wiederkehrend)
        #expect(ausgabe.kategorieID == SchemaV1FixtureDaten.sonstigesID)
    }

    @Test("Die Papierkorb-Markierung einer gelöschten Ausgabe bleibt über die Migration erhalten")
    func testPapierkorbMarkierungBleibtErhalten() async throws {
        let speicher = try migrierterSpeicher()
        let ausgabeRepository: any AusgabeRepository = speicher
        let ausgabe = try #require(
            await ausgabeRepository.finden(id: SchemaV1FixtureDaten.ausgabeImPapierkorbID)
        )
        #expect(ausgabe.geloeschtAm != nil)
        #expect(ausgabe.betrag.cent == 999)
    }

    @Test("Alle drei migrierten Ausgaben sind über die Suche im Papierkorb-Filter korrekt sichtbar")
    func testSucheNachMigrationFiltertKorrekt() async throws {
        let speicher = try migrierterSpeicher()
        let ausgabeRepository: any AusgabeRepository = speicher

        let aktive = try await ausgabeRepository.suchen(AusgabenFilter(nurPapierkorb: false))
        #expect(aktive.count == 2)

        let papierkorb = try await ausgabeRepository.suchen(AusgabenFilter(nurPapierkorb: true))
        #expect(papierkorb.count == 1)
        #expect(papierkorb.first?.metadaten.id == SchemaV1FixtureDaten.ausgabeImPapierkorbID)
    }
}
