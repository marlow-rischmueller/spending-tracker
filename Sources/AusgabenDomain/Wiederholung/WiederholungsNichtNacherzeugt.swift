import Foundation

/// Ermittelt die Termine, die eine Serie **vor** `serie.erzeugungAb` fällig gehabt hätte, aber wegen
/// einer „nur ab heute erzeugen"-Entscheidung (F-16) nie erzeugt werden (ADR-005 §4.2, P8-Akzeptanzmatrix
/// Entscheidung 14): „Termine davor werden nie erzeugt und in der Regelansicht als „nicht nacherzeugt"
/// ausgewiesen."
///
/// P7 materialisiert diese Termine bewusst nicht (ADR-005 §5 „Zu 4.2": tausende Datensätze bei einer
/// alten täglichen Regel) – es existiert dafür keine Persistenz. Diese Funktion ist ein dünner Aufrufer
/// ohne eigene Terminlogik (analog `WiederholungsVorschau`): Sie ruft dieselbe
/// `WiederholungsFaelligkeitsberechnung.faelligeTermine(...)` mit einer synthetischen Kopie der Serie
/// auf, deren `erzeugungAb` auf `wirksamAb` der frühesten Version gesetzt ist, und begrenzt `bis` auf
/// `serie.erzeugungAb.plus(tage: -1)` – identische Kalenderarithmetik wie die reale Erzeugung, nur mit
/// vertauschter unterer/oberer Grenze.
public enum WiederholungsNichtNacherzeugt {
    /// `versionen` muss wie bei `WiederholungsFaelligkeitsberechnung` lückenlos, überlappungsfrei und
    /// nach `wirksamAb` aufsteigend sortiert sein. Liefert eine leere Liste, wenn `versionen` leer ist
    /// oder die früheste Version nicht vor `serie.erzeugungAb` beginnt (F-16 „nur ab heute" nicht
    /// gewählt bzw. „vergangene Termine nacherzeugen" gewählt, P8-Akzeptanzmatrix Invariante 12).
    public static func ermitteln(
        serie: WiederholungsSerie,
        versionen: [WiederholungsRegelVersion],
        pausen: [Wiederholungspause]
    ) -> [Kalendertag] {
        guard let fruehesteVersion = versionen.first, fruehesteVersion.wirksamAb < serie.erzeugungAb else {
            return []
        }
        let syntheticSerie = WiederholungsSerie(
            metadaten: serie.metadaten,
            name: serie.name,
            erzeugungAb: fruehesteVersion.wirksamAb,
            beendetAm: serie.beendetAm
        )
        return WiederholungsFaelligkeitsberechnung.faelligeTermine(
            serie: syntheticSerie,
            versionen: versionen,
            pausen: pausen,
            bereitsVorhanden: [],
            bis: serie.erzeugungAb.plus(tage: -1)
        )
        .map(\.datum)
    }
}
