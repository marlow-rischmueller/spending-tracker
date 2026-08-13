import Foundation

/// Ein Zeitraum zwischen zwei Kalendertagen, beide Grenzen eingeschlossen.
///
/// Bewusst ein einfacher, allgemeiner Baustein ohne Bezug zu einer bestimmten Auswertungsart –
/// diese Bedeutung trägt `Auswertungszeitraumart`/`Auswertungszeitraum`, die auf diesem Typ aufbauen.
public struct Kalenderzeitraum: Equatable, Hashable, Sendable, Codable {
    /// Erster eingeschlossener Tag.
    public let start: Kalendertag
    /// Letzter eingeschlossener Tag.
    public let ende: Kalendertag

    /// Erzeugt einen Zeitraum. `ende` muss auf oder nach `start` liegen.
    public init(start: Kalendertag, ende: Kalendertag) throws(KalenderzeitraumFehler) {
        guard start <= ende else {
            throw KalenderzeitraumFehler.endeVorStart
        }
        self.start = start
        self.ende = ende
    }

    /// Interner, nicht validierender Initialisierer für Zeiträume, deren `start <= ende` bereits
    /// durch die aufrufende Berechnung feststeht (z. B. Monats- oder Jahresgrenzen). Vermeidet
    /// doppelte Validierung und Force-Unwraps in `Auswertungszeitraum`.
    init(geprueft start: Kalendertag, _ ende: Kalendertag) {
        self.start = start
        self.ende = ende
    }

    /// Ob der gegebene Tag innerhalb des Zeitraums liegt (Grenzen eingeschlossen).
    public func enthaelt(_ tag: Kalendertag) -> Bool {
        start <= tag && tag <= ende
    }

    /// Anzahl der Tage im Zeitraum, beide Grenzen mitgezählt (ein einzelner Tag hat also Länge 1).
    public func tageAnzahl() -> Int {
        start.differenzInTagen(zu: ende) + 1
    }
}

/// Fehler rund um die Erzeugung von `Kalenderzeitraum`.
public enum KalenderzeitraumFehler: Error, Equatable, Sendable {
    case endeVorStart
}

extension KalenderzeitraumFehler: LocalizedError {
    public var errorDescription: String? {
        switch self {
        case .endeVorStart:
            return "Das Enddatum darf nicht vor dem Startdatum liegen."
        }
    }
}
