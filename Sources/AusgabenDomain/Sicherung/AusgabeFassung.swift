import Foundation

/// Summentyp über die beiden möglichen Fassungen, die eine `Ausgabe`-Identität beim Merge-Import
/// annehmen kann (ADR-009 §4.7/§4.8, P6): entweder eine noch vorhandene `Ausgabe` (aktiv oder im
/// Papierkorb) oder ein `Grabstein` nach endgültiger Löschung.
///
/// Eigener Fall statt getrennter Vergleichsläufe für „Ausgaben" und „Grabsteine": Ein Grabstein
/// ersetzt bei einer endgültigen Löschung dieselbe UUID, unter der zuvor eine `Ausgabe` stand – beide
/// müssen deshalb im **selben** `Zusammenfuehrung.zusammenfuehren(...)`-Aufruf gegeneinander antreten
/// können (z. B. eine eingehende Wiederherstellung mit höherer Revision gegen einen lokalen
/// Grabstein, ADR-009 §4.8), sonst würde ein Grabstein nie mit der `Ausgabe` verglichen, die er
/// ersetzt.
public enum AusgabeFassung: Sendable, Equatable {
    case ausgabe(Ausgabe)
    case grabstein(Grabstein)
}

extension AusgabeFassung: Aenderungsfassung {
    public var id: UUID {
        switch self {
        case .ausgabe(let ausgabe): return ausgabe.metadaten.id
        case .grabstein(let grabstein): return grabstein.id
        }
    }

    public var aenderungskennung: Aenderungskennung {
        switch self {
        case .ausgabe(let ausgabe): return ausgabe.metadaten.aenderungskennung
        case .grabstein(let grabstein): return grabstein.aenderungskennung
        }
    }
}
