import Testing

@testable import Ausgaben

/// Deterministischer Nachweis für das „wer zuletzt gestartet hat, gewinnt"-Muster
/// (P8-Akzeptanzmatrix Abschnitt 3.4 Punkt 3, schließt den vormals als Opus-Review-Befund R-2
/// dokumentierten Befund in `AusgabenListeAnsicht`). Erstes echtes App-Target-Unit-Test-Target seit
/// P2 (`AusgabenTests/AusgabenTests.swift`: „App-spezifische Unit-Tests kommen erst dazu, wenn im
/// App-Target selbst Logik entsteht, die nicht in AusgabenDomain gehört") – `Ladekoordinator` ist
/// UI-Ladekoordination, keine Fachlogik, gehört deshalb nicht in `AusgabenDomainTests`.
///
/// Bewusst ohne `Task.sleep`/Timing: `istAktuell()` hängt ausschließlich von der **Startreihenfolge**
/// zweier `neuerDurchlauf()`-Aufrufe ab, nicht von deren tatsächlicher Abschlussreihenfolge – die
/// Tests bilden deshalb direkt die Startreihenfolge nach, ohne die (in der echten View asynchrone,
/// zeitlich unbestimmte) Ladearbeit selbst nachstellen zu müssen. Das ist kein Kompromiss gegenüber
/// einem echten Nebenläufigkeitstest: Die Eigenschaft, die geprüft werden muss – „nur der zuletzt
/// gestartete Durchlauf ist danach noch aktuell" –, ist per Definition unabhängig davon, wann welcher
/// Durchlauf tatsächlich fertig wird.
@MainActor
@Suite("Ladekoordinator")
struct LadekoordinatorTests {
    @Test("Ein einzelner Durchlauf ist unmittelbar nach dem Start aktuell")
    func testEinzelnerDurchlaufIstAktuell() {
        let koordinator = Ladekoordinator()
        let (_, istAktuell) = koordinator.neuerDurchlauf()
        #expect(istAktuell())
    }

    @Test(
        """
        Zwei überlappende Durchläufe: nur der zuletzt gestartete ist aktuell – unabhängig davon, in \
        welcher Reihenfolge ihre asynchrone Arbeit später tatsächlich abgeschlossen wird (das \
        entspricht `.task` und `.onReceive(wiederholungsErzeugungAbgeschlossen)`, die eng benachbart \
        in AusgabenListeAnsicht auslösen können)
        """
    )
    func testNeuesterDurchlaufGewinnt() {
        let koordinator = Ladekoordinator()
        let (generationAlt, istAktuellAlt) = koordinator.neuerDurchlauf()
        let (generationNeu, istAktuellNeu) = koordinator.neuerDurchlauf()

        #expect(generationNeu > generationAlt)
        // Beide Prüfungen werden absichtlich NACH beiden Starts aufgerufen (entspricht dem Zeitpunkt
        // kurz vor dem Schreiben in @State, nachdem beide Ladevorgänge ihre Repository-Antwort bereits
        // erhalten haben) – die Reihenfolge dieser Prüfungen selbst ist irrelevant für das Ergebnis.
        #expect(!istAktuellAlt(), "Der ältere Durchlauf darf sein Ergebnis nicht mehr übernehmen.")
        #expect(istAktuellNeu())
    }

    @Test("Drei überlappende Durchläufe: nur der dritte ist aktuell, die ersten beiden nicht")
    func testDreiUeberlappendeDurchlaeufeNurLetzterAktuell() {
        let koordinator = Ladekoordinator()
        let (_, istAktuellErster) = koordinator.neuerDurchlauf()
        let (_, istAktuellZweiter) = koordinator.neuerDurchlauf()
        let (_, istAktuellDritter) = koordinator.neuerDurchlauf()

        #expect(!istAktuellErster())
        #expect(!istAktuellZweiter())
        #expect(istAktuellDritter())
    }

    @Test("Nach einem abgeschlossenen Durchlauf macht ein neuer Durchlauf sich selbst wieder aktuell")
    func testNeuerDurchlaufNachAbschlussIstWiederAktuell() {
        let koordinator = Ladekoordinator()
        let (_, istAktuellErster) = koordinator.neuerDurchlauf()
        #expect(istAktuellErster())

        let (_, istAktuellZweiter) = koordinator.neuerDurchlauf()
        #expect(!istAktuellErster(), "Nach dem zweiten Start ist der erste nicht mehr aktuell.")
        #expect(istAktuellZweiter())
    }
}
