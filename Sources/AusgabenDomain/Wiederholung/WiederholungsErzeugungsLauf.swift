import Foundation

/// Die alleinige, app-weite Laufsperre aus ADR-005 §4.5/K9 (Entscheidung 8 der P7-Akzeptanzmatrix).
/// Genau eine Instanz je Prozess wird sowohl von der schmalen App-Integration als auch von
/// `WiederholungsRegelverwaltung` verwendet – ansonsten wäre die Serialisierung wirkungslos.
///
/// **Bloße Aktor-Isolation genügt hier NICHT:** Ein Actor ist an jedem `await` innerhalb einer
/// isolierten Methode reentrant. Ein direktes `try await erzeugung.vollstaendigenLaufDurchfuehren
/// (heute:)` als Methodenrumpf würde einem zweiten, gleichzeitigen Aufruf erlauben, genau während
/// dieser Unterbrechung ebenfalls einzutreten und einen eigenständigen zweiten Lauf zu starten –
/// exakt die Duplizierung, die ADR-005 §4.5/K9 ausschließt. `laufenderTask` macht die Sperre
/// stattdessen explizit.
///
/// **Ein Aufrufer mit einem späteren `heute` als der aktuell laufende Lauf hängt sich nicht bloß an
/// dessen Ergebnis an, sondern erzwingt zuverlässig einen Nachlauf bis zu seinem eigenen Datum**
/// (gezielte P7-Nachbesserung zu Opus-Review-Befund B-4 – bewusst noch in P7 behoben, nicht als
/// P8-Restpunkt zurückgestellt): Trifft während eines laufenden Aufrufs mit `heute = A` ein weiterer
/// Aufrufer mit `heute = B > A` ein, merkt er `B` als `ausstehendesHeute` vor und wartet den
/// laufenden Lauf ab – er ignoriert dessen Ergebnis/Fehler bewusst, denn er braucht eine eigene,
/// mindestens bis `B` reichende Erzeugung, keine bloße Bestätigung des älteren Laufs. Sobald der
/// laufende Lauf fertig ist, startet (oder teilt sich) er den nächsten Lauf mit `heute =
/// max(B, alle inzwischen weiteren vorgemerkten späteren Termine)` und kehrt erst zurück, sobald
/// dieser Nachlauf abgeschlossen ist. Aufrufer mit `heute <= A` teilen sich weiterhin unverändert die
/// laufende Task, ohne einen zusätzlichen Lauf auszulösen. Zu jedem Zeitpunkt läuft trotzdem höchstens
/// eine tatsächliche Ausführung von `vollstaendigenLaufDurchfuehren(...)` (Invariante 15 bleibt
/// gewahrt) – der Nachlauf startet erst, nachdem der vorherige Lauf vollständig beendet ist, nie
/// parallel zu ihm.
public actor WiederholungsErzeugungsLauf {
    private let erzeugung: any WiederholungsErzeugung
    private var laufenderTask: Task<WiederholungsErzeugungsErgebnis, Error>?
    /// Das `heute`, bis zu dem der aktuell laufende `laufenderTask` tatsächlich erzeugt – zusammen mit
    /// `laufenderTask` gesetzt und zurückgesetzt.
    private var laufendesHeute: Kalendertag?
    /// Das späteste `heute`, das während eines laufenden Laufs zusätzlich angefordert wurde und nach
    /// dessen Abschluss noch einen Nachlauf bis zu diesem Datum benötigt. `nil`, solange kein
    /// Nachlauf aussteht.
    private var ausstehendesHeute: Kalendertag?

    public init(erzeugung: any WiederholungsErzeugung) {
        self.erzeugung = erzeugung
    }

    /// Siehe Typdokumentation für die vollständige Sperrsemantik einschließlich des zuverlässigen
    /// Nachlaufs bei einem späteren `heute`.
    ///
    /// Die Schleife ersetzt eine Rekursion, damit ein länger anhaltendes Anhäng-/Nachlauf-Geschehen
    /// nicht den Aufrufstapel wachsen lässt. Jede Runde trifft dieselbe, ohne Suspendierungspunkt
    /// synchron ausgeführte Entscheidung wie zuvor bei einer alleinstehenden Prüfung: entweder direkt
    /// an eine ausreichend aktuelle laufende Task anhängen, oder – ohne dazwischenliegenden
    /// Suspendierungspunkt – eine neue Task registrieren, sobald keine mehr läuft.
    public func durchfuehren(heute: Kalendertag) async throws -> WiederholungsErzeugungsErgebnis {
        while true {
            if let laufenderTask, let laufendesHeute {
                if heute <= laufendesHeute {
                    return try await laufenderTask.value
                }
                // Später als das, was der aktuell laufende Lauf abdeckt: als Nachlaufziel vormerken
                // (das jeweils späteste angeforderte Datum gewinnt, falls mehrere Aufrufer
                // zwischenzeitlich mit unterschiedlichem `heute` eintreffen) und den laufenden Lauf
                // abwarten. Absichtlich `try?`: Sein Ergebnis/Fehler ist für diesen Aufrufer
                // irrelevant, er benötigt einen eigenen, mindestens bis `heute` reichenden Lauf.
                ausstehendesHeute = max(ausstehendesHeute ?? heute, heute)
                _ = try? await laufenderTask.value
                // Ein `await` auf eine bereits abgeschlossene Task kann ohne echte Suspendierung
                // zurückkehren (Implementierungsdetail der Swift-Concurrency-Runtime) – ohne dieses
                // explizite `yield()` könnte ein wartender Aufrufer hier in einer engen Schleife
                // verharren, bevor der ursprüngliche Aufrufer je Gelegenheit bekommt, seinerseits fertig
                // zu werden und `laufenderTask`/`laufendesHeute` zurückzusetzen (empirisch als
                // Lebendigkeitsproblem beobachtet, siehe zugehöriger Test).
                //
                // Bekannte, nicht blockierende Einschränkung (Opus-Review, Runde 3, P7-Akzeptanzmatrix
                // §8): Der Fortschritt dieser Schleife stützt sich damit auf übliches, aber sprachlich
                // nicht zugesichertes Executor-Verhalten (eingereihte Fortsetzungen werden faktisch,
                // nicht garantiert fair bedient), statt auf eine strukturelle Garantie. Robustere
                // P8-Folgearbeit: eine Task-Verkettung, bei der der Vorgänger-`await` in den Rumpf der
                // neu erzeugten Task selbst wandert (Registrierung bliebe synchron, keine Schleife
                // nötig), oder ein Continuation-Handoff wie in `AufrufProtokoll`/`Freigabetor`
                // (`WiederholungsErzeugungsLaufTests.swift`) vorgemacht.
                await Task.yield()
                continue
            }

            // Kein Lauf aktiv: bedient das späteste aus dem eigenen `heute` und einem zwischenzeitlich
            // vorgemerkten Nachlaufziel gemeinsam mit einem einzigen neuen Lauf. Prüfung
            // (`laufenderTask`) und Registrierung liegen wie dokumentiert ohne dazwischenliegenden
            // Suspendierungspunkt in derselben synchronen Aktor-Ausführung.
            let zielHeute = max(heute, ausstehendesHeute ?? heute)
            ausstehendesHeute = nil
            laufendesHeute = zielHeute
            let neuerTask = Task {
                try await erzeugung.vollstaendigenLaufDurchfuehren(heute: zielHeute)
            }
            laufenderTask = neuerTask
            defer {
                laufenderTask = nil
                laufendesHeute = nil
            }
            return try await neuerTask.value
        }
    }
}
