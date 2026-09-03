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

/// T-18a: Prüft für einen migrierten Bestand, dass die in `SchemaV6` neu hinzugekommenen Attribute
/// ihre Vorgabewerte tragen. Die `.lightweight`-Stufe `migrationV5ZuV6` führt bewusst keinerlei
/// Wertetransformation aus (I-11): Ein Bestandshändler hat weder Standardkategorie noch Symbol oder
/// Logo, und **keine** Zahlungsquelle wird rückwirkend zur Standardquelle.
func pruefeSchemaV6Vorgabewerte(
    _ speicher: SwiftDataSpeicher,
    haendlerID: UUID,
    zahlungsquelleID: UUID
) async throws {
    let haendlerRepository: any HaendlerRepository = speicher
    let zahlungsquelleRepository: any ZahlungsquelleRepository = speicher

    let haendler = try #require(await haendlerRepository.finden(id: haendlerID))
    #expect(haendler.standardKategorieID == nil)
    #expect(haendler.symbol == nil)
    #expect(haendler.logo == nil)

    let zahlungsquelle = try #require(await zahlungsquelleRepository.finden(id: zahlungsquelleID))
    #expect(!zahlungsquelle.istStandard)

    let alleQuellen = try await zahlungsquelleRepository.alle(einschliesslichArchivierter: true)
    #expect(alleQuellen.allSatisfy { !$0.istStandard })
    let alleHaendler = try await haendlerRepository.alle(einschliesslichArchivierter: true)
    #expect(alleHaendler.allSatisfy { $0.standardKategorieID == nil && $0.symbol == nil && $0.logo == nil })
}

/// Migrationstests gegen den eingecheckten `SchemaV1`-Fixture-Store – durchläuft seit P9.1 alle fünf
/// Stufen des produktiven Migrationsplans bis `SchemaV6` (T-18a). Die erwarteten Werte sind
/// `SchemaV1FixtureDaten` entnommen, die zugleich den Fixture-Store erzeugt hat.
@Suite("Migration SchemaV1 -> SchemaV6")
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

    @Test("T-18a: Die neuen SchemaV6-Attribute tragen nach der Migration ihre Vorgabewerte")
    func testSchemaV6Vorgabewerte() async throws {
        try await pruefeSchemaV6Vorgabewerte(
            try migrierterSpeicher(),
            haendlerID: SchemaV1FixtureDaten.edekaID,
            zahlungsquelleID: SchemaV1FixtureDaten.bargeldID
        )
    }
}

/// Migrationstests gegen den eingecheckten `SchemaV2`-Fixture-Store – ab der `.lightweight`-Stufe
/// `SchemaV2` → `SchemaV3` (P5, `Kategorie.istAngeheftet`) seit P9.1 weiter bis `SchemaV6` (T-18a).
/// Die erwarteten Werte sind `SchemaV2FixtureDaten` entnommen.
@Suite("Migration SchemaV2 -> SchemaV6")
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

    @Test("T-18a: Die neuen SchemaV6-Attribute tragen nach der Migration ihre Vorgabewerte")
    func testSchemaV6Vorgabewerte() async throws {
        try await pruefeSchemaV6Vorgabewerte(
            try migrierterSpeicher(),
            haendlerID: SchemaV2FixtureDaten.cineplexID,
            zahlungsquelleID: SchemaV2FixtureDaten.girokontoID
        )
    }
}

/// Migrationstests gegen den eingecheckten `SchemaV3`-Fixture-Store – ab der `.lightweight`-Stufe
/// `SchemaV3` → `SchemaV4` (P6, `SDGrabstein`) seit P9.1 weiter bis `SchemaV6` (T-18a). Die erwarteten
/// Werte sind `SchemaV3FixtureDaten` entnommen. Grabstein-freier Ausgangszustand (Grabsteine
/// existieren als Konzept erst ab `SchemaV4`) – die Migration prüft die reine Struktur-Erweiterung.
@Suite("Migration SchemaV3 -> SchemaV6")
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

    @Test("T-18a: Die neuen SchemaV6-Attribute tragen nach der Migration ihre Vorgabewerte")
    func testSchemaV6Vorgabewerte() async throws {
        try await pruefeSchemaV6Vorgabewerte(
            try migrierterSpeicher(),
            haendlerID: SchemaV3FixtureDaten.vermieterID,
            zahlungsquelleID: SchemaV3FixtureDaten.girokontoID
        )
    }
}

/// Migrationstests gegen den eingecheckten `SchemaV4`-Fixture-Store – ab der `.lightweight`-Stufe
/// `SchemaV4` → `SchemaV5` (P7, vier neue Wiederholungs-Tabellen) seit P9.1 weiter bis `SchemaV6`
/// (T-18a). Die erwarteten Werte sind `SchemaV4FixtureDaten` entnommen. Wiederholungs-frei im
/// Ausgangszustand (das Konzept existiert erst ab `SchemaV5`) – die Migration prüft die reine
/// Struktur-Erweiterung.
@Suite("Migration SchemaV4 -> SchemaV6")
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

    @Test("T-18a: Die neuen SchemaV6-Attribute tragen nach der Migration ihre Vorgabewerte")
    func testSchemaV6Vorgabewerte() async throws {
        try await pruefeSchemaV6Vorgabewerte(
            try migrierterSpeicher(),
            haendlerID: SchemaV4FixtureDaten.vermieterID,
            zahlungsquelleID: SchemaV4FixtureDaten.girokontoID
        )
    }
}

/// T-18: Migrationstests gegen den eingecheckten `SchemaV5`-Fixture-Store – ab der `.lightweight`-Stufe
/// `SchemaV5` → `SchemaV6` (P9.1). Die erwarteten Werte sind `SchemaV5FixtureDaten` entnommen.
///
/// Anders als die vier älteren Fixtures ist dieser Ausgangsstand **vollständig belegt** (alle elf
/// `SchemaV5`-Tabellen, einschließlich Papierkorb, Grabstein und Wiederholungsdaten): Genau diese
/// Migration läuft auf dem Gerät über einen gewachsenen Bestand, und I-15 sagt zu, dass dabei nichts
/// verloren geht. Geprüft werden deshalb Datenwerte jeder Entität, nicht nur ein gelingendes Öffnen
/// (ADR-003 §6).
@Suite("Migration SchemaV5 -> SchemaV6")
struct MigrationVonSchemaV5Tests {
    private func migrierterSpeicher() throws -> SwiftDataSpeicher {
        try migrierterSpeicherFuerFixture(ressource: "ausgaben-schema-v5", unterverzeichnis: "Fixtures/SchemaV5")
    }

    @Test("Installationszustand bleibt über die Migration hinweg unverändert erhalten")
    func testInstallationszustandUnveraendert() async throws {
        let speicher = try migrierterSpeicher()
        let zustand = try await speicher.lesen()
        #expect(zustand.geraeteID == SchemaV5FixtureDaten.installationsGeraeteID)
        #expect(zustand.lokalerZaehler == SchemaV5FixtureDaten.installationsZaehler)
    }

    @Test("Kategorien und Unterkategorie behalten sämtliche Werte")
    func testKategorienBleibenErhalten() async throws {
        let speicher = try migrierterSpeicher()
        let kategorieRepository: any KategorieRepository = speicher
        let unterkategorieRepository: any UnterkategorieRepository = speicher

        let sonstiges = try #require(await kategorieRepository.finden(id: SchemaV5FixtureDaten.sonstigesID))
        #expect(sonstiges.name == "Sonstiges")
        #expect(sonstiges.istSystemkategorie)
        #expect(sonstiges.sortierung == 99)
        #expect(!sonstiges.istAngeheftet)

        let lebensmittel = try #require(await kategorieRepository.finden(id: SchemaV5FixtureDaten.lebensmittelID))
        #expect(lebensmittel.name == "Lebensmittel")
        #expect(lebensmittel.symbol == "🛒")
        #expect(lebensmittel.farbe == "#4CAF50")
        #expect(lebensmittel.istAngeheftet)
        #expect(!lebensmittel.archiviert)

        let archivierte = try #require(
            await kategorieRepository.finden(id: SchemaV5FixtureDaten.archivierteKategorieID))
        #expect(archivierte.name == "Alte Kategorie")
        #expect(archivierte.archiviert)

        #expect(try await kategorieRepository.alle(einschliesslichArchivierter: true).count == 3)

        let supermarkt = try #require(await unterkategorieRepository.finden(id: SchemaV5FixtureDaten.supermarktID))
        #expect(supermarkt.name == "Supermarkt")
        #expect(supermarkt.symbol == "🥕")
        #expect(supermarkt.farbe == "#8BC34A")
        #expect(supermarkt.elternKategorieID == SchemaV5FixtureDaten.lebensmittelID)
    }

    @Test("Händler behalten ihre Werte und erhalten für die neuen Felder nil")
    func testHaendlerBleibenErhalten() async throws {
        let speicher = try migrierterSpeicher()
        let haendlerRepository: any HaendlerRepository = speicher

        let edeka = try #require(await haendlerRepository.finden(id: SchemaV5FixtureDaten.edekaID))
        #expect(edeka.anzeigename == "Edeka")
        #expect(!edeka.archiviert)
        #expect(edeka.standardKategorieID == nil)
        #expect(edeka.symbol == nil)
        #expect(edeka.logo == nil)

        let kiosk = try #require(await haendlerRepository.finden(id: SchemaV5FixtureDaten.archivierterHaendlerID))
        #expect(kiosk.anzeigename == "Alter Kiosk")
        #expect(kiosk.archiviert)
        #expect(kiosk.standardKategorieID == nil)

        #expect(try await haendlerRepository.alle(einschliesslichArchivierter: true).count == 2)
    }

    @Test("Zahlungsquellen behalten ihre Werte, keine wird zur Standardquelle")
    func testZahlungsquellenBleibenErhalten() async throws {
        let speicher = try migrierterSpeicher()
        let zahlungsquelleRepository: any ZahlungsquelleRepository = speicher

        let girokonto = try #require(await zahlungsquelleRepository.finden(id: SchemaV5FixtureDaten.girokontoID))
        #expect(girokonto.name == "Girokonto")
        #expect(girokonto.symbol == "creditcard")
        #expect(girokonto.sortierung == 0)
        #expect(!girokonto.istStandard)

        let bargeld = try #require(await zahlungsquelleRepository.finden(id: SchemaV5FixtureDaten.bargeldID))
        #expect(bargeld.name == "Bargeld")
        #expect(bargeld.symbol == "💶")
        #expect(bargeld.sortierung == 1)

        // I-11/E-18: Die Migration setzt keine Standardmarkierung rückwirkend und legt kein „Bar" an.
        let alle = try await zahlungsquelleRepository.alle(einschliesslichArchivierter: true)
        #expect(alle.count == 2)
        #expect(alle.allSatisfy { !$0.istStandard })
        #expect(!alle.contains { $0.name == "Bar" })
    }

    @Test("Ausgaben inklusive Papierkorb behalten sämtliche Werte")
    func testAusgabenBleibenErhalten() async throws {
        let speicher = try migrierterSpeicher()
        let ausgabeRepository: any AusgabeRepository = speicher

        let regulaer = try #require(await ausgabeRepository.finden(id: SchemaV5FixtureDaten.ausgabeRegulaerID))
        #expect(regulaer.betrag.cent == 4235)
        #expect(regulaer.notiz == "Wocheneinkauf")
        #expect(regulaer.kategorieID == SchemaV5FixtureDaten.lebensmittelID)
        #expect(regulaer.unterkategorieID == SchemaV5FixtureDaten.supermarktID)
        #expect(regulaer.haendlerID == SchemaV5FixtureDaten.edekaID)
        #expect(regulaer.zahlungsquelleID == SchemaV5FixtureDaten.girokontoID)
        #expect(regulaer.herkunft == .manuell)
        #expect(regulaer.geloeschtAm == nil)

        let wiederkehrend = try #require(
            await ausgabeRepository.finden(id: SchemaV5FixtureDaten.ausgabeWiederkehrendID)
        )
        #expect(wiederkehrend.betrag.cent == 1299)
        #expect(wiederkehrend.herkunft == .wiederkehrend)
        #expect(wiederkehrend.zahlungsquelleID == SchemaV5FixtureDaten.bargeldID)

        let papierkorb = try #require(await ausgabeRepository.finden(id: SchemaV5FixtureDaten.ausgabeImPapierkorbID))
        #expect(papierkorb.betrag.cent == 750)
        #expect(papierkorb.geloeschtAm != nil)
        #expect(papierkorb.notiz == nil)

        #expect(try await ausgabeRepository.suchen(AusgabenFilter(nurPapierkorb: false)).count == 2)
        let imPapierkorb = try await ausgabeRepository.suchen(AusgabenFilter(nurPapierkorb: true))
        #expect(imPapierkorb.map(\.metadaten.id) == [SchemaV5FixtureDaten.ausgabeImPapierkorbID])
    }

    @Test("Grabsteine bleiben über die Migration erhalten")
    func testGrabsteineBleibenErhalten() async throws {
        let speicher = try migrierterSpeicher()
        let grabsteinRepository: any GrabsteinRepository = speicher
        let grabsteine = try await grabsteinRepository.alle()
        #expect(grabsteine.count == 1)
        let grabstein = try #require(grabsteine.first)
        #expect(grabstein.id == SchemaV5FixtureDaten.grabsteinID)
        #expect(grabstein.entitaetsTyp == .ausgabe)
        #expect(grabstein.aenderungskennung.revision == SchemaV5FixtureDaten.grabsteinRevision)
        #expect(grabstein.aenderungskennung.geraeteID == SchemaV5FixtureDaten.installationsGeraeteID)
    }

    @Test("Serie, Regelversion, Vorkommnisse und Pause behalten sämtliche Werte")
    func testWiederholungsdatenBleibenErhalten() async throws {
        let speicher = try migrierterSpeicher()
        let serieRepository: any WiederholungsSerieRepository = speicher
        let versionRepository: any WiederholungsRegelVersionRepository = speicher
        let vorkommnisRepository: any WiederholungsVorkommnisRepository = speicher
        let pauseRepository: any WiederholungspauseRepository = speicher

        let serie = try #require(await serieRepository.finden(id: SchemaV5FixtureDaten.serieID))
        #expect(serie.name == "Monatsabo")
        #expect(serie.beendetAm == nil)
        #expect(serie.erzeugungAb == (try Kalendertag(jahr: 2025, monat: 9, tag: 1)))

        let versionen = try await versionRepository.versionen(serieID: SchemaV5FixtureDaten.serieID)
        #expect(versionen.count == 1)
        let version = try #require(versionen.first)
        #expect(version.metadaten.id == SchemaV5FixtureDaten.regelVersionID)
        #expect(version.intervall == (try Wiederholungsintervall(einheit: .monate, vielfaches: 1)))
        #expect(version.anker == (try Terminanker(tagImMonat: 5)))
        #expect(version.wirksamBis == nil)
        #expect(version.vorlage.betrag.cent == 1299)
        #expect(version.vorlage.kategorieID == SchemaV5FixtureDaten.sonstigesID)
        #expect(version.vorlage.zahlungsquelleID == SchemaV5FixtureDaten.bargeldID)
        #expect(version.vorlage.notiz == "Automatisch erzeugt")

        let vorkommnisse = try await vorkommnisRepository.vorkommnisse(serieID: SchemaV5FixtureDaten.serieID)
        #expect(vorkommnisse.count == 2)
        let erzeugt = try #require(vorkommnisse.first { $0.metadaten.id == SchemaV5FixtureDaten.vorkommnisErzeugtID })
        #expect(erzeugt.status == .erzeugt)
        #expect(erzeugt.ausgabeID == SchemaV5FixtureDaten.ausgabeWiederkehrendID)
        #expect(!erzeugt.istAusnahme)
        #expect(erzeugt.erzeugendeVersionID == SchemaV5FixtureDaten.regelVersionID)
        let uebersprungen = try #require(
            vorkommnisse.first { $0.metadaten.id == SchemaV5FixtureDaten.vorkommnisUebersprungenID }
        )
        #expect(uebersprungen.status == .uebersprungen)
        #expect(uebersprungen.ausgabeID == nil)
        #expect(uebersprungen.istAusnahme)

        let pausen = try await pauseRepository.pausen(serieID: SchemaV5FixtureDaten.serieID)
        #expect(pausen.count == 1)
        let pause = try #require(pausen.first)
        #expect(pause.metadaten.id == SchemaV5FixtureDaten.pauseID)
        #expect(pause.von == (try Kalendertag(jahr: 2025, monat: 11, tag: 5)))
        #expect(pause.bis == (try Kalendertag(jahr: 2025, monat: 12, tag: 5)))
    }

    @Test("T-18a: Die neuen SchemaV6-Attribute tragen nach der Migration ihre Vorgabewerte")
    func testSchemaV6Vorgabewerte() async throws {
        try await pruefeSchemaV6Vorgabewerte(
            try migrierterSpeicher(),
            haendlerID: SchemaV5FixtureDaten.edekaID,
            zahlungsquelleID: SchemaV5FixtureDaten.girokontoID
        )
    }

    /// Nach der Migration muss der Bestand nicht nur lesbar, sondern auch **beschreibbar** sein – ein
    /// migrierter Store, in den sich nichts mehr schreiben lässt, wäre für I-15 wertlos.
    @Test("Auf dem migrierten Bestand lässt sich unmittelbar ein Händler mit Standardkategorie speichern")
    func testSchreibenNachMigration() async throws {
        let speicher = try migrierterSpeicher()
        let haendlerRepository: any HaendlerRepository = speicher
        let heute = try Kalendertag(jahr: 2026, monat: 9, tag: 3)

        let edeka = try #require(await haendlerRepository.finden(id: SchemaV5FixtureDaten.edekaID))
        let mitStandardkategorie = try Haendler(
            metadaten: edeka.metadaten,
            anzeigename: edeka.anzeigename,
            standardKategorieID: SchemaV5FixtureDaten.lebensmittelID,
            symbol: "cart"
        )
        try await haendlerRepository.speichern(mitStandardkategorie, heute: heute)

        let gelesen = try #require(await haendlerRepository.finden(id: SchemaV5FixtureDaten.edekaID))
        #expect(gelesen.standardKategorieID == SchemaV5FixtureDaten.lebensmittelID)
        #expect(gelesen.symbol == "cart")
    }
}

/// **T-44 – Update-Simulation `SchemaV5` → `SchemaV6` (I-15).**
///
/// Bildet nach, was auf dem Gerät bei einem Build über die vorhandene Installation geschieht: Ein
/// dateibasierter Store mit vollständigem Bestand (Stammdaten, Ausgaben, **Papierkorb**,
/// **Grabsteine**, Wiederholungsdaten) wird in `SchemaV5` geschrieben, geschlossen, anschließend mit
/// `SchemaV6` und dem produktiven Migrationsplan erneut geöffnet und Feld für Feld gegen den
/// Ausgangsbestand verglichen.
///
/// Unterschied zur Suite „Migration SchemaV5 -> SchemaV6" oben: Dort ist der Ausgangsstand die
/// eingecheckte, unveränderliche Fixture-Datei; hier entsteht er **im Testlauf**, sodass auch ein
/// künftiger Fehler in `erzeugeSchemaV5FixtureStore(an:)` selbst nicht beide Prüfungen gleichzeitig
/// blind machen kann. Der eingecheckte Fixture-Store wird dabei nicht berührt – der Store entsteht in
/// einem temporären Verzeichnis.
@Suite("T-44 – Update-Simulation SchemaV5 -> SchemaV6")
struct UpdateSimulationSchemaV5Tests {
    /// Schreibt den `SchemaV5`-Bestand in ein temporäres Verzeichnis und schließt ihn wieder – der
    /// Container verlässt den Gültigkeitsbereich der Erzeugungsfunktion, bevor die URL zurückkommt.
    private func geschlossenerSchemaV5Store() throws -> URL {
        let verzeichnis = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: verzeichnis, withIntermediateDirectories: true)
        let url = verzeichnis.appendingPathComponent("ausgaben-update-simulation.store")
        try SchemaV5FixtureDaten.erzeugeSchemaV5FixtureStore(an: url)
        return url
    }

    @Test("Nach dem erneuten Öffnen mit SchemaV6 ist der vollständige Bestand unverändert vorhanden")
    func testVollstaendigerBestandUeberlebtDasUpdate() async throws {
        let url = try geschlossenerSchemaV5Store()
        let speicher = SwiftDataSpeicher(container: try AusgabenModelContainer.erzeugeAnURL(url))

        let kategorieRepository: any KategorieRepository = speicher
        let unterkategorieRepository: any UnterkategorieRepository = speicher
        let haendlerRepository: any HaendlerRepository = speicher
        let zahlungsquelleRepository: any ZahlungsquelleRepository = speicher
        let ausgabeRepository: any AusgabeRepository = speicher
        let grabsteinRepository: any GrabsteinRepository = speicher
        let serieRepository: any WiederholungsSerieRepository = speicher
        let versionRepository: any WiederholungsRegelVersionRepository = speicher
        let vorkommnisRepository: any WiederholungsVorkommnisRepository = speicher
        let pauseRepository: any WiederholungspauseRepository = speicher

        // Installationszustand
        let zustand = try await speicher.lesen()
        #expect(zustand.geraeteID == SchemaV5FixtureDaten.installationsGeraeteID)
        #expect(zustand.lokalerZaehler == SchemaV5FixtureDaten.installationsZaehler)

        // Stammdaten – Anzahl **und** Werte, damit weder eine Zeile fehlt noch eine hinzukommt.
        #expect(try await kategorieRepository.alle(einschliesslichArchivierter: true).count == 3)
        let lebensmittel = try #require(await kategorieRepository.finden(id: SchemaV5FixtureDaten.lebensmittelID))
        #expect(lebensmittel.name == "Lebensmittel")
        #expect(lebensmittel.istAngeheftet)
        let supermarkt = try #require(await unterkategorieRepository.finden(id: SchemaV5FixtureDaten.supermarktID))
        #expect(supermarkt.elternKategorieID == SchemaV5FixtureDaten.lebensmittelID)

        let alleHaendler = try await haendlerRepository.alle(einschliesslichArchivierter: true)
        #expect(alleHaendler.map(\.anzeigename) == ["Alter Kiosk", "Edeka"])
        #expect(alleHaendler.allSatisfy { $0.standardKategorieID == nil && $0.symbol == nil && $0.logo == nil })

        let alleQuellen = try await zahlungsquelleRepository.alle(einschliesslichArchivierter: true)
        #expect(alleQuellen.map(\.name) == ["Girokonto", "Bargeld"])
        #expect(alleQuellen.allSatisfy { !$0.istStandard })

        // Ausgaben inklusive Papierkorb
        let aktive = try await ausgabeRepository.suchen(AusgabenFilter(nurPapierkorb: false))
        #expect(
            Set(aktive.map(\.metadaten.id)) == [
                SchemaV5FixtureDaten.ausgabeRegulaerID,
                SchemaV5FixtureDaten.ausgabeWiederkehrendID,
            ])
        let regulaer = try #require(aktive.first { $0.metadaten.id == SchemaV5FixtureDaten.ausgabeRegulaerID })
        #expect(regulaer.betrag.cent == 4235)
        #expect(regulaer.notiz == "Wocheneinkauf")
        #expect(regulaer.haendlerID == SchemaV5FixtureDaten.edekaID)
        #expect(regulaer.zahlungsquelleID == SchemaV5FixtureDaten.girokontoID)
        #expect(regulaer.metadaten.aenderungskennung.revision == 9)

        let papierkorb = try await ausgabeRepository.suchen(AusgabenFilter(nurPapierkorb: true))
        #expect(papierkorb.map(\.metadaten.id) == [SchemaV5FixtureDaten.ausgabeImPapierkorbID])
        #expect(papierkorb.first?.betrag.cent == 750)

        // Grabsteine
        let grabsteine = try await grabsteinRepository.alle()
        #expect(grabsteine.map(\.id) == [SchemaV5FixtureDaten.grabsteinID])
        #expect(grabsteine.first?.aenderungskennung.revision == SchemaV5FixtureDaten.grabsteinRevision)

        // Wiederholungsdaten
        let serien = try await serieRepository.alle()
        #expect(serien.map(\.metadaten.id) == [SchemaV5FixtureDaten.serieID])
        #expect(serien.first?.name == "Monatsabo")
        let versionen = try await versionRepository.versionen(serieID: SchemaV5FixtureDaten.serieID)
        #expect(versionen.map(\.metadaten.id) == [SchemaV5FixtureDaten.regelVersionID])
        #expect(versionen.first?.anker == (try Terminanker(tagImMonat: 5)))
        #expect(versionen.first?.vorlage.betrag.cent == 1299)
        let vorkommnisse = try await vorkommnisRepository.vorkommnisse(serieID: SchemaV5FixtureDaten.serieID)
        #expect(
            Set(vorkommnisse.map(\.metadaten.id)) == [
                SchemaV5FixtureDaten.vorkommnisErzeugtID,
                SchemaV5FixtureDaten.vorkommnisUebersprungenID,
            ])
        let pausen = try await pauseRepository.pausen(serieID: SchemaV5FixtureDaten.serieID)
        #expect(pausen.map(\.metadaten.id) == [SchemaV5FixtureDaten.pauseID])
        #expect(pausen.first?.bis == (try Kalendertag(jahr: 2025, monat: 12, tag: 5)))
    }

    /// I-15 sagt Update-Fähigkeit über **mehrere** Builds hinweg zu. Ein zweites Öffnen desselben,
    /// bereits migrierten Stores darf den Bestand ebenso wenig verändern wie das erste.
    ///
    /// Verglichen wird der **vollständige** Bestand über Domain-Wertvergleiche (Opus-Befund: eine
    /// frühere Fassung verglich nur fünf Zählwerte, sodass eine Wertänderung bei gleichbleibender
    /// Anzahl durchgerutscht wäre). Alle Domänentypen sind `Equatable` und tragen ihre Metadaten
    /// inklusive Revision – eine stille Fortschreibung beim Öffnen fiele damit ebenfalls auf.
    @Test("Ein zweites Öffnen des bereits migrierten Stores verändert keinen einzigen Wert")
    func testZweitesOeffnenVeraendertNichts() async throws {
        let url = try geschlossenerSchemaV5Store()

        let ersterStart = try await vollstaendigesBestandsabbild(url)
        let zweiterStart = try await vollstaendigesBestandsabbild(url)

        #expect(ersterStart == zweiterStart)

        // Zusätzlich die Mengengerüste, damit ein beidseitig leeres Abbild den Vergleich nicht
        // stillschweigend bestehen lässt.
        #expect(ersterStart.kategorien.count == 3)
        #expect(ersterStart.unterkategorien.count == 1)
        #expect(ersterStart.haendler.count == 2)
        #expect(ersterStart.zahlungsquellen.count == 2)
        #expect(ersterStart.ausgaben.count == 3)
        #expect(ersterStart.grabsteine.count == 1)
        #expect(ersterStart.serien.count == 1)
        #expect(ersterStart.regelVersionen.count == 1)
        #expect(ersterStart.vorkommnisse.count == 2)
        #expect(ersterStart.pausen.count == 1)
        #expect(ersterStart.lokalerZaehler == SchemaV5FixtureDaten.installationsZaehler)
    }

    /// Vollständiges, deterministisch sortiertes Wertabbild des Bestands hinter `url`. Öffnet dafür
    /// einen frischen Container – jeder Aufruf ist damit ein eigener „App-Start".
    private func vollstaendigesBestandsabbild(_ url: URL) async throws -> Bestandsabbild {
        let speicher = SwiftDataSpeicher(container: try AusgabenModelContainer.erzeugeAnURL(url))
        let ausgabeRepository: any AusgabeRepository = speicher
        let serieRepository: any WiederholungsSerieRepository = speicher
        let versionRepository: any WiederholungsRegelVersionRepository = speicher
        let vorkommnisRepository: any WiederholungsVorkommnisRepository = speicher
        let pauseRepository: any WiederholungspauseRepository = speicher

        let kategorien = try await (speicher as any KategorieRepository).alle(einschliesslichArchivierter: true)
        var unterkategorien: [Unterkategorie] = []
        for kategorie in kategorien {
            unterkategorien += try await (speicher as any UnterkategorieRepository).fuerKategorie(
                kategorie.metadaten.id,
                einschliesslichArchivierter: true
            )
        }
        let serien = try await serieRepository.alle()
        var regelVersionen: [WiederholungsRegelVersion] = []
        var vorkommnisse: [WiederholungsVorkommnis] = []
        var pausen: [Wiederholungspause] = []
        for serie in serien {
            regelVersionen += try await versionRepository.versionen(serieID: serie.metadaten.id)
            vorkommnisse += try await vorkommnisRepository.vorkommnisse(serieID: serie.metadaten.id)
            pausen += try await pauseRepository.pausen(serieID: serie.metadaten.id)
        }

        return Bestandsabbild(
            kategorien: kategorien.sorted { $0.metadaten.id.uuidString < $1.metadaten.id.uuidString },
            unterkategorien: unterkategorien.sorted { $0.metadaten.id.uuidString < $1.metadaten.id.uuidString },
            haendler: try await (speicher as any HaendlerRepository)
                .alle(einschliesslichArchivierter: true)
                .sorted { $0.metadaten.id.uuidString < $1.metadaten.id.uuidString },
            zahlungsquellen: try await (speicher as any ZahlungsquelleRepository)
                .alle(einschliesslichArchivierter: true)
                .sorted { $0.metadaten.id.uuidString < $1.metadaten.id.uuidString },
            ausgaben: (try await ausgabeRepository.suchen(AusgabenFilter(nurPapierkorb: false))
                + (try await ausgabeRepository.suchen(AusgabenFilter(nurPapierkorb: true))))
                .sorted { $0.metadaten.id.uuidString < $1.metadaten.id.uuidString },
            grabsteine: try await (speicher as any GrabsteinRepository)
                .alle()
                .sorted { $0.id.uuidString < $1.id.uuidString },
            serien: serien.sorted { $0.metadaten.id.uuidString < $1.metadaten.id.uuidString },
            regelVersionen: regelVersionen.sorted { $0.metadaten.id.uuidString < $1.metadaten.id.uuidString },
            vorkommnisse: vorkommnisse.sorted { $0.metadaten.id.uuidString < $1.metadaten.id.uuidString },
            pausen: pausen.sorted { $0.metadaten.id.uuidString < $1.metadaten.id.uuidString },
            lokalerZaehler: try await speicher.lesen().lokalerZaehler,
            geraeteID: try await speicher.lesen().geraeteID
        )
    }
}

/// Vollständiges Wertabbild eines Bestands für den Zyklusvergleich in T-44. `Equatable` über alle
/// Entitätstypen hinweg – die Domänentypen tragen ihre Metadaten inklusive Revision, sodass der
/// Vergleich sowohl Wertänderungen als auch stille Metadaten-Fortschreibungen aufdeckt.
private struct Bestandsabbild: Equatable {
    let kategorien: [Kategorie]
    let unterkategorien: [Unterkategorie]
    let haendler: [Haendler]
    let zahlungsquellen: [Zahlungsquelle]
    let ausgaben: [Ausgabe]
    let grabsteine: [Grabstein]
    let serien: [WiederholungsSerie]
    let regelVersionen: [WiederholungsRegelVersion]
    let vorkommnisse: [WiederholungsVorkommnis]
    let pausen: [Wiederholungspause]
    let lokalerZaehler: Int64
    let geraeteID: UUID
}
