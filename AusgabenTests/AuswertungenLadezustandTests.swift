import AusgabenDomain
import Foundation
import Testing

@testable import Ausgaben

// MARK: - Zählende Test-Doppelgänger (T-28)
//
// Vier eigenständige Fakes, lokal in diesem Target definiert – `AuswertungenLadezustand.laden(...)`
// nimmt bewusst vier einzelne Repository-Protokolle statt des vollen `AppRepositories`-Werts entgegen
// (siehe `AuswertungenLadezustand.swift`), deshalb wird auch nur für diese vier ein Fake gebraucht.
// `SpeicherFake` (SwiftPM-Testtarget `AusgabenDomainTests`) ist von hier aus nicht importierbar.
// Jeweils ein `actor`, damit der Zähler ohne zusätzliche Synchronisation `Sendable` bleibt.

actor ZaehlenderAusgabenFake: AusgabeRepository {
    private(set) var anzahlSuchenAufrufe = 0
    private let ergebnis: [Ausgabe]

    init(ergebnis: [Ausgabe] = []) {
        self.ergebnis = ergebnis
    }

    func finden(id: UUID) async throws -> Ausgabe? { nil }

    @discardableResult
    func speichern(_ ausgabe: Ausgabe, heute: Kalendertag) async throws -> Ausgabe { ausgabe }

    @discardableResult
    func endgueltigLoeschen(ausgabeID: UUID, heute: Kalendertag) async throws -> Grabstein {
        fatalError("nicht für T-28 benötigt")
    }

    func suchen(_ filter: AusgabenFilter, sortierung: AusgabenSortierung, limit: Int?) async throws -> [Ausgabe] {
        anzahlSuchenAufrufe += 1
        return ergebnis
    }

    func gibtEsAktiveAusgabe() async throws -> Bool { false }
}

actor ZaehlenderKategorienFake: KategorieRepository {
    private(set) var anzahlAlleAufrufe = 0
    private let ergebnis: [Kategorie]

    init(ergebnis: [Kategorie] = []) {
        self.ergebnis = ergebnis
    }

    func finden(id: UUID) async throws -> Kategorie? { nil }

    @discardableResult
    func speichern(_ kategorie: Kategorie, heute: Kalendertag) async throws -> Kategorie { kategorie }

    func alle(einschliesslichArchivierter: Bool) async throws -> [Kategorie] {
        anzahlAlleAufrufe += 1
        return ergebnis
    }

    func loeschen(kategorieID: UUID) async throws {}
}

actor ZaehlenderHaendlerFake: HaendlerRepository {
    private(set) var anzahlAlleAufrufe = 0
    private let ergebnis: [Haendler]

    init(ergebnis: [Haendler] = []) {
        self.ergebnis = ergebnis
    }

    func finden(id: UUID) async throws -> Haendler? { nil }

    @discardableResult
    func speichern(_ haendler: Haendler, heute: Kalendertag) async throws -> Haendler { haendler }

    func alle(einschliesslichArchivierter: Bool) async throws -> [Haendler] {
        anzahlAlleAufrufe += 1
        return ergebnis
    }

    func vorschlaege(fuerEingabe text: String) async throws -> [Haendler] { [] }

    func loeschen(haendlerID: UUID) async throws {}
}

actor ZaehlenderUnterkategorienFake: UnterkategorieRepository {
    private(set) var anzahlFuerKategorieAufrufe = 0
    private let ergebnis: [Unterkategorie]

    init(ergebnis: [Unterkategorie] = []) {
        self.ergebnis = ergebnis
    }

    func finden(id: UUID) async throws -> Unterkategorie? { nil }

    @discardableResult
    func speichern(_ unterkategorie: Unterkategorie, heute: Kalendertag) async throws -> Unterkategorie {
        unterkategorie
    }

    func fuerKategorie(_ kategorieID: UUID, einschliesslichArchivierter: Bool) async throws -> [Unterkategorie] {
        anzahlFuerKategorieAufrufe += 1
        return ergebnis
    }

    func loeschen(unterkategorieID: UUID) async throws {}
}

/// T-28 (UC-09-Nachweis, P9.1 Schritt 10): Die Umschaltung „Kategorien | Händler" löst keinen neuen
/// Repository-Aufruf aus. Getestet direkt gegen `AuswertungenLadezustand` (kein SwiftUI-Rendering,
/// kein Simulator nötig) – siehe `AuswertungenLadezustand.swift` für die Begründung der Extraktion.
@MainActor
@Suite("AuswertungenLadezustand")
struct AuswertungenLadezustandTests {
    private func heute() throws -> Kalendertag { try Kalendertag(jahr: 2026, monat: 8, tag: 13) }

    private func filterkontext(kategorieID: UUID? = nil) -> AuswertungsFilterkontext {
        AuswertungsFilterkontext(zeitraumArt: .aktuellerMonat, kategorieID: kategorieID)
    }

    /// Hauptnachweis: ein Ladezyklus ohne aktiven Kategorie-Drill-down ruft `suchen` dreimal
    /// (Haupt-, Vorperioden-, größte Ausgaben) sowie `KategorieRepository.alle` und
    /// `HaendlerRepository.alle` je einmal auf; `UnterkategorieRepository.fuerKategorie` bleibt bei 0.
    /// Das anschließende Lesen beider Verteilungen (simuliert die Umschaltung) ändert keinen Zähler;
    /// ein zweiter, echter Ladezyklus verdoppelt alle vier Zähler exakt – Beleg, dass die Fakes
    /// tatsächlich funktionsfähig sind und der vorherige Schritt nicht nur an „toten" Zählern grün war.
    @Test(
        "Ein Ladezyklus zählt 3/1/1/0; die Umschaltung ändert keinen Zähler; ein zweiter Ladezyklus verdoppelt alle vier"
    )
    func testUmschaltungLoestKeinenNeuenRepositoryAufrufAus() async throws {
        let ausgabenFake = ZaehlenderAusgabenFake()
        let kategorienFake = ZaehlenderKategorienFake()
        let haendlerFake = ZaehlenderHaendlerFake()
        let unterkategorienFake = ZaehlenderUnterkategorienFake()
        let ladezustand = AuswertungenLadezustand()

        await ladezustand.laden(
            ausgaben: ausgabenFake,
            kategorien: kategorienFake,
            haendler: haendlerFake,
            unterkategorien: unterkategorienFake,
            filterkontext: filterkontext(),
            heute: try heute(),
            anzahlGroessteAusgaben: 10
        )

        #expect(await ausgabenFake.anzahlSuchenAufrufe == 3)
        #expect(await kategorienFake.anzahlAlleAufrufe == 1)
        #expect(await haendlerFake.anzahlAlleAufrufe == 1)
        #expect(await unterkategorienFake.anzahlFuerKategorieAufrufe == 0)

        // Umschaltung „Kategorien | Händler" simuliert: reine Lesezugriffe auf die bereits geladene
        // `ladezustand.ausgaben`-Menge, kein erneutes `laden(...)`.
        _ = Auswertung.verteilungNachKategorie(ladezustand.ausgaben)
        _ = Auswertung.verteilungNachHaendler(ladezustand.ausgaben)

        #expect(await ausgabenFake.anzahlSuchenAufrufe == 3)
        #expect(await kategorienFake.anzahlAlleAufrufe == 1)
        #expect(await haendlerFake.anzahlAlleAufrufe == 1)
        #expect(await unterkategorienFake.anzahlFuerKategorieAufrufe == 0)

        // Ein echter zweiter Ladezyklus (z. B. Zeitraumwechsel) – die Zähler steigen um exakt
        // dieselben Beträge wie beim ersten Aufruf.
        await ladezustand.laden(
            ausgaben: ausgabenFake,
            kategorien: kategorienFake,
            haendler: haendlerFake,
            unterkategorien: unterkategorienFake,
            filterkontext: filterkontext(),
            heute: try heute(),
            anzahlGroessteAusgaben: 10
        )

        #expect(await ausgabenFake.anzahlSuchenAufrufe == 6)
        #expect(await kategorienFake.anzahlAlleAufrufe == 2)
        #expect(await haendlerFake.anzahlAlleAufrufe == 2)
        #expect(await unterkategorienFake.anzahlFuerKategorieAufrufe == 0)
    }

    /// Separater, kleiner Zusatzfall (nicht Teil des Kernnachweises oben): Ist bereits ein
    /// Kategorie-Drill-down aktiv (`filterkontext.kategorieID != nil`), lädt derselbe Ladezyklus
    /// zusätzlich die Unterkategorien-Namen der gewählten Kategorie – exakt einmal, unverändert
    /// gegenüber dem bisherigen View-Code.
    @Test("Ein Ladezyklus mit aktivem Kategorie-Drill-down ruft fuerKategorie genau einmal auf")
    func testLadenMitAktivemDrillDownRuftUnterkategorienGenauEinmalAuf() async throws {
        let ausgabenFake = ZaehlenderAusgabenFake()
        let kategorienFake = ZaehlenderKategorienFake()
        let haendlerFake = ZaehlenderHaendlerFake()
        let unterkategorienFake = ZaehlenderUnterkategorienFake()
        let ladezustand = AuswertungenLadezustand()

        await ladezustand.laden(
            ausgaben: ausgabenFake,
            kategorien: kategorienFake,
            haendler: haendlerFake,
            unterkategorien: unterkategorienFake,
            filterkontext: filterkontext(kategorieID: UUID()),
            heute: try heute(),
            anzahlGroessteAusgaben: 10
        )

        #expect(await unterkategorienFake.anzahlFuerKategorieAufrufe == 1)
    }
}
