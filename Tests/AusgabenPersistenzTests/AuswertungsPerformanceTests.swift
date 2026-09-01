import AusgabenDomain
import AusgabenPersistenz
import AusgabenTestunterstuetzung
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

        // T-1 (Opus-Review-Befund, P9): erwartete Trefferzahl unabhängig von `suchen(...)` selbst per
        // reiner Swift-`filter` aus dem Referenzbestand vorausberechnet – nicht über das
        // SQL-`#Predicate` von `SwiftDataSpeicher`, gegen das gerade geprüft wird. Ein
        // Regressionsfehler im Zeitraum- oder Kategorie-Prädikat (z. B. 0 Treffer) lässt diesen Test
        // dadurch fehlschlagen, statt die Suite nur schneller und grün zu machen.
        let erwarteteTrefferzahl = bestand.ausgaben.filter {
            $0.kategorieID == kategorieID && monat.enthaelt($0.datum)
        }.count
        #expect(
            erwarteteTrefferzahl > 0,
            "Testaufbau: Der Referenzbestand muss für diese Kombination echte Treffer enthalten."
        )
        let tatsaechlicheTreffer = try await repo.suchen(filter, sortierung: .datumAbsteigend)
        #expect(tatsaechlicheTreffer.count == erwarteteTrefferzahl)

        let (median, minimum, maximum) = try await gemesseneDauern {
            _ = try await repo.suchen(filter, sortierung: .datumAbsteigend)
        }
        protokolliereMessung("Gefilterte Listenabfrage", median: median, minimum: minimum, maximum: maximum)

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
        let bestand = try ReferenzbestandGenerator.erzeugen()
        let monat = try Kalenderzeitraum(
            start: Kalendertag(jahr: 2029, monat: 6, tag: 1),
            ende: Kalendertag(jahr: 2029, monat: 6, tag: 30)
        )
        let filter = AusgabenFilter(zeitraum: monat)

        // T-1 (Opus-Review-Befund, P9): Die unbegrenzte Trefferzahl muss echt über 20 liegen, sonst
        // würde `limit: 20` unten nichts abschneiden und der Test bestünde auch bei einem kaputten
        // `limit`-Vertrag. Erwartete Trefferzahl wieder per reiner Swift-`filter`, unabhängig vom
        // geprüften Repository-Code.
        let gesamttrefferOhneLimit = bestand.ausgaben.filter { monat.enthaelt($0.datum) }.count
        #expect(
            gesamttrefferOhneLimit > 20,
            "Testaufbau: Der Monat muss mehr als 20 Treffer enthalten, sonst prüft `limit: 20` nichts."
        )
        let tatsaechlicheTreffer = try await repo.suchen(filter, sortierung: .datumAbsteigend, limit: 20)
        #expect(tatsaechlicheTreffer.count == 20)

        let (median, minimum, maximum) = try await gemesseneDauern {
            _ = try await repo.suchen(filter, sortierung: .datumAbsteigend, limit: 20)
        }
        protokolliereMessung("Limit-begrenzte Abfrage", median: median, minimum: minimum, maximum: maximum)

        #expect(median < .milliseconds(100))
    }

    @Test("Volles Auswertungsaggregat eines Kalenderjahres liegt im Median unter 250 ms")
    func testAuswertungsaggregat() async throws {
        let speicher = try fixtureSpeicher()
        let repo: any AusgabeRepository = speicher
        let bestand = try ReferenzbestandGenerator.erzeugen()
        let jahr = try Kalenderzeitraum(
            start: Kalendertag(jahr: 2029, monat: 1, tag: 1),
            ende: Kalendertag(jahr: 2029, monat: 12, tag: 31)
        )
        let juni = try Kalenderzeitraum(
            start: Kalendertag(jahr: 2029, monat: 6, tag: 1),
            ende: Kalendertag(jahr: 2029, monat: 6, tag: 30)
        )
        let filter = AusgabenFilter(zeitraum: jahr)

        // T-1 (Opus-Review-Befund, P9): erwartete Jahres-Trefferzahl unabhängig aus dem
        // Referenzbestand vorausberechnet, analog den beiden Tests oben.
        let erwarteteTrefferzahl = bestand.ausgaben.filter { jahr.enthaelt($0.datum) }.count
        #expect(erwarteteTrefferzahl > 0, "Testaufbau: Das Jahr muss echte Treffer im Referenzbestand enthalten.")
        let tatsaechlicheTreffer = try await repo.suchen(filter, sortierung: .datumAbsteigend)
        #expect(tatsaechlicheTreffer.count == erwarteteTrefferzahl)

        let (median, minimum, maximum) = try await gemesseneDauern {
            let ausgaben = try await repo.suchen(filter, sortierung: .datumAbsteigend)
            _ = Auswertung.gesamtsummeCent(ausgaben)
            _ = Auswertung.anzahl(ausgaben)
            _ = Auswertung.verteilungNachKategorie(ausgaben)
            _ = Auswertung.monatsverlauf(ausgaben: ausgaben, zeitraum: jahr)
            _ = Auswertung.tagesansicht(ausgaben: ausgaben.filter { juni.enthaelt($0.datum) }, monat: juni)
            _ = Auswertung.herkunftAufteilung(ausgaben)
        }
        protokolliereMessung("Auswertungsaggregat (Kalenderjahr)", median: median, minimum: minimum, maximum: maximum)

        #expect(median < .milliseconds(250))
    }
}
