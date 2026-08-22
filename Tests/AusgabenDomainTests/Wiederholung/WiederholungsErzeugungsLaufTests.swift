import AusgabenDomain
import Foundation
import Testing

@testable import AusgabenDomain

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

/// Protokolliert jede tatsächliche Ausführung mit ihrem `heute` und erlaubt dem Test, deterministisch
/// auf den Beginn der ersten Ausführung zu warten, statt sich auf eine geschätzte Verzögerung
/// verlassen zu müssen (gezielte P7-Nachbesserung zu Opus-Review-Befund B-4).
actor AufrufProtokoll {
    private(set) var aufrufeHeute: [Kalendertag] = []
    private var wartendeAufErstenAufruf: [CheckedContinuation<Void, Never>] = []

    func aufrufBegonnen(heute: Kalendertag) {
        aufrufeHeute.append(heute)
        if aufrufeHeute.count == 1 {
            for wartender in wartendeAufErstenAufruf { wartender.resume() }
            wartendeAufErstenAufruf.removeAll()
        }
    }

    func warteBisErsterAufrufBegonnenHat() async {
        if !aufrufeHeute.isEmpty { return }
        await withCheckedContinuation { wartendeAufErstenAufruf.append($0) }
    }
}

/// Hält eine Ausführung an, bis der Test sie explizit freigibt – erlaubt, den genauen Moment zu
/// steuern, in dem ein laufender Lauf tatsächlich abschließt, unabhängig von einer geschätzten
/// Verzögerung.
actor Freigabetor {
    private var freigegeben = false
    private var wartende: [CheckedContinuation<Void, Never>] = []

    func warte() async {
        if freigegeben { return }
        await withCheckedContinuation { wartende.append($0) }
    }

    func freigeben() {
        freigegeben = true
        for wartender in wartende { wartender.resume() }
        wartende.removeAll()
    }
}

/// Deterministisches Signal für den exakten Moment, in dem eine bestimmte Segmentkennung registriert
/// wurde (`WiederholungsErzeugungsLauf.testHakenNachRegistrierung`, nur über `@testable import`
/// sichtbar) – kein `Task.yield()`/Timing. Der Haken feuert synchron als Teil der Registrierung, direkt
/// bevor der registrierende Aufruf auf den Abschluss seines Segments wartet; `warteBisRegistriert(_:)`
/// kehrt deshalb garantiert erst zurück, nachdem die Registrierung (einschließlich `spitzenKennung`)
/// tatsächlich abgeschlossen ist.
actor RegistrierungsSignal {
    private var registrierteKennungen: Set<Int> = []
    private var wartendeJeKennung: [Int: [CheckedContinuation<Void, Never>]] = [:]

    func registriert(kennung: Int) {
        registrierteKennungen.insert(kennung)
        if let wartende = wartendeJeKennung.removeValue(forKey: kennung) {
            for wartender in wartende { wartender.resume() }
        }
    }

    func warteBisRegistriert(_ kennung: Int) async {
        if registrierteKennungen.contains(kennung) { return }
        await withCheckedContinuation { wartendeJeKennung[kennung, default: []].append($0) }
    }
}

/// Meldet den Beginn jeder Ausführung sofort (`protokoll.aufrufBegonnen`) und blockiert danach, bis
/// der Test `tor.freigeben()` aufruft – so lässt sich exakt steuern, wie lange ein Lauf „läuft".
struct GesteuerteWiederholungsErzeugungFake: WiederholungsErzeugung {
    let protokoll: AufrufProtokoll
    let tor: Freigabetor
    let markierungsSerieID: UUID

    func vollstaendigenLaufDurchfuehren(heute: Kalendertag) async throws -> WiederholungsErzeugungsErgebnis {
        await protokoll.aufrufBegonnen(heute: heute)
        await tor.warte()
        let markierung = try Ausgabe(
            metadaten: .neuAngelegt(heute: heute),
            betrag: try Geldbetrag(cent: 1),
            datum: heute,
            heute: heute,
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

    @Test(
        """
        Ein Aufrufer mit einem späteren heute, der während eines laufenden Laufs eintrifft, erhält \
        zuverlässig einen Nachlauf bis zu seinem eigenen Datum, statt sich nur an das ältere Ergebnis \
        anzuhängen (gezielte Nachbesserung zu Opus-Review-Befund B-4)
        """
    )
    func testSpaeteresHeuteWaehrendLaufendemAufrufErzwingtNachlauf() async throws {
        let protokoll = AufrufProtokoll()
        let tor = Freigabetor()
        let frueheresHeute = try tag(2026, 3, 20)
        let spaeteresHeute = try tag(2026, 3, 21)
        let fake = GesteuerteWiederholungsErzeugungFake(protokoll: protokoll, tor: tor, markierungsSerieID: UUID())
        let lauf = WiederholungsErzeugungsLauf(erzeugung: fake)

        async let erstesErgebnis = lauf.durchfuehren(heute: frueheresHeute)
        // Deterministisch statt zeitbasiert: wartet, bis der erste Aufruf den Fake tatsächlich
        // betreten hat und dort blockiert (`tor.warte()`) – erst dann steht fest, dass ein jetzt
        // ausgelöster zweiter Aufruf während eines tatsächlich noch laufenden Laufs eintrifft.
        await protokoll.warteBisErsterAufrufBegonnenHat()

        async let zweitesErgebnis = lauf.durchfuehren(heute: spaeteresHeute)
        // Kooperative Yields statt einer festen Wartezeit geben dem zweiten Aufruf Gelegenheit, seine
        // synchrone Aktor-Prüfung (anhängen oder als Nachlaufziel vormerken) auszuführen, bevor das
        // Tor geöffnet wird. Selbst falls der zweite Aufruf erst danach bei `durchfuehren(heute:)`
        // ankommt, bleiben die Zusicherungen unten unverändert korrekt: `laufenderTask` ist dann
        // bereits `nil` und er startet stattdessen direkt einen eigenen, ebenfalls zweiten Lauf mit
        // `spaeteresHeute` – ein möglicher zweiter, aber gleichwertig korrekter Codepfad, der dieselben
        // Beobachtungen liefert (zwei Ausführungen, die zweite mit `spaeteresHeute`, unterschiedliche
        // Ergebnisse). Der Test kann durch diese Ungenauigkeit also nie fälschlich grün werden.
        for _ in 0..<5 { await Task.yield() }
        await tor.freigeben()

        let (erstes, zweites) = try await (erstesErgebnis, zweitesErgebnis)

        let aufrufe = await protokoll.aufrufeHeute
        #expect(aufrufe.count == 2, "Zwei tatsächliche Ausführungen: der erste Lauf und sein Nachlauf.")
        #expect(aufrufe.first == frueheresHeute)
        #expect(aufrufe.last == spaeteresHeute, "Der Nachlauf muss tatsächlich mit dem späteren heute laufen.")
        #expect(
            erstes != zweites,
            "Der spätere Aufrufer erhält das Ergebnis seines eigenen Nachlaufs, nicht das Ergebnis des ersten Laufs."
        )
    }

    @Test("Gleichzeitige Aufrufer mit demselben oder älterem heute teilen weiterhin dieselbe laufende Task")
    func testGleichesOderAelteresHeuteTeiltWeiterhinDieselbeTask() async throws {
        let zaehler = AufrufZaehler()
        let gleichesHeute = try tag(2026, 3, 1)
        let fake = VerzoegerteWiederholungsErzeugungFake(
            zaehler: zaehler,
            markierungsSerieID: UUID(),
            verzoegerungMillisekunden: 100,
            markierungsTag: gleichesHeute
        )
        let lauf = WiederholungsErzeugungsLauf(erzeugung: fake)

        async let erstesErgebnis = lauf.durchfuehren(heute: gleichesHeute)
        try await Task.sleep(for: .milliseconds(20))
        async let zweitesErgebnis = lauf.durchfuehren(heute: gleichesHeute)

        let (erstes, zweites) = try await (erstesErgebnis, zweitesErgebnis)
        #expect(erstes == zweites, "heute <= laufendesHeute hängt weiterhin an, statt einen Nachlauf zu erzwingen.")
        let gesamtAufrufe = await zaehler.aufrufeGesamt
        #expect(gesamtAufrufe == 1)
    }

    // MARK: - P8-Akzeptanzmatrix Abschnitt 3.4, Punkt 1 (Snapshot-Fall) und Punkt 4 (Cancellation)

    @Test(
        """
        Ein Aufrufer, der eine höhere Generation anfordert als das aktuell laufende Segment trägt, \
        erzwingt einen Nachlauf auch bei identischem heute – Voraussetzung dafür, dass \
        WiederholungsRegelverwaltung ihren eigenen Schreibvorgang garantiert sieht, selbst wenn ein \
        Lauf mit demselben heute bereits läuft (P8-Akzeptanzmatrix Abschnitt 3.4 Punkt 1)
        """
    )
    func testHoehereGenerationErzwingtNachlaufBeiGleichemHeute() async throws {
        let protokoll = AufrufProtokoll()
        let tor = Freigabetor()
        let heute = try tag(2026, 3, 1)
        let fake = GesteuerteWiederholungsErzeugungFake(protokoll: protokoll, tor: tor, markierungsSerieID: UUID())
        let lauf = WiederholungsErzeugungsLauf(erzeugung: fake)

        async let erstesErgebnis = lauf.durchfuehren(heute: heute)
        await protokoll.warteBisErsterAufrufBegonnenHat()

        // Liest die Kennung NACH dem simulierten Schreibvorgang – muss über der Kennung des bereits
        // laufenden Segments liegen (WiederholungsRegelverwaltungs tatsächliche Aufrufreihenfolge).
        let generationNachSchreiben = await lauf.generationNachSchreibenErmitteln()

        async let zweitesErgebnis = lauf.durchfuehren(heute: heute, mindestensGeneration: generationNachSchreiben)
        for _ in 0..<5 { await Task.yield() }
        await tor.freigeben()

        let (erstes, zweites) = try await (erstesErgebnis, zweitesErgebnis)

        let aufrufe = await protokoll.aufrufeHeute
        #expect(
            aufrufe.count == 2,
            "Trotz identischem heute muss ein zweites, echtes Segment laufen – die angeforderte Generation liegt über der des bereits laufenden Segments."
        )
        #expect(aufrufe.allSatisfy { $0 == heute })
        #expect(
            erstes != zweites,
            "Der zweite Aufrufer erhält das Ergebnis seines eigenen Nachlaufs, nicht das ältere Ergebnis.")
    }

    @Test(
        """
        Trifft während eines laufenden Segments 1 zunächst ein Aufrufer mit Generation 2 (verkettet \
        Segment 2, noch nicht gestartet) und danach – bevor Segment 2 startet – ein weiterer Aufrufer \
        mit Generation 3 ein, verkettet Letzterer ein eigenes Segment 3 an Segment 2, statt an Segment \
        2 anzuhängen: beide Aufrufer kehren erst zurück, sobald ein Segment mit mindestens ihrer \
        eigenen Generation abgeschlossen ist (Nachbesserung: die vorherige Fassung mit geteiltem \
        `ausstehendesHeute` ließ den dritten Aufrufer an Segment 2 anhängen, das nur Kennung 2 trug) – \
        vollständig deterministisch über den `testHakenNachRegistrierung`, kein Task.yield()/Timing
        """
    )
    func testMehrereAufeinanderfolgendeGenerationenVerkettenJeEigenesSegment() async throws {
        let protokoll = AufrufProtokoll()
        let tor = Freigabetor()
        let registrierung = RegistrierungsSignal()
        let heute = try tag(2026, 3, 1)
        let fake = GesteuerteWiederholungsErzeugungFake(protokoll: protokoll, tor: tor, markierungsSerieID: UUID())
        let lauf = WiederholungsErzeugungsLauf(erzeugung: fake)
        await lauf.testHakenSetzen { kennung in await registrierung.registriert(kennung: kennung) }

        // Segment 1: läuft, blockiert im Fake.
        async let erstesErgebnis = lauf.durchfuehren(heute: heute)
        await protokoll.warteBisErsterAufrufBegonnenHat()

        // Aufrufer A (simuliert einen Schreibvorgang, dann eine Generationslesung danach): verkettet
        // Segment 2 an Segment 1 – Segment 2 kann noch nicht starten, Segment 1 blockiert weiterhin.
        let generationA = await lauf.generationNachSchreibenErmitteln()
        async let ergebnisA = lauf.durchfuehren(heute: heute, mindestensGeneration: generationA)
        // Deterministisch statt Task.yield(): kehrt garantiert erst zurück, nachdem Segment 2
        // tatsächlich registriert wurde (der Testhaken feuert synchron als Teil der Registrierung,
        // bevor Aufrufer As Aufruf auf den Abschluss seines Segments wartet) – erst danach steht fest,
        // dass ein jetzt lesender Aufrufer B eine Generation über der von Segment 2 erhält.
        await registrierung.warteBisRegistriert(generationA)

        // Aufrufer B (ein zweiter, unabhängiger Schreibvorgang, dicht nach A, noch während Segment 1
        // weiterhin blockiert und Segment 2 deshalb garantiert noch nicht gestartet ist): muss ein
        // eigenes Segment 3 an die jetzige Kettenspitze (Segment 2) verketten, nicht an Segment 2
        // selbst anhängen – Segment 2 trägt nur Kennung 2, B braucht mindestens Kennung 3.
        let generationB = await lauf.generationNachSchreibenErmitteln()
        #expect(generationB > generationA, "B liest seine Generation erst nach A – ihr Wert muss strikt höher sein.")
        async let ergebnisB = lauf.durchfuehren(heute: heute, mindestensGeneration: generationB)
        // Deterministisch: kehrt erst zurück, nachdem Segment 3 tatsächlich registriert wurde.
        await registrierung.warteBisRegistriert(generationB)

        await tor.freigeben()

        let (erstes, resultatA, resultatB) = try await (erstesErgebnis, ergebnisA, ergebnisB)

        let aufrufe = await protokoll.aufrufeHeute
        #expect(
            aufrufe.count == 3,
            "Drei tatsächliche, strikt nacheinander laufende Segmente: Segment 1, Segment 2 (für A), Segment 3 (für B)."
        )
        #expect(
            resultatA != erstes && resultatB != erstes && resultatB != resultatA,
            "Alle drei Aufrufer erhalten das Ergebnis ihres jeweils eigenen Segments, keines wird mit einem anderen geteilt."
        )
    }

    @Test(
        """
        Ein Abbruch des wartenden Aufrufers unterbricht weder den Laufkörper noch räumt er die Sperre \
        vorzeitig – ein danach eintreffender dritter Aufrufer hängt sich weiterhin am selben, noch \
        laufenden Segment an, statt ein zweites zu starten (P8-Akzeptanzmatrix Abschnitt 3.4 Punkt 4)
        """
    )
    func testAbbruchDesWartersUnterbrichtLaufkoerperNichtUndRaeumtSperreNichtVorzeitig() async throws {
        let protokoll = AufrufProtokoll()
        let tor = Freigabetor()
        let heute = try tag(2026, 3, 1)
        let fake = GesteuerteWiederholungsErzeugungFake(protokoll: protokoll, tor: tor, markierungsSerieID: UUID())
        let lauf = WiederholungsErzeugungsLauf(erzeugung: fake)

        // Der registrierende Aufrufer läuft in einer eigenen, unstrukturierten Task, die der Test
        // gezielt abbricht, während der Fake-Laufkörper noch im Tor blockiert.
        let registrierenderTask = Task {
            try await lauf.durchfuehren(heute: heute)
        }
        await protokoll.warteBisErsterAufrufBegonnenHat()
        registrierenderTask.cancel()
        for _ in 0..<5 { await Task.yield() }

        // Ein dritter, unabhängiger Aufrufer mit demselben heute hängt sich – trotz des Abbruchs des
        // registrierenden Aufrufers – weiterhin an dasselbe, noch laufende Segment an. Würde die
        // Sperre durch den Abbruch vorzeitig geräumt, würde dieser Aufruf fälschlich ein zweites,
        // eigenständiges Segment starten.
        async let dritterAufrufer = lauf.durchfuehren(heute: heute)
        for _ in 0..<5 { await Task.yield() }
        await tor.freigeben()

        _ = try? await registrierenderTask.value
        _ = try await dritterAufrufer

        let aufrufe = await protokoll.aufrufeHeute
        #expect(
            aufrufe.count == 1,
            "Der Fake-Laufkörper darf trotz des Abbruchs des wartenden Aufrufers nur einmal tatsächlich ausgeführt worden sein."
        )

        // Nach echtem Abschluss ist die Sperre wieder frei – ein weiterer Aufruf startet ein neues,
        // unabhängiges Segment, kein dauerhaft „hängengebliebener" Zustand.
        _ = try await lauf.durchfuehren(heute: heute)
        let aufrufeNachAbschluss = await protokoll.aufrufeHeute
        #expect(aufrufeNachAbschluss.count == 2)
    }
}
