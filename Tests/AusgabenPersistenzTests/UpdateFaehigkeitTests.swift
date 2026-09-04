import AusgabenDomain
import Foundation
import Testing

@testable import AusgabenPersistenz

/// T-45/T-46 (P9.1 Schritt 5, I-15) – Update-Fähigkeit **nach** dem Wegfall des
/// Einrichtungsbildschirms: Ein bereits befüllter `SchemaV6`-Bestand wird geschlossen und über einen
/// komplett frischen `SwiftDataSpeicher` an derselben Store-Datei erneut geöffnet; anschließend
/// laufen alle zu diesem Zeitpunkt existierenden Startpfade (Ersteinrichtung, Papierkorb-Bereinigung,
/// Wiederholungslauf – Verwaisten-Bereinigung existiert erst ab Schritt 7 und ist hier bewusst nicht
/// enthalten). T-44 (Migration `SchemaV5` → `SchemaV6`) existiert bereits seit Schritt 3 in
/// `MigrationTests.swift` und wird hier nicht wiederholt: Der Ausgangsbestand entsteht direkt in
/// `SchemaV6`, keine Migration im Spiel.
///
/// Die Fixture bildet für jeden der drei tatsächlich aufgerufenen Startpfade eine repräsentative
/// Zeile ab: eine bestehende aktive Ausgabe, eine Papierkorb-Ausgabe **innerhalb** der 30-Tage-Frist
/// (Papierkorb-Bereinigung darf sie nicht anfassen) und eine Wiederholungsserie mit Startdatum in der
/// Zukunft gegenüber dem festen `heute()` (Wiederholungslauf erzeugt keinen neuen Termin). Der
/// Vergleich ist deshalb ein reiner Bestandserhalt-Nachweis, kein neuer Test der
/// Wiederholungs-/Bereinigungslogik selbst (die decken `WiederholungsErzeugungPersistenzTests`/
/// `PapierkorbBereinigungTests` bereits ab) und keine Logo-Dateiverwaltung (nur der Deskriptor, keine
/// Bilddatei – die kommt erst Schritt 7).
@Suite("T-45/T-46 – Update-Fähigkeit nach Wegfall der Ersteinrichtung")
struct UpdateFaehigkeitTests {
    private func heute() throws -> Kalendertag { try Kalendertag(jahr: 2026, monat: 9, tag: 4) }

    /// Baut einen kleinen, aber repräsentativen `SchemaV6`-Bestand direkt über die reguläre
    /// Repository-Schicht (keine Migration im Spiel, also kein Grund für die rohe
    /// Modell-Konstruktion wie bei `SchemaV5FixtureDaten`): zwei Kategorien, zwei Zahlungsquellen
    /// (eine markiert), ein Händler mit Standardkategorie und Logo-Deskriptor, eine aktive Ausgabe,
    /// eine noch nicht löschfällige Papierkorb-Ausgabe und eine Wiederholungsserie ohne fälligen
    /// Termin. `speicher`/`container` verlassen den Gültigkeitsbereich der Funktion, bevor die URL
    /// zurückkommt – SwiftData bietet kein explizites Schließen, der nächste Zugriff öffnet die Datei
    /// über einen komplett neuen `ModelContainer` (`startpfadeAusfuehren(an:)`).
    private func geschlossenerSchemaV6Store() async throws -> URL {
        let verzeichnis = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: verzeichnis, withIntermediateDirectories: true)
        let url = verzeichnis.appendingPathComponent("t45-t46-update-faehigkeit.store")
        let tag = try heute()

        let speicher = SwiftDataSpeicher(container: try AusgabenModelContainer.erzeugeAnURL(url))
        let kategorieRepo: any KategorieRepository = speicher
        let zahlungsquelleRepo: any ZahlungsquelleRepository = speicher
        let haendlerRepo: any HaendlerRepository = speicher
        let ausgabeRepo: any AusgabeRepository = speicher
        let regelAnlage: any WiederholungsRegelAnlage = speicher

        let lebensmittel = try await kategorieRepo.speichern(
            Kategorie(metadaten: try testMetadaten(tag: tag), name: "Lebensmittel", sortierung: 0),
            heute: tag
        )
        let sonstiges = try await kategorieRepo.speichern(
            Kategorie(metadaten: try testMetadaten(tag: tag), name: "Sonstiges", sortierung: 1),
            heute: tag
        )
        let girokonto = try await zahlungsquelleRepo.speichern(
            Zahlungsquelle(metadaten: try testMetadaten(tag: tag), name: "Girokonto", sortierung: 0),
            heute: tag
        )
        _ = try await zahlungsquelleRepo.speichern(
            Zahlungsquelle(metadaten: try testMetadaten(tag: tag), name: "Bargeld", sortierung: 1),
            heute: tag
        )
        try await zahlungsquelleRepo.standardZahlungsquelleSetzen(id: girokonto.metadaten.id, heute: tag)
        _ = try await haendlerRepo.speichern(
            Haendler(
                metadaten: try testMetadaten(tag: tag),
                anzeigename: "Edeka",
                standardKategorieID: lebensmittel.metadaten.id,
                logo: HaendlerLogo(format: "jpeg", kantenlaenge: 512, byteGroesse: 12_345, pruefsumme: "deadbeef")
            ),
            heute: tag
        )

        // Bestehende aktive Ausgabe – repräsentativ für den Bestand, den die Startpfade unangetastet
        // lassen müssen.
        _ = try await ausgabeRepo.speichern(
            Ausgabe(
                metadaten: try testMetadaten(tag: tag),
                betrag: try Geldbetrag(cent: 1234),
                datum: tag,
                heute: tag,
                kategorieID: lebensmittel.metadaten.id,
                herkunft: .manuell
            ),
            heute: tag
        )

        // Papierkorb-Ausgabe, vor 10 Tagen gelöscht – innerhalb der 30-Tage-Frist
        // (`PapierkorbBereinigung.aufbewahrungstage`), darf die Bereinigung also nicht entfernen.
        _ = try await ausgabeRepo.speichern(
            Ausgabe(
                metadaten: try testMetadaten(tag: tag),
                betrag: try Geldbetrag(cent: 500),
                datum: tag.plus(tage: -10),
                heute: tag,
                kategorieID: sonstiges.metadaten.id,
                herkunft: .manuell,
                geloeschtAm: tag.plus(tage: -10)
            ),
            heute: tag
        )

        // Wiederholungsserie mit Startdatum einen Monat nach `heute()` – zum Zeitpunkt der
        // Startpfade also kein fälliger Termin, `nacherzeugungsWahl` deshalb `nil` zulässig
        // (nur bei einem Startdatum in der Vergangenheit erforderlich).
        _ = try await regelAnlage.anlegen(
            name: "Miete",
            startdatum: tag.plus(monate: 1),
            intervall: try Wiederholungsintervall(einheit: .monate, vielfaches: 1),
            anker: nil,
            vorlage: WiederholungsVorlage(betrag: try Geldbetrag(cent: 5000), kategorieID: sonstiges.metadaten.id),
            nacherzeugungsWahl: nil,
            heute: tag
        )

        return url
    }

    /// Führt die zu diesem Zeitpunkt existierenden App-Start-Pfade gegen `url` aus – dasselbe Muster
    /// wie `AusgabenApp.initialisieren()` bei jedem echten Start: automatische Ersteinrichtung
    /// (garantiertes No-op bei nicht-leerem Kategorienbestand, I-11), Papierkorb-Bereinigung,
    /// Wiederholungslauf.
    private func startpfadeAusfuehren(an url: URL) async throws -> Bestandsabbild {
        let speicher = SwiftDataSpeicher(container: try AusgabenModelContainer.erzeugeAnURL(url))
        let heute = try heute()

        let hatEingerichtet = try await StammdatenEinrichtung(abschluss: speicher).abschliessen(
            zahlungsquellen: [StammdatenEinrichtung.ZahlungsquelleEingabe(name: "Bar", istStandard: true)],
            heute: heute
        )
        #expect(!hatEingerichtet, "Bei nicht-leerem Kategorienbestand muss die Ersteinrichtung ein No-op bleiben.")

        let bereinigt = try await PapierkorbBereinigung().bereinigen(ausgabeRepository: speicher, heute: heute)
        #expect(bereinigt == 0, "Die Papierkorb-Ausgabe ist noch nicht löschfällig.")

        let wiederholungsErzeugungsLauf = WiederholungsErzeugungsLauf(erzeugung: speicher)
        let ergebnis = try await wiederholungsErzeugungsLauf.durchfuehren(heute: heute)
        let keinTerminFaellig = ergebnis.neueAusgabenJeSerie.values.allSatisfy { $0.isEmpty }
        #expect(keinTerminFaellig, "Kein Termin darf bei diesem `heute` fällig sein.")

        return try await bestandsabbild(speicher)
    }

    private func bestandsabbild(_ speicher: SwiftDataSpeicher) async throws -> Bestandsabbild {
        let ausgabeRepo: any AusgabeRepository = speicher
        let serieRepo: any WiederholungsSerieRepository = speicher
        let versionRepo: any WiederholungsRegelVersionRepository = speicher
        let vorkommnisRepo: any WiederholungsVorkommnisRepository = speicher
        let pauseRepo: any WiederholungspauseRepository = speicher

        let serien = try await serieRepo.alle()
        var regelVersionen: [WiederholungsRegelVersion] = []
        var vorkommnisse: [WiederholungsVorkommnis] = []
        var pausen: [Wiederholungspause] = []
        for serie in serien {
            regelVersionen += try await versionRepo.versionen(serieID: serie.metadaten.id)
            vorkommnisse += try await vorkommnisRepo.vorkommnisse(serieID: serie.metadaten.id)
            pausen += try await pauseRepo.pausen(serieID: serie.metadaten.id)
        }

        return Bestandsabbild(
            kategorien: try await (speicher as any KategorieRepository)
                .alle(einschliesslichArchivierter: true)
                .sorted { $0.metadaten.id.uuidString < $1.metadaten.id.uuidString },
            zahlungsquellen: try await (speicher as any ZahlungsquelleRepository)
                .alle(einschliesslichArchivierter: true)
                .sorted { $0.metadaten.id.uuidString < $1.metadaten.id.uuidString },
            haendler: try await (speicher as any HaendlerRepository)
                .alle(einschliesslichArchivierter: true)
                .sorted { $0.metadaten.id.uuidString < $1.metadaten.id.uuidString },
            ausgaben: (try await ausgabeRepo.suchen(AusgabenFilter(nurPapierkorb: false))
                + (try await ausgabeRepo.suchen(AusgabenFilter(nurPapierkorb: true))))
                .sorted { $0.metadaten.id.uuidString < $1.metadaten.id.uuidString },
            serien: serien.sorted { $0.metadaten.id.uuidString < $1.metadaten.id.uuidString },
            regelVersionen: regelVersionen.sorted { $0.metadaten.id.uuidString < $1.metadaten.id.uuidString },
            vorkommnisse: vorkommnisse.sorted { $0.metadaten.id.uuidString < $1.metadaten.id.uuidString },
            pausen: pausen.sorted { $0.metadaten.id.uuidString < $1.metadaten.id.uuidString }
        )
    }

    @Test(
        "T-45: Zweiter Start auf befülltem SchemaV6-Bestand erhält den vollständigen Bestand unverändert"
    )
    func testZweiterStartAufBefuelltemBestandVeraendertNichts() async throws {
        let url = try await geschlossenerSchemaV6Store()
        let baseline = try await bestandsabbild(
            SwiftDataSpeicher(container: try AusgabenModelContainer.erzeugeAnURL(url))
        )

        let nachStartpfaden = try await startpfadeAusfuehren(an: url)

        #expect(nachStartpfaden == baseline)
        // Mengengerüst zusätzlich zum Wertvergleich, damit ein beidseitig leeres Abbild den
        // Vergleich nicht stillschweigend bestehen lässt.
        #expect(nachStartpfaden.kategorien.count == 2)
        #expect(nachStartpfaden.zahlungsquellen.count == 2)
        #expect(nachStartpfaden.haendler.count == 1)
        #expect(nachStartpfaden.ausgaben.count == 2)
        #expect(nachStartpfaden.serien.count == 1)
        #expect(nachStartpfaden.regelVersionen.count == 1)
        #expect(nachStartpfaden.vorkommnisse.isEmpty)
        #expect(nachStartpfaden.pausen.isEmpty)
        #expect(
            nachStartpfaden.zahlungsquellen.first { $0.name == "Girokonto" }?.istStandard == true,
            "Die Standardmarkierung muss über den Neustart erhalten bleiben."
        )
        #expect(nachStartpfaden.haendler.first?.standardKategorieID != nil)
        #expect(nachStartpfaden.haendler.first?.logo?.pruefsumme == "deadbeef")
        #expect(
            nachStartpfaden.ausgaben.contains { $0.geloeschtAm != nil },
            "Die Papierkorb-Ausgabe muss erhalten bleiben, nicht bereinigt."
        )
    }

    @Test("T-46: Drei aufeinanderfolgende Öffnungszyklen verändern den vollständigen Bestand nicht")
    func testDreiOeffnungszyklenVeraendernNichts() async throws {
        let url = try await geschlossenerSchemaV6Store()
        let baseline = try await bestandsabbild(
            SwiftDataSpeicher(container: try AusgabenModelContainer.erzeugeAnURL(url))
        )

        let ersterZyklus = try await startpfadeAusfuehren(an: url)
        let zweiterZyklus = try await startpfadeAusfuehren(an: url)
        let dritterZyklus = try await startpfadeAusfuehren(an: url)

        #expect(ersterZyklus == baseline)
        #expect(zweiterZyklus == baseline)
        #expect(dritterZyklus == baseline)
    }
}

/// Vollständiges Wertabbild des für T-45/T-46 relevanten Bestands. `Equatable` über alle
/// Domänentypen hinweg – die tragen ihre Metadaten inklusive Revision, sodass der Vergleich sowohl
/// Wertänderungen als auch stille Metadaten-Fortschreibungen aufdeckt.
private struct Bestandsabbild: Equatable {
    let kategorien: [Kategorie]
    let zahlungsquellen: [Zahlungsquelle]
    let haendler: [Haendler]
    let ausgaben: [Ausgabe]
    let serien: [WiederholungsSerie]
    let regelVersionen: [WiederholungsRegelVersion]
    let vorkommnisse: [WiederholungsVorkommnis]
    let pausen: [Wiederholungspause]
}
