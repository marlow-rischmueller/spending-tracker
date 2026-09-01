import AusgabenDomain
import AusgabenPersistenz
import AusgabenTestunterstuetzung
import Foundation
import Testing

/// Leistungsnachweis für `AusgabeRepository.gibtEsAktiveAusgabe()` gegen den eingecheckten
/// 25.000-Ausgaben-Referenzbestand (Opus-Review-Befund N-1, P9-Nachbesserung Runde 2).
///
/// **Kein** Bestandteil der drei K14-Pflichtmessungen aus P9-Akzeptanzmatrix Abschnitt 7 (die bleiben
/// unverändert bei genau drei) – eigener, eng gefasster Leistungsnachweis für die in
/// Akzeptanzmatrix-Invariante 1 dokumentierte Ausnahme (reine, filterunabhängige Existenzfrage des
/// Leerzustands). Zielwert < 100 ms, dieselbe Messmethode wie `AuswertungsPerformanceTests`
/// (Warm-up + fünf gestoppte Durchläufe, Median).
///
/// Ersetzt den vor dieser Nachbesserung in `AusgabenListeAnsicht.laden()` verwendeten Aufruf
/// `suchen(AusgabenFilter(), sortierung: .datumAbsteigend, limit: 1)`, der auf demselben Fixture-Store
/// einen Median von ~790 ms maß (voller Tabellen-Fetch + volle Sortierung vor der nachträglichen
/// `limit`-Kürzung in Swift) – siehe `docs/reviews/p9-review.md`, Abschnitt „Runde 2 – gezielte
/// Opus-Nachprüfung“.
@Suite("N-1 – Existenzprüfung gegen den 25.000-Ausgaben-Referenzbestand")
struct AusgabenListeExistenzpruefungPerformanceTests {
    private func fixtureSpeicher() throws -> SwiftDataSpeicher {
        try migrierterSpeicherFuerFixture(
            ressource: ReferenzbestandFixtureDaten.ressourcenname,
            unterverzeichnis: ReferenzbestandFixtureDaten.unterverzeichnis
        )
    }

    @Test("gibtEsAktiveAusgabe() liegt im Median unter 100 ms – auch auf dem vollen 25.000er-Bestand")
    func testGibtEsAktiveAusgabePerformance() async throws {
        let speicher = try fixtureSpeicher()
        let repo: any AusgabeRepository = speicher

        // Treffer-/Semantikzusicherung, damit dieser Leistungstest nicht vakuös bestehen kann: Der
        // Referenzbestand enthält nachweislich aktive Ausgaben, das Ergebnis muss also `true` sein –
        // ein Regressionsfehler, der `gibtEsAktiveAusgabe()` z. B. immer `false` liefern ließe (etwa
        // ein vertauschtes `geloeschtAm == nil`/`!= nil` im `#Predicate`), würde diesen Test dadurch
        // zum Scheitern bringen statt ihn nur schneller zu machen.
        let bestand = try ReferenzbestandGenerator.erzeugen()
        #expect(
            bestand.ausgaben.contains { $0.geloeschtAm == nil },
            "Testaufbau: Der Referenzbestand muss aktive (nicht gelöschte) Ausgaben enthalten."
        )
        let tatsaechlichesErgebnis = try await repo.gibtEsAktiveAusgabe()
        #expect(tatsaechlichesErgebnis == true)

        let (median, minimum, maximum) = try await gemesseneDauern {
            _ = try await repo.gibtEsAktiveAusgabe()
        }
        protokolliereMessung("gibtEsAktiveAusgabe()", median: median, minimum: minimum, maximum: maximum)

        #expect(median < .milliseconds(100))
    }
}
