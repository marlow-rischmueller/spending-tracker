import AusgabenDomain
import Foundation
import Testing

@testable import AusgabenPersistenz

/// Ein absichtlicher, eindeutig identifizierbarer Testfehler für
/// `SwiftDataSpeicher.naechsterTestFehlerBeimSpeichern`.
private enum InjizierterStandardFehler: Error, Equatable {
    case absichtlich
}

/// T-20, T-20a und T-21: die Standardquellen-Verträge gegen die echte SwiftData-Umsetzung.
///
/// Jede Zustandsprüfung läuft zusätzlich über einen **frischen** `SwiftDataSpeicher` gegen denselben
/// `ModelContainer` – dieselbe Begründung wie in `TransaktionsFehlerinjektionTests`: Ein neuer
/// `ModelContext` sieht ausschließlich tatsächlich persistierte Daten, nie ungesicherte Änderungen
/// eines anderen Contexts.
@Suite("Standard-Zahlungsquelle – Persistenz")
struct StandardZahlungsquellePersistenzTests {
    private func heute() throws -> Kalendertag { try Kalendertag(jahr: 2026, monat: 9, tag: 3) }

    private func dreiQuellen(_ speicher: SwiftDataSpeicher, tag: Kalendertag) async throws -> [Zahlungsquelle] {
        let repo: any ZahlungsquelleRepository = speicher
        var angelegt: [Zahlungsquelle] = []
        for (index, name) in ["Bar", "Karte", "Konto"].enumerated() {
            angelegt.append(
                try await repo.speichern(
                    Zahlungsquelle(metadaten: try testMetadaten(tag: tag), name: name, sortierung: index),
                    heute: tag
                )
            )
        }
        return angelegt
    }

    private func markierte(_ speicher: SwiftDataSpeicher) async throws -> [UUID] {
        let repo: any ZahlungsquelleRepository = speicher
        return try await repo.alle(einschliesslichArchivierter: true).filter(\.istStandard).map(\.metadaten.id)
    }

    // MARK: - T-20: standardZahlungsquelleSetzen

    @Test("Nach jedem Wechsel trägt höchstens eine aktive Zeile die Markierung – auch im frischen Speicher")
    func testHoechstensEineMarkierung() async throws {
        let container = try AusgabenModelContainer.erzeugeInMemory()
        let speicher = SwiftDataSpeicher(container: container)
        let tag = try heute()
        let quellen = try await dreiQuellen(speicher, tag: tag)

        try await speicher.standardZahlungsquelleSetzen(id: quellen[1].metadaten.id, heute: tag)
        #expect(try await markierte(speicher) == [quellen[1].metadaten.id])

        try await speicher.standardZahlungsquelleSetzen(id: quellen[2].metadaten.id, heute: tag)
        #expect(try await markierte(speicher) == [quellen[2].metadaten.id])

        try await speicher.standardZahlungsquelleSetzen(id: nil, heute: tag)
        #expect(try await markierte(speicher).isEmpty)

        try await speicher.standardZahlungsquelleSetzen(id: quellen[0].metadaten.id, heute: tag)
        let frischerSpeicher = SwiftDataSpeicher(container: container)
        #expect(try await markierte(frischerSpeicher) == [quellen[0].metadaten.id])
    }

    @Test("Ein erneutes Festlegen derselben Quelle ist ein No-op ohne neue Änderungskennung")
    func testErneutesFestlegenIstNoop() async throws {
        let speicher = try neuerSpeicher()
        let repo: any ZahlungsquelleRepository = speicher
        let tag = try heute()
        let quellen = try await dreiQuellen(speicher, tag: tag)

        try await speicher.standardZahlungsquelleSetzen(id: quellen[0].metadaten.id, heute: tag)
        let nachErstemSetzen = try #require(try await repo.finden(id: quellen[0].metadaten.id))
        let zaehlerVorher = try await speicher.lesen().lokalerZaehler

        try await speicher.standardZahlungsquelleSetzen(id: quellen[0].metadaten.id, heute: tag)
        #expect(try await repo.finden(id: quellen[0].metadaten.id) == nachErstemSetzen)
        #expect(try await speicher.lesen().lokalerZaehler == zaehlerVorher)
    }

    @Test("Eine unbekannte oder archivierte Ziel-ID wird abgelehnt, ohne irgendetwas zu verändern")
    func testUngueltigeZielIDVeraendertNichts() async throws {
        let container = try AusgabenModelContainer.erzeugeInMemory()
        let speicher = SwiftDataSpeicher(container: container)
        let repo: any ZahlungsquelleRepository = speicher
        let tag = try heute()
        let quellen = try await dreiQuellen(speicher, tag: tag)
        try await speicher.standardZahlungsquelleSetzen(id: quellen[0].metadaten.id, heute: tag)
        _ = try await repo.speichern(quellen[2].archivieren(), heute: tag)
        let zustandVorher = try await speicher.lesen()
        let bestandVorher = try await repo.alle(einschliesslichArchivierter: true)

        await #expect(throws: ZahlungsquelleStandardFehler.zahlungsquelleUnbekannt) {
            try await speicher.standardZahlungsquelleSetzen(id: UUID(), heute: tag)
        }
        await #expect(throws: ZahlungsquelleStandardFehler.zahlungsquelleArchiviert) {
            try await speicher.standardZahlungsquelleSetzen(id: quellen[2].metadaten.id, heute: tag)
        }

        #expect(try await repo.alle(einschliesslichArchivierter: true) == bestandVorher)
        #expect(try await speicher.lesen().lokalerZaehler == zustandVorher.lokalerZaehler)

        let frischerSpeicher = SwiftDataSpeicher(container: container)
        let frischesRepo: any ZahlungsquelleRepository = frischerSpeicher
        #expect(try await frischesRepo.alle(einschliesslichArchivierter: true) == bestandVorher)
    }

    @Test("Ein injizierter Speicherfehler beim Standardwechsel hinterlässt keinen Teilzustand")
    func testInjizierterFehlerBeimStandardwechsel() async throws {
        let container = try AusgabenModelContainer.erzeugeInMemory()
        let speicher = SwiftDataSpeicher(container: container)
        let repo: any ZahlungsquelleRepository = speicher
        let tag = try heute()
        let quellen = try await dreiQuellen(speicher, tag: tag)
        try await speicher.standardZahlungsquelleSetzen(id: quellen[0].metadaten.id, heute: tag)
        let bestandVorher = try await repo.alle(einschliesslichArchivierter: true)
        let zaehlerVorher = try await speicher.lesen().lokalerZaehler

        await speicher.setzeNaechstenTestFehlerBeimSpeichern(InjizierterStandardFehler.absichtlich)
        await #expect(throws: InjizierterStandardFehler.absichtlich) {
            try await speicher.standardZahlungsquelleSetzen(id: quellen[2].metadaten.id, heute: tag)
        }

        #expect(try await repo.alle(einschliesslichArchivierter: true) == bestandVorher)
        #expect(try await speicher.lesen().lokalerZaehler == zaehlerVorher)

        let frischerSpeicher = SwiftDataSpeicher(container: container)
        let frischesRepo: any ZahlungsquelleRepository = frischerSpeicher
        #expect(try await frischesRepo.alle(einschliesslichArchivierter: true) == bestandVorher)
        #expect(try await frischerSpeicher.lesen().lokalerZaehler == zaehlerVorher)
    }

    // MARK: - T-20a: keine Ausgabe wird verändert (I-1a)

    @Test("Ein Standardwechsel lässt jede bestehende Ausgabe unverändert")
    func testStandardwechselLaesstAusgabenUnveraendert() async throws {
        let speicher = try neuerSpeicher()
        let zahlungsquelleRepo: any ZahlungsquelleRepository = speicher
        let ausgabeRepo: any AusgabeRepository = speicher
        let kategorieRepo: any KategorieRepository = speicher
        let tag = try heute()
        let quellen = try await dreiQuellen(speicher, tag: tag)
        let kategorie = try await kategorieRepo.speichern(
            Kategorie(metadaten: try testMetadaten(tag: tag), name: "Lebensmittel", sortierung: 0),
            heute: tag
        )

        for (index, quelle) in quellen.enumerated() {
            _ = try await ausgabeRepo.speichern(
                Ausgabe(
                    metadaten: try testMetadaten(tag: tag),
                    betrag: try Geldbetrag(cent: Int64(100 * (index + 1))),
                    datum: tag,
                    heute: tag,
                    kategorieID: kategorie.metadaten.id,
                    zahlungsquelleID: quelle.metadaten.id
                ),
                heute: tag
            )
        }
        // Zusätzlich eine Ausgabe ganz ohne Zahlungsquelle – auch sie darf sich nicht verändern.
        _ = try await ausgabeRepo.speichern(
            Ausgabe(
                metadaten: try testMetadaten(tag: tag),
                betrag: try Geldbetrag(cent: 999),
                datum: tag,
                heute: tag,
                kategorieID: kategorie.metadaten.id
            ),
            heute: tag
        )

        let ausgabenVorher = try await ausgabeRepo.suchen(AusgabenFilter()).sorted {
            $0.metadaten.id.uuidString < $1.metadaten.id.uuidString
        }

        try await zahlungsquelleRepo.standardZahlungsquelleSetzen(id: quellen[1].metadaten.id, heute: tag)
        try await zahlungsquelleRepo.archivierenMitStandardwechsel(
            id: quellen[1].metadaten.id,
            neuerStandard: quellen[2].metadaten.id,
            heute: tag
        )

        let ausgabenNachher = try await ausgabeRepo.suchen(AusgabenFilter()).sorted {
            $0.metadaten.id.uuidString < $1.metadaten.id.uuidString
        }
        #expect(ausgabenNachher == ausgabenVorher)
    }

    // MARK: - T-21: Archivieren und Standardwechsel in einer Transaktion

    @Test("Archivieren der Standardquelle mit Umsetzung läuft in genau einem Schreibvorgang")
    func testArchivierenMitStandardwechselEineTransaktion() async throws {
        let container = try AusgabenModelContainer.erzeugeInMemory()
        let speicher = SwiftDataSpeicher(container: container)
        let repo: any ZahlungsquelleRepository = speicher
        let tag = try heute()
        let quellen = try await dreiQuellen(speicher, tag: tag)
        try await speicher.standardZahlungsquelleSetzen(id: quellen[0].metadaten.id, heute: tag)
        let aufrufeVorher = await speicher.anzahlSpeichernAufrufe

        try await repo.archivierenMitStandardwechsel(
            id: quellen[0].metadaten.id,
            neuerStandard: quellen[2].metadaten.id,
            heute: tag
        )

        #expect(await speicher.anzahlSpeichernAufrufe == aufrufeVorher + 1)
        let frischerSpeicher = SwiftDataSpeicher(container: container)
        let frischesRepo: any ZahlungsquelleRepository = frischerSpeicher
        let alte = try #require(try await frischesRepo.finden(id: quellen[0].metadaten.id))
        #expect(alte.archiviert)
        #expect(alte.istStandard == false)
        #expect(try await markierte(frischerSpeicher) == [quellen[2].metadaten.id])
    }

    @Test("Ein injizierter Fehler beim Archivieren rollt Archivierung und Standardwechsel gemeinsam zurück")
    func testInjizierterFehlerBeimArchivieren() async throws {
        let container = try AusgabenModelContainer.erzeugeInMemory()
        let speicher = SwiftDataSpeicher(container: container)
        let repo: any ZahlungsquelleRepository = speicher
        let tag = try heute()
        let quellen = try await dreiQuellen(speicher, tag: tag)
        try await speicher.standardZahlungsquelleSetzen(id: quellen[0].metadaten.id, heute: tag)
        let bestandVorher = try await repo.alle(einschliesslichArchivierter: true)

        await speicher.setzeNaechstenTestFehlerBeimSpeichern(InjizierterStandardFehler.absichtlich)
        await #expect(throws: InjizierterStandardFehler.absichtlich) {
            try await repo.archivierenMitStandardwechsel(
                id: quellen[0].metadaten.id,
                neuerStandard: quellen[2].metadaten.id,
                heute: tag
            )
        }

        #expect(try await repo.alle(einschliesslichArchivierter: true) == bestandVorher)
        let frischerSpeicher = SwiftDataSpeicher(container: container)
        let frischesRepo: any ZahlungsquelleRepository = frischerSpeicher
        #expect(try await frischesRepo.alle(einschliesslichArchivierter: true) == bestandVorher)
    }

    /// Gegenstück zu `testUngueltigeZielIDVeraendertNichts` für den zweiten Vertrag (Opus-Befund B-5):
    /// Der `SpeicherFake` bildet dieselben Vorbedingungen nach, kann aber nicht belegen, dass sie
    /// **vor** jeder Kontextmutation und vor jeder Zählervergabe laufen – dafür braucht es die echte
    /// Umsetzung mit `lokalerZaehler` und einem zweiten `ModelContext`.
    @Test("archivierenMitStandardwechsel lehnt ungültige Argumente ab, ohne irgendetwas zu verändern")
    func testUngueltigeArgumenteBeimArchivierenVeraendernNichts() async throws {
        let container = try AusgabenModelContainer.erzeugeInMemory()
        let speicher = SwiftDataSpeicher(container: container)
        let repo: any ZahlungsquelleRepository = speicher
        let tag = try heute()
        let quellen = try await dreiQuellen(speicher, tag: tag)
        try await repo.standardZahlungsquelleSetzen(id: quellen[0].metadaten.id, heute: tag)
        _ = try await repo.speichern(quellen[2].archivieren(), heute: tag)
        let bestandVorher = try await repo.alle(einschliesslichArchivierter: true)
        let zaehlerVorher = try await speicher.lesen().lokalerZaehler

        // 1. unbekannte zu archivierende Quelle
        await #expect(throws: ZahlungsquelleStandardFehler.zahlungsquelleUnbekannt) {
            try await repo.archivierenMitStandardwechsel(id: UUID(), neuerStandard: nil, heute: tag)
        }
        // 2. die Quelle als ihre eigene Nachfolgerin
        await #expect(throws: ZahlungsquelleStandardFehler.zahlungsquelleArchiviert) {
            try await repo.archivierenMitStandardwechsel(
                id: quellen[0].metadaten.id, neuerStandard: quellen[0].metadaten.id, heute: tag)
        }
        // 3. unbekannte Nachfolgerin
        await #expect(throws: ZahlungsquelleStandardFehler.zahlungsquelleUnbekannt) {
            try await repo.archivierenMitStandardwechsel(
                id: quellen[0].metadaten.id, neuerStandard: UUID(), heute: tag)
        }
        // 4. archivierte Nachfolgerin
        await #expect(throws: ZahlungsquelleStandardFehler.zahlungsquelleArchiviert) {
            try await repo.archivierenMitStandardwechsel(
                id: quellen[0].metadaten.id, neuerStandard: quellen[2].metadaten.id, heute: tag)
        }

        #expect(try await repo.alle(einschliesslichArchivierter: true) == bestandVorher)
        #expect(try await speicher.lesen().lokalerZaehler == zaehlerVorher)

        let frischerSpeicher = SwiftDataSpeicher(container: container)
        let frischesRepo: any ZahlungsquelleRepository = frischerSpeicher
        #expect(try await frischesRepo.alle(einschliesslichArchivierter: true) == bestandVorher)
        #expect(try await frischerSpeicher.lesen().lokalerZaehler == zaehlerVorher)
    }

    @Test("Archivieren ohne verbleibende Quelle hinterlässt keine Markierung")
    func testArchivierenOhneNachfolge() async throws {
        let speicher = try neuerSpeicher()
        let repo: any ZahlungsquelleRepository = speicher
        let tag = try heute()
        let einzige = try await repo.speichern(
            Zahlungsquelle(metadaten: try testMetadaten(tag: tag), name: "Bar", sortierung: 0),
            heute: tag
        )
        try await repo.standardZahlungsquelleSetzen(id: einzige.metadaten.id, heute: tag)

        try await repo.archivierenMitStandardwechsel(id: einzige.metadaten.id, neuerStandard: nil, heute: tag)
        #expect(try await markierte(speicher).isEmpty)
        #expect(try await repo.alle(einschliesslichArchivierter: false).isEmpty)
        #expect(StandardZahlungsquelle.ermitteln(try await repo.alle(einschliesslichArchivierter: true)) == nil)
    }

    // MARK: - Die Einzigkeit lässt sich nicht über speichern(_:heute:) umgehen

    @Test("speichern ändert die Markierung nie – weder setzend noch löschend")
    func testSpeichernAendertMarkierungNie() async throws {
        let container = try AusgabenModelContainer.erzeugeInMemory()
        let speicher = SwiftDataSpeicher(container: container)
        let repo: any ZahlungsquelleRepository = speicher
        let tag = try heute()
        let quellen = try await dreiQuellen(speicher, tag: tag)
        try await repo.standardZahlungsquelleSetzen(id: quellen[0].metadaten.id, heute: tag)

        // Veraltete Fassung ohne Markierung: darf die bestehende Markierung nicht löschen.
        let gespeichert = try await repo.speichern(
            Zahlungsquelle(
                metadaten: quellen[0].metadaten,
                name: "Bar neu",
                sortierung: 0,
                istStandard: false
            ),
            heute: tag
        )
        #expect(gespeichert.istStandard)
        #expect(gespeichert.name == "Bar neu")

        // Angemaßte Markierung einer anderen Quelle: darf keine zweite Markierung erzeugen.
        let zweite = try await repo.speichern(
            Zahlungsquelle(
                metadaten: quellen[1].metadaten,
                name: quellen[1].name,
                sortierung: quellen[1].sortierung,
                istStandard: true
            ),
            heute: tag
        )
        #expect(zweite.istStandard == false)

        let frischerSpeicher = SwiftDataSpeicher(container: container)
        #expect(try await markierte(frischerSpeicher) == [quellen[0].metadaten.id])
    }

    @Test("Archivieren und Entarchivieren über speichern umgehen die Einzigkeit nicht")
    func testEntarchivierenUmgehtEinzigkeitNicht() async throws {
        let container = try AusgabenModelContainer.erzeugeInMemory()
        let speicher = SwiftDataSpeicher(container: container)
        let repo: any ZahlungsquelleRepository = speicher
        let tag = try heute()
        let quellen = try await dreiQuellen(speicher, tag: tag)
        try await repo.standardZahlungsquelleSetzen(id: quellen[1].metadaten.id, heute: tag)

        // Archivieren über den regulären `speichern`-Pfad löscht die Markierung (I-6) …
        let archiviert = try await repo.speichern(quellen[1].archivieren(), heute: tag)
        #expect(archiviert.archiviert)
        #expect(archiviert.istStandard == false)

        // … und ein anschließendes Entarchivieren bringt sie nicht zurück, auch nicht neben einer
        // inzwischen gesetzten anderen Markierung.
        try await repo.standardZahlungsquelleSetzen(id: quellen[0].metadaten.id, heute: tag)
        let entarchiviert = try await repo.speichern(archiviert.entarchivieren(), heute: tag)
        #expect(entarchiviert.archiviert == false)
        #expect(entarchiviert.istStandard == false)

        let frischerSpeicher = SwiftDataSpeicher(container: container)
        #expect(try await markierte(frischerSpeicher) == [quellen[0].metadaten.id])
    }
}
