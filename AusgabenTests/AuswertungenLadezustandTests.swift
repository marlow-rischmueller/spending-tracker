import AusgabenDomain
import Foundation
import Testing

@testable import Ausgaben

// MARK: - Zählende Test-Doppelgänger (T-28, erweitert um die Schritt-11-K14-Gegenmaßnahme L-1 bis L-5)
//
// Eigenständige Fakes, lokal in diesem Target definiert – `AuswertungenLadezustand.laden(...)` nimmt
// bewusst vier einzelne Repository-Protokolle statt des vollen `AppRepositories`-Werts entgegen (siehe
// `AuswertungenLadezustand.swift`), deshalb wird auch nur für diese vier ein Fake gebraucht.
// `SpeicherFake` (SwiftPM-Testtarget `AusgabenDomainTests`) ist von hier aus nicht importierbar.
// Jeweils ein `actor`, damit der Zähler ohne zusätzliche Synchronisation `Sendable` bleibt.

actor ZaehlenderAusgabenFake: AusgabeRepository {
    private(set) var anzahlSuchenAufrufe = 0
    /// Schritt-11-K14-Gegenmaßnahme (L-1, Opus-Review-Befund B-2): eigener Zähler für den neuen,
    /// sortierungsfreien Pfad – `AuswertungenLadezustand.laden(...)` ruft künftig beide Methoden auf,
    /// eine gemeinsame Zählung würde die T-28-Zusicherung „Umschaltung löst keinen neuen
    /// Repository-Aufruf aus" auf einen Bruchteil ihrer Aussagekraft reduzieren, ohne dass ein Test
    /// rot würde.
    private(set) var anzahlOhneReihenfolgeAufrufe = 0
    private let ergebnis: [Ausgabe]
    /// Bewusst ein **eigenständiges** Ergebnis für den sortierungsfreien Pfad (Opus-Review-Empfehlung
    /// 2.4/L-2): Ein Test, der `hauptErgebnis`/`vorperiodeErgebnis` gegen den Inhalt dieses Ergebnisses
    /// statt gegen `ergebnis` prüft, macht sichtbar, dass beide Ladezustandsfelder tatsächlich aus dem
    /// neuen Pfad stammen, nicht nur zufällig gleich aussehen.
    private let ergebnisOhneReihenfolge: [Ausgabe]
    /// L-4 (Race-Nachweis): wird, sofern gesetzt, unmittelbar bei Eintritt in
    /// `ausgabenOhneReihenfolge(_:)` freigegeben – signalisiert dem Test, dass dieser Durchlauf seine
    /// Generation bereits synchron vor jedem `await` erhalten hat (`Ladekoordinator.neuerDurchlauf()`).
    private let gestartetSignal: Freigabepunkt?
    /// L-4: wird, sofern gesetzt, vor der Rückgabe abgewartet – hält diesen Aufruf künstlich an, bis
    /// der Test einen zwischenzeitlich gestarteten neueren Durchlauf vollständig abgeschlossen hat.
    private let fortsetzenGate: Freigabepunkt?

    init(
        ergebnis: [Ausgabe] = [],
        ergebnisOhneReihenfolge: [Ausgabe]? = nil,
        gestartetSignal: Freigabepunkt? = nil,
        fortsetzenGate: Freigabepunkt? = nil
    ) {
        self.ergebnis = ergebnis
        self.ergebnisOhneReihenfolge = ergebnisOhneReihenfolge ?? ergebnis
        self.gestartetSignal = gestartetSignal
        self.fortsetzenGate = fortsetzenGate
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

    func ausgabenOhneReihenfolge(_ filter: AusgabenFilter) async throws -> [Ausgabe] {
        anzahlOhneReihenfolgeAufrufe += 1
        if let gestartetSignal { await gestartetSignal.freigeben() }
        if let fortsetzenGate { await fortsetzenGate.warten() }
        return ergebnisOhneReihenfolge
    }

    func gibtEsAktiveAusgabe() async throws -> Bool { false }
}

/// L-3: `ausgabenOhneReihenfolge(_:)` schlägt fehl; `suchen(...)` (für `groessteErgebnis`) bleibt
/// funktionsfähig – wie bei einem punktuellen Persistenzfehler des neuen Pfads.
actor FehlerwerfenderOhneReihenfolgeFake: AusgabeRepository {
    struct Testfehler: Error, LocalizedError {
        var errorDescription: String? { "Absichtlicher L-3-Testfehler" }
    }

    private let ergebnisFuerSuchen: [Ausgabe]

    init(ergebnisFuerSuchen: [Ausgabe] = []) {
        self.ergebnisFuerSuchen = ergebnisFuerSuchen
    }

    func finden(id: UUID) async throws -> Ausgabe? { nil }

    @discardableResult
    func speichern(_ ausgabe: Ausgabe, heute: Kalendertag) async throws -> Ausgabe { ausgabe }

    @discardableResult
    func endgueltigLoeschen(ausgabeID: UUID, heute: Kalendertag) async throws -> Grabstein {
        fatalError("nicht für L-3 benötigt")
    }

    func suchen(_ filter: AusgabenFilter, sortierung: AusgabenSortierung, limit: Int?) async throws -> [Ausgabe] {
        ergebnisFuerSuchen
    }

    func ausgabenOhneReihenfolge(_ filter: AusgabenFilter) async throws -> [Ausgabe] {
        throw Testfehler()
    }

    func gibtEsAktiveAusgabe() async throws -> Bool { false }
}

/// Reiner Testhelfer (kein Produktivcode): ein einmalig auslösbares, manuell gesteuertes Warten –
/// Ersatz für `Task.sleep` in L-4 (Race-Nachweis), damit die Reihenfolge zweier überlappender
/// `laden(...)`-Durchläufe deterministisch bleibt, statt von Zeitschätzungen abzuhängen.
actor Freigabepunkt {
    private var freigegeben = false
    private var wartende: [CheckedContinuation<Void, Never>] = []

    func warten() async {
        if freigegeben { return }
        await withCheckedContinuation { continuation in
            wartende.append(continuation)
        }
    }

    func freigeben() {
        guard !freigegeben else { return }
        freigegeben = true
        let alle = wartende
        wartende = []
        for continuation in alle { continuation.resume() }
    }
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

/// T-28 (UC-09-Nachweis, P9.1 Schritt 10, erweitert um L-1/L-2 der Schritt-11-K14-Gegenmaßnahme): Die
/// Umschaltung „Kategorien | Händler" löst keinen neuen Repository-Aufruf aus. Getestet direkt gegen
/// `AuswertungenLadezustand` (kein SwiftUI-Rendering, kein Simulator nötig) – siehe
/// `AuswertungenLadezustand.swift` für die Begründung der Extraktion.
@MainActor
@Suite("AuswertungenLadezustand")
struct AuswertungenLadezustandTests {
    private func heute() throws -> Kalendertag { try Kalendertag(jahr: 2026, monat: 8, tag: 13) }

    private func filterkontext(kategorieID: UUID? = nil) -> AuswertungsFilterkontext {
        AuswertungsFilterkontext(zeitraumArt: .aktuellerMonat, kategorieID: kategorieID)
    }

    /// Minimale, aber vollständig validierte `Ausgabe` – ausschließlich zur Unterscheidung mehrerer
    /// Fake-Ergebnisse in diesen Tests (L-2, L-4), keine Fachlogikprüfung.
    private func testAusgabe(betragCent: Int64, tag: Kalendertag) throws -> Ausgabe {
        try Ausgabe(
            metadaten: try EntitaetsMetadaten(
                id: UUID(), erstelltAm: tag, geaendertAm: tag,
                aenderungskennung: Aenderungskennung(revision: 1, geraeteID: UUID())
            ),
            betrag: try Geldbetrag(cent: betragCent),
            datum: tag,
            heute: tag,
            kategorieID: UUID()
        )
    }

    /// L-1 (Schritt-11-K14-Gegenmaßnahme): Ein Ladezyklus ohne aktiven Kategorie-Drill-down ruft
    /// `ausgabenOhneReihenfolge` **zweimal** (Haupt-, Vorperiodenausgaben) und `suchen` **einmal**
    /// (größte Ausgaben) auf – vor der Gegenmaßnahme liefen alle drei über `suchen`. Zusätzlich
    /// `KategorieRepository.alle` und `HaendlerRepository.alle` je einmal;
    /// `UnterkategorieRepository.fuerKategorie` bleibt bei 0. Das anschließende Lesen beider
    /// Verteilungen (simuliert die Umschaltung) ändert keinen Zähler (L-1, Fortsetzung); ein zweiter,
    /// echter Ladezyklus verdoppelt alle fünf Zähler exakt – Beleg, dass die Fakes tatsächlich
    /// funktionsfähig sind und der vorherige Schritt nicht nur an „toten" Zählern grün war.
    @Test(
        "Ein Ladezyklus zählt 2 unsortierte/1 sortierten Ausgabenabruf sowie 1/1/0 für Kategorien/Händler/Unterkategorien; die Umschaltung ändert keinen Zähler; ein zweiter Ladezyklus verdoppelt alle fünf"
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

        #expect(await ausgabenFake.anzahlOhneReihenfolgeAufrufe == 2)
        #expect(await ausgabenFake.anzahlSuchenAufrufe == 1)
        #expect(await kategorienFake.anzahlAlleAufrufe == 1)
        #expect(await haendlerFake.anzahlAlleAufrufe == 1)
        #expect(await unterkategorienFake.anzahlFuerKategorieAufrufe == 0)

        // Umschaltung „Kategorien | Händler" simuliert: reine Lesezugriffe auf die bereits geladene
        // `ladezustand.ausgaben`-Menge, kein erneutes `laden(...)`.
        _ = Auswertung.verteilungNachKategorie(ladezustand.ausgaben)
        _ = Auswertung.verteilungNachHaendler(ladezustand.ausgaben)

        #expect(await ausgabenFake.anzahlOhneReihenfolgeAufrufe == 2)
        #expect(await ausgabenFake.anzahlSuchenAufrufe == 1)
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

        #expect(await ausgabenFake.anzahlOhneReihenfolgeAufrufe == 4)
        #expect(await ausgabenFake.anzahlSuchenAufrufe == 2)
        #expect(await kategorienFake.anzahlAlleAufrufe == 2)
        #expect(await haendlerFake.anzahlAlleAufrufe == 2)
        #expect(await unterkategorienFake.anzahlFuerKategorieAufrufe == 0)
    }

    /// L-2: `ausgaben`/`vorperiodeAusgaben` stammen tatsächlich aus dem neuen, sortierungsfreien Pfad
    /// – nicht nur zufällig gleich aussehend wie `suchen(...)`s Ergebnis –, während `groessteAusgaben`
    /// weiterhin aus dem sortierten Pfad stammt und dessen Reihenfolge unverändert behält.
    @Test("hauptErgebnis/vorperiodeErgebnis stammen aus dem neuen Pfad; groessteAusgaben bleiben sortiert")
    func testHauptUndVorperiodeStammenAusNeuemPfadGroessteBleibenSortiert() async throws {
        let tag = try heute()
        let ausUnsortiertemPfad = try testAusgabe(betragCent: 100, tag: tag)
        // Bewusst in absteigender Betragsreihenfolge übergeben, wie `suchen(..., sortierung:
        // .betragAbsteigend)` sie liefern würde – der Test prüft, dass genau diese Reihenfolge
        // erhalten bleibt.
        let groessterZuerst = try testAusgabe(betragCent: 900, tag: tag)
        let kleinerDanach = try testAusgabe(betragCent: 200, tag: tag)
        let ausgabenFake = ZaehlenderAusgabenFake(
            ergebnis: [groessterZuerst, kleinerDanach],
            ergebnisOhneReihenfolge: [ausUnsortiertemPfad]
        )
        let ladezustand = AuswertungenLadezustand()

        await ladezustand.laden(
            ausgaben: ausgabenFake,
            kategorien: ZaehlenderKategorienFake(),
            haendler: ZaehlenderHaendlerFake(),
            unterkategorien: ZaehlenderUnterkategorienFake(),
            filterkontext: filterkontext(),
            heute: tag,
            anzahlGroessteAusgaben: 10
        )

        #expect(ladezustand.ausgaben.map(\.metadaten.id) == [ausUnsortiertemPfad.metadaten.id])
        #expect(ladezustand.vorperiodeAusgaben.map(\.metadaten.id) == [ausUnsortiertemPfad.metadaten.id])
        #expect(
            ladezustand.groessteAusgaben.map(\.metadaten.id)
                == [groessterZuerst.metadaten.id, kleinerDanach.metadaten.id]
        )
    }

    /// L-3: Schlägt der neue, sortierungsfreie Pfad fehl, landet der Ladezyklus im selben
    /// `fehlermeldung`-Zustand wie ein Fehler im bisherigen `suchen(...)`-Pfad – bereits angezeigte
    /// Daten aus einem vorherigen erfolgreichen Durchlauf bleiben dabei unverändert sichtbar.
    @Test("Ein Fehler im neuen Pfad setzt fehlermeldung; vorhandene Daten bleiben sichtbar")
    func testFehlerImNeuenPfadLaeuftInDenselbenFehlerzustand() async throws {
        let tag = try heute()
        let ladezustand = AuswertungenLadezustand()
        let bereitsGeladen = try testAusgabe(betragCent: 100, tag: tag)

        // Erster, erfolgreicher Durchlauf – legt sichtbare Daten an.
        await ladezustand.laden(
            ausgaben: ZaehlenderAusgabenFake(ergebnisOhneReihenfolge: [bereitsGeladen]),
            kategorien: ZaehlenderKategorienFake(),
            haendler: ZaehlenderHaendlerFake(),
            unterkategorien: ZaehlenderUnterkategorienFake(),
            filterkontext: filterkontext(),
            heute: tag,
            anzahlGroessteAusgaben: 10
        )
        #expect(ladezustand.ausgaben.map(\.metadaten.id) == [bereitsGeladen.metadaten.id])
        #expect(ladezustand.fehlermeldung == nil)

        // Zweiter Durchlauf: der neue Pfad schlägt fehl.
        await ladezustand.laden(
            ausgaben: FehlerwerfenderOhneReihenfolgeFake(),
            kategorien: ZaehlenderKategorienFake(),
            haendler: ZaehlenderHaendlerFake(),
            unterkategorien: ZaehlenderUnterkategorienFake(),
            filterkontext: filterkontext(),
            heute: tag,
            anzahlGroessteAusgaben: 10
        )

        #expect(ladezustand.fehlermeldung != nil)
        #expect(ladezustand.ausgaben.map(\.metadaten.id) == [bereitsGeladen.metadaten.id])
    }

    /// L-4: Ein älterer, aber erst später abgeschlossener Durchlauf überschreibt keinen inzwischen
    /// erfolgreich abgeschlossenen neueren Durchlauf – jetzt über beide Methoden hinweg (der neue
    /// sortierungsfreie Pfad ist Teil desselben Ladekoordinator-Schutzes wie zuvor `suchen(...)`).
    /// Deterministisch über `Freigabepunkt` statt `Task.sleep`: Der ältere Durchlauf signalisiert beim
    /// Eintritt in `ausgabenOhneReihenfolge(_:)`, dass er seine (niedrigere) Generation bereits
    /// synchron erhalten hat, und wartet danach künstlich, bis der Test den neueren Durchlauf
    /// vollständig abgeschlossen hat.
    @Test("Ein älterer, später abgeschlossener Ladezyklus überschreibt keinen neueren Zustand")
    func testAltererDurchlaufUeberschreibtNeuerenZustandNicht() async throws {
        let tag = try heute()
        let ladezustand = AuswertungenLadezustand()

        let alterWert = try testAusgabe(betragCent: 100, tag: tag)
        let neuerWert = try testAusgabe(betragCent: 200, tag: tag)

        let gestartetSignal = Freigabepunkt()
        let fortsetzenGate = Freigabepunkt()
        let altesRepo = ZaehlenderAusgabenFake(
            ergebnisOhneReihenfolge: [alterWert],
            gestartetSignal: gestartetSignal,
            fortsetzenGate: fortsetzenGate
        )
        let neuesRepo = ZaehlenderAusgabenFake(ergebnisOhneReihenfolge: [neuerWert])

        async let alterDurchlauf: Void = ladezustand.laden(
            ausgaben: altesRepo,
            kategorien: ZaehlenderKategorienFake(),
            haendler: ZaehlenderHaendlerFake(),
            unterkategorien: ZaehlenderUnterkategorienFake(),
            filterkontext: filterkontext(),
            heute: tag,
            anzahlGroessteAusgaben: 10
        )

        // Wartet, bis der ältere Durchlauf seine (niedrigere) Generation garantiert bereits erhalten
        // hat – `Ladekoordinator.neuerDurchlauf()` läuft synchron vor jedem `await` in `laden(...)`.
        await gestartetSignal.warten()

        // Der neuere Durchlauf läuft vollständig durch, während der ältere noch am Gate wartet.
        await ladezustand.laden(
            ausgaben: neuesRepo,
            kategorien: ZaehlenderKategorienFake(),
            haendler: ZaehlenderHaendlerFake(),
            unterkategorien: ZaehlenderUnterkategorienFake(),
            filterkontext: filterkontext(),
            heute: tag,
            anzahlGroessteAusgaben: 10
        )
        #expect(ladezustand.ausgaben.map(\.metadaten.id) == [neuerWert.metadaten.id])

        // Der ältere Durchlauf darf jetzt zu Ende laufen – er muss sein (jetzt veraltetes) Ergebnis
        // verwerfen, nicht den bereits gesetzten neueren Zustand überschreiben.
        await fortsetzenGate.freigeben()
        await alterDurchlauf

        #expect(ladezustand.ausgaben.map(\.metadaten.id) == [neuerWert.metadaten.id])
        #expect(ladezustand.fehlermeldung == nil)
    }

    /// L-5: `geladenerZeitraum` bleibt nach einem erfolgreichen Ladezyklus über den neuen Pfad
    /// weiterhin exakt der Zeitraum des aktuellen Hauptfilters – unverändert durch die Umstellung von
    /// `suchen(...)` auf `ausgabenOhneReihenfolge(...)`.
    @Test("geladenerZeitraum bleibt der Zeitraum des aktuellen Hauptfilters")
    func testGeladenerZeitraumBleibtZeitraumDesHauptfilters() async throws {
        let tag = try heute()
        let ladezustand = AuswertungenLadezustand()
        let kontext = filterkontext()

        await ladezustand.laden(
            ausgaben: ZaehlenderAusgabenFake(),
            kategorien: ZaehlenderKategorienFake(),
            haendler: ZaehlenderHaendlerFake(),
            unterkategorien: ZaehlenderUnterkategorienFake(),
            filterkontext: kontext,
            heute: tag,
            anzahlGroessteAusgaben: 10
        )

        #expect(ladezustand.geladenerZeitraum == (try kontext.aktuellerFilter(heute: tag)).zeitraum)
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
