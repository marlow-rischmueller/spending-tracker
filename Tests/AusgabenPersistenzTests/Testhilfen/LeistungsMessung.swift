import Foundation

/// Gemeinsame Messmethode für Leistungstests gegen den 25.000-Ausgaben-Referenzbestand
/// (P9-Akzeptanzmatrix Abschnitt 7): ein ungestoppter Warm-up-Durchlauf (Ergebnis verworfen), danach
/// mindestens fünf unabhängige, gestoppte Durchläufe. Bewertet wird der Median – robust gegen
/// einzelne, durch Systemhintergrundaktivität verursachte Ausreißer. Extrahiert aus
/// `AuswertungsPerformanceTests`, damit die N-1-Existenzpruefungsmessung (P9-Nachbesserung Runde 2)
/// dieselbe Methodik verwendet, ohne sie zu duplizieren.
func gemesseneDauern(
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

func protokolliereMessung(_ name: String, median: Duration, minimum: Duration, maximum: Duration) {
    print("Leistungsmessung „\(name)“: Median \(median), Minimum \(minimum), Maximum \(maximum)")
}
