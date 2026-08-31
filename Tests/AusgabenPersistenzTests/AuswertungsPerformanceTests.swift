import AusgabenDomain
import AusgabenPersistenz
import Foundation
import Testing

/// K14-Leistungsnachweis (P9-Akzeptanzmatrix Abschnitt 7) gegen den eingecheckten 25.000-Ausgaben-
/// Referenzbestand (`Fixtures/Referenzbestand/`).
///
/// **Messgrenze:** Jede Messung umfasst `AusgabeRepository.suchen(...)` einschließlich Mapping – beim
/// Auswertungsaggregat zusätzlich die anschließende `Auswertung`-Berechnung. Öffnen des Fixture-
/// `ModelContainer`s liegt **außerhalb** jeder Messung.
///
/// **Messmethode:** Ein ungestoppter Warm-up-Durchlauf (verworfen), danach fünf unabhängige,
/// gestoppte Durchläufe. Bewertet wird der **Median** – robust gegen einzelne, durch
/// Systemhintergrundaktivität verursachte Ausreißer.
@Suite("K14 – Ende-zu-Ende-Performance gegen den 25.000-Ausgaben-Referenzbestand")
struct AuswertungsPerformanceTests {
    private func fixtureSpeicher() throws -> SwiftDataSpeicher {
        try migrierterSpeicherFuerFixture(
            ressource: ReferenzbestandFixtureDaten.ressourcenname,
            unterverzeichnis: ReferenzbestandFixtureDaten.unterverzeichnis
        )
    }

    /// Führt `arbeit` einmal ungestoppt aus (Warm-up, Ergebnis verworfen), danach `wiederholungen`
    /// gestoppte, unabhängige Durchläufe. Liefert Median, Minimum und Maximum.
    private func gemesseneDauern(
        wiederholungen: Int = 5,
        _ arbeit: () async throws -> Void
    ) async throws -> (median: Duration, minimum: Duration, maximum: Duration) {
        try await arbeit()

        var dauern: [Duration] = []
        for _ in 0..<wiederholungen {
            let start = ContinuousClock.now
            try await arbeit()
            dauern.append(ContinuousClock.now - start)
        }
        dauern.sort()
        return (median: dauern[dauern.count / 2], minimum: dauern[0], maximum: dauern[dauern.count - 1])
    }

    private func protokolliere(_ name: String, median: Duration, minimum: Duration, maximum: Duration) {
        print("K14-Messung „\(name)“: Median \(median), Minimum \(minimum), Maximum \(maximum)")
    }

    @Test("Gefilterte Listenabfrage (ein Monat + eine Kategorie) liegt im Median unter 100 ms")
    func testGefilterteListenabfrage() async throws {
        let speicher = try fixtureSpeicher()
        let repo: any AusgabeRepository = speicher
        let bestand = try ReferenzbestandGenerator.erzeugen()
        let kategorieID = bestand.kategorien[5].metadaten.id
        let monat = try Kalenderzeitraum(
            start: Kalendertag(jahr: 2029, monat: 6, tag: 1),
            ende: Kalendertag(jahr: 2029, monat: 6, tag: 30)
        )
        let filter = AusgabenFilter(zeitraum: monat, kategorieID: kategorieID)

        let (median, minimum, maximum) = try await gemesseneDauern {
            _ = try await repo.suchen(filter, sortierung: .datumAbsteigend)
        }
        protokolliere("Gefilterte Listenabfrage", median: median, minimum: minimum, maximum: maximum)

        #expect(median < .milliseconds(100))
    }

    /// Realistischer Filterkontext (P9-Akzeptanzmatrix Entscheidung 6): „jüngste/größte Ausgaben“
    /// verwenden nie einen eigenständig konstruierten Filter, sondern denselben `AusgabenFilter` wie
    /// der Haupt-Fetch der Ansicht – der wiederum immer einen Zeitraum trägt (Entscheidung 4: Übersicht
    /// fest auf den aktuellen Monat; Auswertungen immer mit gewählter `Auswertungszeitraumart`).
    @Test("Limit-begrenzte Abfrage (jüngste 20 Ausgaben desselben Monats) liegt im Median unter 100 ms")
    func testLimitBegrenzteAbfrage() async throws {
        let speicher = try fixtureSpeicher()
        let repo: any AusgabeRepository = speicher
        let monat = try Kalenderzeitraum(
            start: Kalendertag(jahr: 2029, monat: 6, tag: 1),
            ende: Kalendertag(jahr: 2029, monat: 6, tag: 30)
        )
        let filter = AusgabenFilter(zeitraum: monat)

        let (median, minimum, maximum) = try await gemesseneDauern {
            _ = try await repo.suchen(filter, sortierung: .datumAbsteigend, limit: 20)
        }
        protokolliere("Limit-begrenzte Abfrage", median: median, minimum: minimum, maximum: maximum)

        #expect(median < .milliseconds(100))
    }

    @Test("Volles Auswertungsaggregat eines Kalenderjahres liegt im Median unter 250 ms")
    func testAuswertungsaggregat() async throws {
        let speicher = try fixtureSpeicher()
        let repo: any AusgabeRepository = speicher
        let jahr = try Kalenderzeitraum(
            start: Kalendertag(jahr: 2029, monat: 1, tag: 1),
            ende: Kalendertag(jahr: 2029, monat: 12, tag: 31)
        )
        let juni = try Kalenderzeitraum(
            start: Kalendertag(jahr: 2029, monat: 6, tag: 1),
            ende: Kalendertag(jahr: 2029, monat: 6, tag: 30)
        )
        let filter = AusgabenFilter(zeitraum: jahr)

        let (median, minimum, maximum) = try await gemesseneDauern {
            let ausgaben = try await repo.suchen(filter, sortierung: .datumAbsteigend)
            _ = Auswertung.gesamtsummeCent(ausgaben)
            _ = Auswertung.anzahl(ausgaben)
            _ = Auswertung.verteilungNachKategorie(ausgaben)
            _ = Auswertung.monatsverlauf(ausgaben: ausgaben, zeitraum: jahr)
            _ = Auswertung.tagesansicht(ausgaben: ausgaben.filter { juni.enthaelt($0.datum) }, monat: juni)
            _ = Auswertung.herkunftAufteilung(ausgaben)
        }
        protokolliere("Auswertungsaggregat (Kalenderjahr)", median: median, minimum: minimum, maximum: maximum)

        #expect(median < .milliseconds(250))
    }
}
