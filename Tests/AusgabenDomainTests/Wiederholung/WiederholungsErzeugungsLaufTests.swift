import AusgabenDomain
import Foundation
import Testing

/// Isolierter Zähler, der beim Betreten prüft/festhält, ob bereits ein anderer Aufruf aktiv ist,
/// bevor eine künstliche Verzögerung beginnt (P7-Akzeptanzmatrix, Pflicht-Tests Ebene 1).
actor AufrufZaehler {
    private(set) var aufrufeGesamt = 0
    private var aktiv = false
    private(set) var wurdeJeGleichzeitigBetreten = false

    /// Liefert die fortlaufende Nummer dieses Betretens – dient dem Test als Nachweis, ob der
    /// Fake-Methodenrumpf tatsächlich einmal oder zweimal ausgeführt wurde.
    func betreten() -> Int {
        aufrufeGesamt += 1
        if aktiv { wurdeJeGleichzeitigBetreten = true }
        aktiv = true
        return aufrufeGesamt
    }

    func verlassen() {
        aktiv = false
    }
}

/// Enthält eine **echte Unterbrechung** (`Task.sleep`) im Methodenrumpf statt eines rein synchronen
/// Zählers – nur so kann ein zweiter, gleichzeitiger Aufruf überhaupt Gelegenheit bekommen, den Actor
/// tatsächlich reentrant zu betreten (siehe `WiederholungsErzeugungsLauf`-Dokumentation). Das
/// Ergebnis trägt die Laufnummer als Betrag, damit zwei tatsächlich unabhängig ausgeführte Läufe auch
/// unterschiedliche Ergebnisse lieferten – ein reines `Equatable`-Ergebnis mit leerem Inhalt würde das
/// nicht aufdecken.
struct VerzoegerteWiederholungsErzeugungFake: WiederholungsErzeugung {
    let zaehler: AufrufZaehler
    let markierungsSerieID: UUID
    let verzoegerungMillisekunden: UInt64
    let markierungsTag: Kalendertag

    func vollstaendigenLaufDurchfuehren(heute: Kalendertag) async throws -> WiederholungsErzeugungsErgebnis {
        let laufnummer = await zaehler.betreten()
        try await Task.sleep(for: .milliseconds(verzoegerungMillisekunden))
        await zaehler.verlassen()
        let markierung = try Ausgabe(
            metadaten: .neuAngelegt(heute: markierungsTag),
            betrag: try Geldbetrag(cent: Int64(laufnummer)),
            datum: markierungsTag,
            heute: markierungsTag,
            kategorieID: UUID(),
            herkunft: .wiederkehrend
        )
        return WiederholungsErzeugungsErgebnis(neueAusgabenJeSerie: [markierungsSerieID: [markierung]])
    }
}

enum WiederholungsErzeugungsLaufTestFehler: Error, Equatable {
    case injiziert
}

struct FehlschlagendeWiederholungsErzeugungFake: WiederholungsErzeugung {
    let zaehler: AufrufZaehler
    let verzoegerungMillisekunden: UInt64

    func vollstaendigenLaufDurchfuehren(heute: Kalendertag) async throws -> WiederholungsErzeugungsErgebnis {
        _ = await zaehler.betreten()
        try await Task.sleep(for: .milliseconds(verzoegerungMillisekunden))
        await zaehler.verlassen()
        throw WiederholungsErzeugungsLaufTestFehler.injiziert
    }
}

@Suite("WiederholungsErzeugungsLauf – Laufsperre (Entscheidung 8, Invariante 15)")
struct WiederholungsErzeugungsLaufTests {
    @Test(
        """
        Zwei mit async let gleichzeitig ausgelöste Aufrufe – der zweite eintreffend während der \
        künstlichen Verzögerung des ersten – teilen sich dieselbe, tatsächlich nur einmal ausgeführte Task
        """
    )
    func testReentranzWaehrendEchtemAwaitWirdVerhindert() async throws {
        let zaehler = AufrufZaehler()
        let heute = try tag(2026, 3, 1)
        let fake = VerzoegerteWiederholungsErzeugungFake(
            zaehler: zaehler,
            markierungsSerieID: UUID(),
            verzoegerungMillisekunden: 150,
            markierungsTag: heute
        )
        let lauf = WiederholungsErzeugungsLauf(erzeugung: fake)

        async let ersterAufruf = lauf.durchfuehren(heute: heute)
        try await Task.sleep(for: .milliseconds(30))  // sicherstellen: der erste Aufruf steckt bereits im await
        async let zweiterAufruf = lauf.durchfuehren(heute: heute)

        let (erstesErgebnis, zweitesErgebnis) = try await (ersterAufruf, zweiterAufruf)

        let gesamtAufrufe = await zaehler.aufrufeGesamt
        #expect(gesamtAufrufe == 1, "Der Fake-Methodenrumpf darf exakt einmal aufgerufen worden sein, nicht zweimal.")
        let gleichzeitigAktiv = await zaehler.wurdeJeGleichzeitigBetreten
        #expect(!gleichzeitigAktiv, "Zu keinem Zeitpunkt dürfen zwei Ausführungen gleichzeitig aktiv gewesen sein.")
        #expect(erstesErgebnis == zweitesErgebnis, "Beide Aufrufe müssen dasselbe geteilte Ergebnis liefern.")
    }

    @Test(
        "Ein dritter, erst nach vollständigem Abschluss ausgelöster Aufruf startet eine neue, eigenständige Ausführung")
    func testAufrufNachAbschlussStartetNeuenUnabhaengigenLauf() async throws {
        let zaehler = AufrufZaehler()
        let heute = try tag(2026, 3, 1)
        let fake = VerzoegerteWiederholungsErzeugungFake(
            zaehler: zaehler,
            markierungsSerieID: UUID(),
            verzoegerungMillisekunden: 20,
            markierungsTag: heute
        )
        let lauf = WiederholungsErzeugungsLauf(erzeugung: fake)

        _ = try await lauf.durchfuehren(heute: heute)
        _ = try await lauf.durchfuehren(heute: heute)

        let gesamtAufrufe = await zaehler.aufrufeGesamt
        #expect(
            gesamtAufrufe == 2,
            "Die Sperre muss nach Abschluss zurückgesetzt sein – kein dauerhaft blockierter Zustand.")
    }

    @Test(
        "Ein Fehlschlag der geteilten Task erreicht alle wartenden Aufrufer; danach startet ein neuer, unabhängiger Lauf"
    )
    func testFehlschlagWirdGeteiltDanachNeuerLauf() async throws {
        let zaehler = AufrufZaehler()
        let heute = try tag(2026, 3, 1)
        let fake = FehlschlagendeWiederholungsErzeugungFake(zaehler: zaehler, verzoegerungMillisekunden: 100)
        let lauf = WiederholungsErzeugungsLauf(erzeugung: fake)

        async let erstesErgebnis = try? await lauf.durchfuehren(heute: heute)
        try await Task.sleep(for: .milliseconds(20))
        async let zweitesErgebnis = try? await lauf.durchfuehren(heute: heute)

        let (erstes, zweites) = await (erstesErgebnis, zweitesErgebnis)
        #expect(erstes == nil, "Ein Fehlschlag muss auch beim angehängten zweiten Aufruf ankommen.")
        #expect(zweites == nil)

        let aufrufeNachFehlschlag = await zaehler.aufrufeGesamt
        #expect(aufrufeNachFehlschlag == 1, "Beide Aufrufe teilen sich dieselbe, einmal fehlgeschlagene Task.")

        // laufenderTask wurde beim Verlassen zurückgesetzt – ein danach eintreffender Aufruf startet neu.
        _ = try? await lauf.durchfuehren(heute: heute)
        let aufrufeGesamt = await zaehler.aufrufeGesamt
        #expect(aufrufeGesamt == 2, "Kein dauerhaft blockierter Zustand nach einem Fehlschlag.")
    }
}
