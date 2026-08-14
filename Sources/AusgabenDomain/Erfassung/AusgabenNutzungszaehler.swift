import Foundation

/// Zählt, wie oft jede Kategorie in einer Menge von Ausgaben verwendet wurde – Grundlage der
/// Nutzungshäufigkeit für die Schnellkategorien (F-04, `Schnellkategorien`).
///
/// Bewusst eine eigenständige, reine Funktion statt Teil von `Schnellkategorien.auswahl(...)`: Der
/// Aufrufer entscheidet selbst, welche Ausgaben in die Zählung eingehen (typischerweise nur aktive,
/// nicht im Papierkorb befindliche Ausgaben über `AusgabeRepository.suchen(...)` mit der
/// Vorgabe-`AusgabenFilter`) – diese Auswahl ist keine Entscheidung, die eine reine Zählfunktion
/// treffen sollte.
public enum AusgabenNutzungszaehler {
    /// Liefert je Kategorie-ID die Anzahl der übergebenen Ausgaben, die auf sie verweisen.
    public static func zaehleKategorieNutzung(_ ausgaben: [Ausgabe]) -> [UUID: Int] {
        ausgaben.reduce(into: [:]) { zaehler, ausgabe in
            zaehler[ausgabe.kategorieID, default: 0] += 1
        }
    }
}
