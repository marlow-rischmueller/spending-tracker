import Foundation

/// Zählt, wie oft jede Kategorie bzw. jeder Händler in einer Menge von Ausgaben verwendet wurde –
/// Grundlage der Nutzungshäufigkeit für die Schnellkategorien (F-04, `Schnellkategorien`) und die
/// Händler-Schnellzugriffe (P9.1, `Schnellhaendler`).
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

    /// Liefert je Händler-ID die Anzahl der übergebenen Ausgaben, die auf ihn verweisen – Grundlage
    /// der Nutzungshäufigkeit für die Händler-Schnellzugriffe (P9.1, `Schnellhaendler`). Ausgaben ohne
    /// Händler (`haendlerID == nil`) zählen für keinen Händler.
    public static func zaehleHaendlerNutzung(_ ausgaben: [Ausgabe]) -> [UUID: Int] {
        ausgaben.reduce(into: [:]) { zaehler, ausgabe in
            guard let haendlerID = ausgabe.haendlerID else { return }
            zaehler[haendlerID, default: 0] += 1
        }
    }
}
