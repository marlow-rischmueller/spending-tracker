import Foundation

/// Vorschau künftiger, noch nicht erzeugter Termine einer Serie (F-12).
///
/// Ein dünner Aufrufer ohne eigene Terminlogik: Dieselbe `WiederholungsFaelligkeitsberechnung` deckt
/// sowohl die reale Erzeugung (`bis = heute`) als auch die Vorschau (`bis = horizont`, Ergebnis
/// nachträglich auf `datum > heute` gefiltert) ab.
public enum WiederholungsVorschau {
    /// Liefert ausschließlich Termine `> heute` bis einschließlich `horizont`. Ein bereits explizit
    /// übersprungener künftiger Termin erscheint nicht in der Vorschau, weil er in `bereitsVorhanden`
    /// enthalten ist (dieser Parameter zählt „gleich welchen Status", siehe
    /// `WiederholungsFaelligkeitsberechnung`).
    public static func kommendeTermine(
        serie: WiederholungsSerie,
        versionen: [WiederholungsRegelVersion],
        pausen: [Wiederholungspause],
        bereitsVorhanden: Set<Kalendertag>,
        heute: Kalendertag,
        horizont: Kalendertag
    ) -> [WiederholungsFaelligkeitsberechnung.FaelligerTermin] {
        WiederholungsFaelligkeitsberechnung.faelligeTermine(
            serie: serie,
            versionen: versionen,
            pausen: pausen,
            bereitsVorhanden: bereitsVorhanden,
            bis: horizont
        )
        .filter { $0.datum > heute }
    }
}
