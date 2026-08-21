import Foundation

/// Domänen-Komposition ohne SwiftData-Bezug; setzt den „nach Regeländerung"-Auslöser aus ADR-005 §4.5
/// bereits ohne jede P8-Oberfläche testbar um (Entscheidung 10 der P7-Akzeptanzmatrix).
///
/// Beide Methoden führen nach der jeweiligen Änderung denselben vollständigen Lauf aus wie jeder
/// andere Auslöser (Entscheidung 11) – über dieselbe geteilte `lauf`-Instanz, also gegen dieselbe
/// Laufsperre serialisiert wie App-Start/Vordergrund/Datumswechsel. Beide filtern
/// `ergebnis.neueAusgabenJeSerie[serie.metadaten.id] ?? []` aus dem vollständigen Laufergebnis, statt
/// eine eigene, engere Erzeugung nur für die betroffene Serie anzustoßen.
///
/// **Überlappung mit einem bereits laufenden automatischen Auslöser – zwei fachlich verschiedene
/// Fälle (Opus-Review-Befund B-4, gezielte Nachbesserung Runde 3; Details in
/// `docs/reviews/p7-akzeptanzmatrix.md` §8):**
///
/// - Läuft der andere Auslöser mit einem **älteren** `heute` als dieser Aufruf (z. B. ein
///   Vordergrund-Auslöser kurz vor Mitternacht, während dieser Aufruf bereits den neuen Tag trägt),
///   erzwingt `lauf.durchfuehren(heute:)` zuverlässig einen Nachlauf bis mindestens zu diesem
///   `heute` (siehe `WiederholungsErzeugungsLauf.durchfuehren(heute:)`), bevor er zurückkehrt –
///   `neueAusgaben` spiegelt dann tatsächlich die durch diese Änderung fällig gewordenen Termine
///   wider, nicht nur die eines älteren Laufs.
/// - Läuft der andere Auslöser dagegen mit **demselben** `heute` (der Regelfall, da beide `heute`
///   taggenau aus derselben `Uhr` beziehen) und hat sein Laufkörper zu diesem Zeitpunkt bereits
///   vollständig gelesen, bevor die soeben von `anlage`/`aenderung` committete Serie/Version
///   sichtbar wurde, bleibt dieser Aufruf am unveränderten Anhäng-Pfad hängen und `neueAusgaben`
///   kann leer bleiben, obwohl durch die Änderung Termine fällig wurden – **bewusst noch offen,
///   kein Datenverlust:** Die Erzeugung selbst unterbleibt nicht, sie wird lediglich beim nächsten
///   Auslöser idempotent nachgeholt; nur der unmittelbare Rückgabewert dieses einen Aufrufs kann die
///   neue Serie fälschlich nicht ausweisen.
public struct WiederholungsRegelverwaltung: Sendable {
    public let anlage: any WiederholungsRegelAnlage
    public let aenderung: any WiederholungsRegelAenderung
    public let lauf: WiederholungsErzeugungsLauf

    public init(
        anlage: any WiederholungsRegelAnlage, aenderung: any WiederholungsRegelAenderung,
        lauf: WiederholungsErzeugungsLauf
    ) {
        self.anlage = anlage
        self.aenderung = aenderung
        self.lauf = lauf
    }

    @discardableResult
    public func serieAnlegen(
        name: String?,
        startdatum: Kalendertag,
        intervall: Wiederholungsintervall,
        anker: Terminanker?,
        vorlage: WiederholungsVorlage,
        nacherzeugungsWahl: NacherzeugungsWahl?,
        heute: Kalendertag
    ) async throws -> (serie: WiederholungsSerie, version: WiederholungsRegelVersion, neueAusgaben: [Ausgabe]) {
        let (serie, version) = try await anlage.anlegen(
            name: name,
            startdatum: startdatum,
            intervall: intervall,
            anker: anker,
            vorlage: vorlage,
            nacherzeugungsWahl: nacherzeugungsWahl,
            heute: heute
        )
        let ergebnis = try await lauf.durchfuehren(heute: heute)
        let neueAusgaben = ergebnis.neueAusgabenJeSerie[serie.metadaten.id] ?? []
        return (serie, version, neueAusgaben)
    }

    @discardableResult
    public func regelAendern(
        serieID: UUID,
        stichtag: Kalendertag,
        neueVorlage: WiederholungsVorlage,
        neuerZeitplan: (intervall: Wiederholungsintervall, anker: Terminanker?)?,
        heute: Kalendertag
    ) async throws -> (geschlossen: WiederholungsRegelVersion, neu: WiederholungsRegelVersion, neueAusgaben: [Ausgabe])
    {
        let (geschlossen, neu) = try await aenderung.aendern(
            serieID: serieID,
            stichtag: stichtag,
            neueVorlage: neueVorlage,
            neuerZeitplan: neuerZeitplan,
            heute: heute
        )
        let ergebnis = try await lauf.durchfuehren(heute: heute)
        let neueAusgaben = ergebnis.neueAusgabenJeSerie[serieID] ?? []
        return (geschlossen, neu, neueAusgaben)
    }
}
