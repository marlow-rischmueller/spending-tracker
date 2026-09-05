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

    /// Stopp D (P9.1 Schritt 10, R-1), Schritt 11 K14-Gegenmaßnahme (Akzeptanzmatrix-Replan Abschnitt
    /// 7.4, Punkt 7): misst das Auswertungsaggregat jetzt **inklusive** Händlerverteilung – dem in S-9
    /// hinzugekommenen, zusätzlichen `haendler.alle(...)`-Fetch und der zusätzlichen
    /// `verteilungNachHaendler`/`topNMitRest`-Berechnung – und über den tatsächlich im Produkt
    /// verwendeten `ausgabenOhneReihenfolge(...)`-Pfad (`AuswertungenLadezustand.laden(...)`), nicht
    /// mehr über `suchen(...)`. Strikt zwei Phasen: Phase 1 (Korrektheit, über den echten
    /// Repository-Pfad, unabhängig aus dem Referenzbestand berechnete Erwartung, **mengenbasiert** statt
    /// reihenfolgebasiert – `ausgabenOhneReihenfolge(...)` sichert keine Reihenfolge zu) läuft vor der
    /// Messung; das `gemesseneDauern`-Closure enthält ausschließlich Produktarbeit, keine `#expect`-
    /// oder Protokollierungs-Aufrufe (Kurzplan Abschnitt 9.1). Keine sonstige Strukturänderung: die
    /// `tagesansicht`-Berechnung für Juni bleibt erhalten, obwohl das Produkt sie bei Jahreszeitraum
    /// nicht ausführt (dokumentierte Messgrenze N-2, `docs/testing/README.md`) – ein Entfernen wäre
    /// Testabschwächung, keine Gegenmaßnahme.
    @Test("Volles Auswertungsaggregat eines Kalenderjahres inklusive Händlerverteilung liegt im Median unter 250 ms")
    func testAuswertungsaggregat() async throws {
        let speicher = try fixtureSpeicher()
        let repo: any AusgabeRepository = speicher
        let haendlerRepo: any HaendlerRepository = speicher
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

        // T-1 (Opus-Review-Befund, P9), angepasst für den sortierungsfreien Pfad (Schritt 11):
        // erwartete Jahres-Trefferzahl **und** ID-Menge unabhängig aus dem Referenzbestand
        // vorausberechnet – keine Reihenfolgebehauptung, `ausgabenOhneReihenfolge(...)` sichert keine
        // zu.
        let erwarteteTreffer = bestand.ausgaben.filter { jahr.enthaelt($0.datum) }
        #expect(!erwarteteTreffer.isEmpty, "Testaufbau: Das Jahr muss echte Treffer im Referenzbestand enthalten.")
        let tatsaechlicheTreffer = try await repo.ausgabenOhneReihenfolge(filter)
        #expect(tatsaechlicheTreffer.count == erwarteteTreffer.count)
        #expect(Set(tatsaechlicheTreffer.map(\.metadaten.id)) == Set(erwarteteTreffer.map(\.metadaten.id)))

        // MARK: Phase 1 – Korrektheitsprüfung der Händlerverteilung, vor der Messung, über den echten,
        // tatsächlich im Produkt verwendeten Repository-Pfad (Kurzplan Abschnitt 9.1, Schritt 11
        // K14-Gegenmaßnahme).

        let jahresausgaben = try await repo.ausgabenOhneReihenfolge(filter)
        let haendlerVorab = try await haendlerRepo.alle(einschliesslichArchivierter: true)
        let haendlerVerteilungVorab = Auswertung.verteilungNachHaendler(jahresausgaben)
        let topNVorab = Auswertung.topNMitRest(haendlerVerteilungVorab, n: 8, summeCent: \.summeCent)

        // Unabhängige Erwartung direkt aus dem Referenzbestand, nicht aus dem geprüften Code selbst
        // (dasselbe Prinzip wie `erwarteteTreffer` oben).
        let erwarteteHaendlerSummenNachID: [UUID?: Int64] = Dictionary(
            grouping: bestand.ausgaben.filter { jahr.enthaelt($0.datum) }, by: \.haendlerID
        ).mapValues { $0.reduce(Int64(0)) { $0 + $1.betrag.cent } }

        for anteil in haendlerVerteilungVorab {
            #expect(anteil.summeCent == erwarteteHaendlerSummenNachID[anteil.haendlerID])
        }
        // „Ohne Händler" ausdrücklich geprüft, nicht nur implizit über die Summenschleife oben.
        #expect(
            erwarteteHaendlerSummenNachID[nil] != nil,
            "Testaufbau: Referenzbestand muss Ausgaben ohne Händler enthalten."
        )
        #expect(haendlerVerteilungVorab.contains { $0.haendlerID == nil })

        let summeAllerTopNPosten = topNVorab.reduce(Int64(0)) { summe, posten in
            switch posten {
            case .einzelposten(let anteil): return summe + anteil.summeCent
            case .weitere(let summeCent, _): return summe + summeCent
            }
        }
        #expect(summeAllerTopNPosten == Auswertung.gesamtsummeCent(jahresausgaben))
        #expect(haendlerVorab.count == bestand.haendler.count)

        // MARK: Phase 2 – Zeitmessung, ausschließlich Produktarbeit, über den tatsächlich im Produkt
        // verwendeten Pfad.

        let (median, minimum, maximum) = try await gemesseneDauern {
            let ausgaben = try await repo.ausgabenOhneReihenfolge(filter)
            _ = Auswertung.gesamtsummeCent(ausgaben)
            _ = Auswertung.anzahl(ausgaben)
            _ = Auswertung.verteilungNachKategorie(ausgaben)
            _ = Auswertung.monatsverlauf(ausgaben: ausgaben, zeitraum: jahr)
            _ = Auswertung.tagesansicht(ausgaben: ausgaben.filter { juni.enthaelt($0.datum) }, monat: juni)
            _ = Auswertung.herkunftAufteilung(ausgaben)
            _ = try await haendlerRepo.alle(einschliesslichArchivierter: true)
            let haendlerVerteilung = Auswertung.verteilungNachHaendler(ausgaben)
            _ = Auswertung.topNMitRest(haendlerVerteilung, n: 8, summeCent: \.summeCent)
        }
        protokolliereMessung(
            "Auswertungsaggregat (Kalenderjahr, inkl. Händlerverteilung)",
            median: median, minimum: minimum, maximum: maximum
        )

        #expect(median < .milliseconds(250))
    }

    /// T-35 (P9.1 Schritt 10): `HaendlerRepository.alle(einschliesslichArchivierter: true)` bleibt bei
    /// 300 Händlern mit vollständigen Logo-Deskriptoren unter 20 ms. „Keine Bilddateien geladen" ist
    /// hier strukturell belegt, nicht nur gemessen: Es existiert keine echte Logodatei auf der Platte
    /// (nur der Deskriptor in der Datenbank), und `HaendlerRepository.alle(...)` nimmt laut Protokoll
    /// gar keinen `HaendlerLogoSpeicher` entgegen – ein Bildzugriff ist an dieser Stelle
    /// kompilatorisch unmöglich, nicht nur unwahrscheinlich.
    @Test(
        "HaendlerRepository.alle(einschliesslichArchivierter: true) mit 300 Logo-Deskriptoren liegt im Median unter 20 ms"
    )
    func testHaendlerAlleMitLogodeskriptorenPerformance() async throws {
        let speicher = try neuerSpeicher()
        let repo: any HaendlerRepository = speicher
        let tag = try Kalendertag(jahr: 2026, monat: 8, tag: 13)

        // MARK: Phase 1 – Aufbau und Korrektheitsprüfung, vor der Messung, über den echten
        // Repository-Pfad.

        var erwarteterLogoNachIndex: [Int: HaendlerLogo] = [:]
        for index in 0..<300 {
            let logo = HaendlerLogo(
                format: "jpeg", kantenlaenge: 512, byteGroesse: 45_000,
                pruefsumme: String(format: "%064x", index)
            )
            erwarteterLogoNachIndex[index] = logo
            _ = try await repo.speichern(
                Haendler(metadaten: try testMetadaten(tag: tag), anzeigename: "Händler \(index)", logo: logo),
                heute: tag
            )
        }

        let alleVorab = try await repo.alle(einschliesslichArchivierter: true)
        #expect(alleVorab.count == 300)
        // Mindestens ein gelesener Deskriptor wird vollständig, unverändert geprüft – nicht nur die
        // Anzahl.
        let stichprobe = try #require(alleVorab.first { $0.anzeigename == "Händler 0" })
        #expect(stichprobe.logo == erwarteterLogoNachIndex[0])

        // MARK: Phase 2 – Zeitmessung, ausschließlich Produktarbeit.

        let (median, minimum, maximum) = try await gemesseneDauern {
            _ = try await repo.alle(einschliesslichArchivierter: true)
        }
        protokolliereMessung(
            "HaendlerRepository.alle (300, mit Logo-Deskriptoren)",
            median: median, minimum: minimum, maximum: maximum
        )

        #expect(median < .milliseconds(20))
    }
}
