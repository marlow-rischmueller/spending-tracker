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
/// Überlappt dieser Aufruf mit einem bereits laufenden automatischen Auslöser mit älterem `heute`,
/// erzwingt `lauf.durchfuehren(heute:)` seit der gezielten Nachbesserung zu Opus-Review-Befund B-4
/// zuverlässig einen Nachlauf bis mindestens zu diesem `heute` (siehe
/// `WiederholungsErzeugungsLauf.durchfuehren(heute:)`), bevor er zurückkehrt – `neueAusgaben`
/// spiegelt also auch unter Überlappung tatsächlich die durch diese Änderung fällig gewordenen
/// Termine wider, nicht nur die eines zufällig bereits laufenden älteren Laufs.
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
