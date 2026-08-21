import AusgabenDomain
import AusgabenPersistenz
import Foundation
import SwiftData
import Testing

/// Öffnet eine Kopie eines eingecheckten, schreibgeschützten Fixture-Stores in einem temporären,
/// beschreibbaren Verzeichnis und lässt ihn den vollständigen produktiven Migrationsplan durchlaufen
/// (ADR-003 §6: „Ein Migrationstest lädt jeden [Fixture-]Stand und prüft nach der Migration die
/// Datenwerte – nicht nur, dass das Öffnen gelingt").
///
/// Gemeinsam für beide Migrationstest-Suiten unten, weil beide Fixture-Quellen (`SchemaV1`,
/// `SchemaV2`) exakt dasselbe Kopier-/Öffnen-Muster brauchen, nur mit unterschiedlichem
/// Ressourcennamen/-unterverzeichnis.
func migrierterSpeicherFuerFixture(ressource: String, unterverzeichnis: String) throws -> SwiftDataSpeicher {
    guard
        let fixtureURL = Bundle.module.url(
            forResource: ressource,
            withExtension: "store",
            subdirectory: unterverzeichnis
        )
    else {
        Issue.record("Fixture-Store nicht im Testbundle gefunden: \(unterverzeichnis)/\(ressource).store")
        throw MigrationTestFehler.fixtureFehlt
    }
    let arbeitsVerzeichnis = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    try FileManager.default.createDirectory(at: arbeitsVerzeichnis, withIntermediateDirectories: true)
    let arbeitsURL = arbeitsVerzeichnis.appendingPathComponent("\(ressource).store")
    try FileManager.default.copyItem(at: fixtureURL, to: arbeitsURL)

    let container = try AusgabenModelContainer.erzeugeAnURL(arbeitsURL)
    return SwiftDataSpeicher(container: container)
}

enum MigrationTestFehler: Error {
    case fixtureFehlt
}

/// Migrationstests gegen den eingecheckten `SchemaV1`-Fixture-Store – durchläuft beide Stufen des
/// produktiven Migrationsplans (`SchemaV1` → `SchemaV2` → `SchemaV3`). Die erwarteten Werte sind
/// `SchemaV1FixtureDaten` entnommen, die zugleich den Fixture-Store erzeugt hat.
@Suite("Migration SchemaV1 -> SchemaV3")
struct MigrationVonSchemaV1Tests {
    private func migrierterSpeicher() throws -> SwiftDataSpeicher {
        try migrierterSpeicherFuerFixture(ressource: "ausgaben-schema-v1", unterverzeichnis: "Fixtures/SchemaV1")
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
        #expect(
            !sonstiges.istAngeheftet, "Ein SchemaV1-Bestand kennt kein Anheften – muss nach der Migration false sein.")

        let lebensmittel = try #require(await kategorieRepository.finden(id: SchemaV1FixtureDaten.lebensmittelID))
        #expect(lebensmittel.name == "Lebensmittel")
        #expect(lebensmittel.symbol == "🛒")
        #expect(lebensmittel.farbe == "#4CAF50")
        #expect(!lebensmittel.istAngeheftet)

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

/// Migrationstests gegen den eingecheckten `SchemaV2`-Fixture-Store – durchläuft ausschließlich die
/// `.lightweight`-Stufe `SchemaV2` → `SchemaV3` (P5, `Kategorie.istAngeheftet`). Die erwarteten Werte
/// sind `SchemaV2FixtureDaten` entnommen.
@Suite("Migration SchemaV2 -> SchemaV3")
struct MigrationVonSchemaV2Tests {
    private func migrierterSpeicher() throws -> SwiftDataSpeicher {
        try migrierterSpeicherFuerFixture(ressource: "ausgaben-schema-v2", unterverzeichnis: "Fixtures/SchemaV2")
    }

    @Test("Installationszustand bleibt über die Migration hinweg unverändert erhalten")
    func testInstallationszustandUnveraendert() async throws {
        let speicher = try migrierterSpeicher()
        let zustand = try await speicher.lesen()
        #expect(zustand.geraeteID == SchemaV2FixtureDaten.installationsGeraeteID)
        #expect(zustand.lokalerZaehler == SchemaV2FixtureDaten.installationsZaehler)
    }

    @Test("Kategorien erhalten istAngeheftet == false, übrige Stammdaten behalten ihre Werte")
    func testStammdatenWerteBleibenErhalten() async throws {
        let speicher = try migrierterSpeicher()
        let kategorieRepository: any KategorieRepository = speicher
        let unterkategorieRepository: any UnterkategorieRepository = speicher
        let haendlerRepository: any HaendlerRepository = speicher
        let zahlungsquelleRepository: any ZahlungsquelleRepository = speicher

        let sonstiges = try #require(await kategorieRepository.finden(id: SchemaV2FixtureDaten.sonstigesID))
        #expect(sonstiges.name == "Sonstiges")
        #expect(sonstiges.istSystemkategorie)
        #expect(!sonstiges.istAngeheftet)

        let freizeit = try #require(await kategorieRepository.finden(id: SchemaV2FixtureDaten.freizeitID))
        #expect(freizeit.name == "Freizeit")
        #expect(freizeit.symbol == "🎬")
        #expect(freizeit.farbe == "#AF52DE")
        #expect(
            !freizeit.istAngeheftet,
            "SchemaV2 kennt kein Anheften – die .lightweight-Migration muss den Attribut-Vorgabewert false liefern."
        )

        let alleKategorien = try await kategorieRepository.alle(einschliesslichArchivierter: true)
        #expect(alleKategorien.count == 2)

        let kino = try #require(await unterkategorieRepository.finden(id: SchemaV2FixtureDaten.kinoID))
        #expect(kino.name == "Kino")
        #expect(kino.elternKategorieID == SchemaV2FixtureDaten.freizeitID)

        let cineplex = try #require(await haendlerRepository.finden(id: SchemaV2FixtureDaten.cineplexID))
        #expect(cineplex.anzeigename == "Cineplex")

        let girokonto = try #require(await zahlungsquelleRepository.finden(id: SchemaV2FixtureDaten.girokontoID))
        #expect(girokonto.name == "Girokonto")
        #expect(girokonto.symbol == "creditcard")
    }

    @Test("Eine reguläre Ausgabe bleibt über die Migration hinweg unverändert")
    func testRegulaereAusgabeBleibtUnveraendert() async throws {
        let speicher = try migrierterSpeicher()
        let ausgabeRepository: any AusgabeRepository = speicher
        let ausgabe = try #require(await ausgabeRepository.finden(id: SchemaV2FixtureDaten.ausgabeRegulaerID))
        #expect(ausgabe.betrag.cent == 1550)
        #expect(ausgabe.notiz == "Filmabend")
        #expect(ausgabe.kategorieID == SchemaV2FixtureDaten.freizeitID)
        #expect(ausgabe.unterkategorieID == SchemaV2FixtureDaten.kinoID)
        #expect(ausgabe.haendlerID == SchemaV2FixtureDaten.cineplexID)
        #expect(ausgabe.zahlungsquelleID == SchemaV2FixtureDaten.girokontoID)
        #expect(ausgabe.herkunft == .manuell)
        #expect(ausgabe.geloeschtAm == nil)
    }

    @Test("Eine wiederkehrend erzeugte Ausgabe bleibt über die Migration hinweg unverändert")
    func testWiederkehrendeAusgabeBleibtUnveraendert() async throws {
        let speicher = try migrierterSpeicher()
        let ausgabeRepository: any AusgabeRepository = speicher
        let ausgabe = try #require(await ausgabeRepository.finden(id: SchemaV2FixtureDaten.ausgabeWiederkehrendID))
        #expect(ausgabe.betrag.cent == 999)
        #expect(ausgabe.herkunft == .wiederkehrend)
        #expect(ausgabe.kategorieID == SchemaV2FixtureDaten.sonstigesID)
    }

    @Test("Die Papierkorb-Markierung einer gelöschten Ausgabe bleibt über die Migration erhalten")
    func testPapierkorbMarkierungBleibtErhalten() async throws {
        let speicher = try migrierterSpeicher()
        let ausgabeRepository: any AusgabeRepository = speicher
        let ausgabe = try #require(await ausgabeRepository.finden(id: SchemaV2FixtureDaten.ausgabeImPapierkorbID))
        #expect(ausgabe.geloeschtAm != nil)
        #expect(ausgabe.betrag.cent == 250)
    }

    @Test("Alle drei migrierten Ausgaben sind über die Suche im Papierkorb-Filter korrekt sichtbar")
    func testSucheNachMigrationFiltertKorrekt() async throws {
        let speicher = try migrierterSpeicher()
        let ausgabeRepository: any AusgabeRepository = speicher

        let aktive = try await ausgabeRepository.suchen(AusgabenFilter(nurPapierkorb: false))
        #expect(aktive.count == 2)

        let papierkorb = try await ausgabeRepository.suchen(AusgabenFilter(nurPapierkorb: true))
        #expect(papierkorb.count == 1)
        #expect(papierkorb.first?.metadaten.id == SchemaV2FixtureDaten.ausgabeImPapierkorbID)
    }
}

/// Migrationstests gegen den eingecheckten `SchemaV3`-Fixture-Store – durchläuft ausschließlich die
/// `.lightweight`-Stufe `SchemaV3` → `SchemaV4` (P6, `SDGrabstein`). Die erwarteten Werte sind
/// `SchemaV3FixtureDaten` entnommen. Grabstein-freier Ausgangszustand (Grabsteine existieren als
/// Konzept erst ab `SchemaV4`) – die Migration prüft die reine Struktur-Erweiterung.
@Suite("Migration SchemaV3 -> SchemaV4")
struct MigrationVonSchemaV3Tests {
    private func migrierterSpeicher() throws -> SwiftDataSpeicher {
        try migrierterSpeicherFuerFixture(ressource: "ausgaben-schema-v3", unterverzeichnis: "Fixtures/SchemaV3")
    }

    @Test("Installationszustand bleibt über die Migration hinweg unverändert erhalten")
    func testInstallationszustandUnveraendert() async throws {
        let speicher = try migrierterSpeicher()
        let zustand = try await speicher.lesen()
        #expect(zustand.geraeteID == SchemaV3FixtureDaten.installationsGeraeteID)
        #expect(zustand.lokalerZaehler == SchemaV3FixtureDaten.installationsZaehler)
    }

    @Test("Kategorien, Unterkategorie, Händler und Zahlungsquelle behalten ihre Werte")
    func testStammdatenWerteBleibenErhalten() async throws {
        let speicher = try migrierterSpeicher()
        let kategorieRepository: any KategorieRepository = speicher
        let unterkategorieRepository: any UnterkategorieRepository = speicher
        let haendlerRepository: any HaendlerRepository = speicher
        let zahlungsquelleRepository: any ZahlungsquelleRepository = speicher

        let sonstiges = try #require(await kategorieRepository.finden(id: SchemaV3FixtureDaten.sonstigesID))
        #expect(sonstiges.name == "Sonstiges")
        #expect(sonstiges.istSystemkategorie)

        let wohnen = try #require(await kategorieRepository.finden(id: SchemaV3FixtureDaten.wohnenID))
        #expect(wohnen.name == "Wohnen")
        #expect(wohnen.symbol == "🏠")
        #expect(wohnen.istAngeheftet)

        let miete = try #require(await unterkategorieRepository.finden(id: SchemaV3FixtureDaten.mieteID))
        #expect(miete.name == "Miete")
        #expect(miete.elternKategorieID == SchemaV3FixtureDaten.wohnenID)

        let vermieter = try #require(await haendlerRepository.finden(id: SchemaV3FixtureDaten.vermieterID))
        #expect(vermieter.anzeigename == "Hausverwaltung")

        let girokonto = try #require(await zahlungsquelleRepository.finden(id: SchemaV3FixtureDaten.girokontoID))
        #expect(girokonto.name == "Girokonto")
    }

    @Test("Ausgaben bleiben über die Migration hinweg unverändert, inklusive Papierkorb-Markierung")
    func testAusgabenBleibenUnveraendert() async throws {
        let speicher = try migrierterSpeicher()
        let ausgabeRepository: any AusgabeRepository = speicher

        let regulaer = try #require(await ausgabeRepository.finden(id: SchemaV3FixtureDaten.ausgabeRegulaerID))
        #expect(regulaer.betrag.cent == 89000)
        #expect(regulaer.notiz == "August")
        #expect(regulaer.geloeschtAm == nil)

        let papierkorb = try #require(await ausgabeRepository.finden(id: SchemaV3FixtureDaten.ausgabeImPapierkorbID))
        #expect(papierkorb.geloeschtAm != nil)
    }

    @Test("Die neue Grabstein-Tabelle ist nach der Migration leer, aber lesbar")
    func testGrabsteinTabelleIstLeerAberLesbar() async throws {
        let speicher = try migrierterSpeicher()
        let grabsteinRepository: any GrabsteinRepository = speicher
        let grabsteine = try await grabsteinRepository.alle()
        #expect(grabsteine.isEmpty)
    }

    @Test("endgueltigLoeschen funktioniert nach der Migration unmittelbar auf dem migrierten Bestand")
    func testEndgueltigLoeschenFunktioniertNachMigration() async throws {
        let speicher = try migrierterSpeicher()
        let ausgabeRepository: any AusgabeRepository = speicher
        let heute = try Kalendertag(jahr: 2026, monat: 9, tag: 1)
        let grabstein = try await ausgabeRepository.endgueltigLoeschen(
            ausgabeID: SchemaV3FixtureDaten.ausgabeImPapierkorbID,
            heute: heute
        )
        #expect(grabstein.id == SchemaV3FixtureDaten.ausgabeImPapierkorbID)
        #expect(try await ausgabeRepository.finden(id: SchemaV3FixtureDaten.ausgabeImPapierkorbID) == nil)
    }
}

/// Migrationstests gegen den eingecheckten `SchemaV4`-Fixture-Store – durchläuft ausschließlich die
/// `.lightweight`-Stufe `SchemaV4` → `SchemaV5` (P7, vier neue Wiederholungs-Tabellen). Die erwarteten
/// Werte sind `SchemaV4FixtureDaten` entnommen. Wiederholungs-frei im Ausgangszustand (das Konzept
/// existiert erst ab `SchemaV5`) – die Migration prüft die reine Struktur-Erweiterung.
@Suite("Migration SchemaV4 -> SchemaV5")
struct MigrationVonSchemaV4Tests {
    private func migrierterSpeicher() throws -> SwiftDataSpeicher {
        try migrierterSpeicherFuerFixture(ressource: "ausgaben-schema-v4", unterverzeichnis: "Fixtures/SchemaV4")
    }

    @Test("Installationszustand bleibt über die Migration hinweg unverändert erhalten")
    func testInstallationszustandUnveraendert() async throws {
        let speicher = try migrierterSpeicher()
        let zustand = try await speicher.lesen()
        #expect(zustand.geraeteID == SchemaV4FixtureDaten.installationsGeraeteID)
        #expect(zustand.lokalerZaehler == SchemaV4FixtureDaten.installationsZaehler)
    }

    @Test("Stammdaten und Ausgaben behalten ihre Werte")
    func testStammdatenUndAusgabenBleibenErhalten() async throws {
        let speicher = try migrierterSpeicher()
        let kategorieRepository: any KategorieRepository = speicher
        let ausgabeRepository: any AusgabeRepository = speicher
        let grabsteinRepository: any GrabsteinRepository = speicher

        let wohnen = try #require(await kategorieRepository.finden(id: SchemaV4FixtureDaten.wohnenID))
        #expect(wohnen.name == "Wohnen")

        let regulaer = try #require(await ausgabeRepository.finden(id: SchemaV4FixtureDaten.ausgabeRegulaerID))
        #expect(regulaer.betrag.cent == 89000)
        #expect(regulaer.geloeschtAm == nil)

        let papierkorb = try #require(
            await ausgabeRepository.finden(id: SchemaV4FixtureDaten.ausgabeImPapierkorbID)
        )
        #expect(papierkorb.geloeschtAm != nil)

        let grabsteine = try await grabsteinRepository.alle()
        #expect(grabsteine.count == 1)
        #expect(grabsteine.first?.id == SchemaV4FixtureDaten.grabsteinID)
    }

    @Test("Die vier neuen Wiederholungs-Tabellen sind nach der Migration leer, aber lesbar")
    func testWiederholungsTabellenSindLeerAberLesbar() async throws {
        let speicher = try migrierterSpeicher()
        let serieRepository: any WiederholungsSerieRepository = speicher
        #expect(try await serieRepository.alle().isEmpty)
    }

    @Test("Ein vollständiger Erzeugungslauf funktioniert unmittelbar nach der Migration")
    func testErzeugungsLaufFunktioniertNachMigration() async throws {
        let speicher = try migrierterSpeicher()
        let heute = try Kalendertag(jahr: 2026, monat: 9, tag: 1)
        let erzeugung: any WiederholungsErzeugung = speicher
        let ergebnis = try await erzeugung.vollstaendigenLaufDurchfuehren(heute: heute)
        #expect(ergebnis.neueAusgabenJeSerie.isEmpty)

        let anlage: any WiederholungsRegelAnlage = speicher
        let vorlage = WiederholungsVorlage(
            betrag: try Geldbetrag(cent: 500),
            kategorieID: SchemaV4FixtureDaten.wohnenID
        )
        let (serie, _) = try await anlage.anlegen(
            name: "Test",
            startdatum: heute,
            intervall: try Wiederholungsintervall(einheit: .monate, vielfaches: 1),
            anker: nil,
            vorlage: vorlage,
            nacherzeugungsWahl: nil,
            heute: heute
        )
        let zweiterLauf = try await erzeugung.vollstaendigenLaufDurchfuehren(heute: heute)
        #expect(zweiterLauf.neueAusgabenJeSerie[serie.metadaten.id]?.count == 1)
    }
}
