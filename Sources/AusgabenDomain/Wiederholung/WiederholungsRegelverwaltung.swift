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
/// **Überlappung mit einem bereits laufenden automatischen Auslöser (Opus-Review-Befund B-4;
/// vollständig behoben in P8, siehe `docs/reviews/p8-akzeptanzmatrix.md` Abschnitt 3.4 Punkt 1 –
/// frühere Fassungen dieses Kommentars beschrieben hier noch eine offene Snapshot-Lücke):**
///
/// Beide Methoden lesen nach dem eigenen Schreibvorgang über
/// `lauf.generationNachSchreibenErmitteln()` eine Generationskennung und übergeben sie als
/// `mindestensGeneration` an `lauf.durchfuehren(heute:mindestensGeneration:)`. Das erzwingt in jedem
/// Fall – unabhängig von `heute` – einen Lauf, dessen Segment erst **nach** diesem eigenen
/// Schreibvorgang registriert wurde: Ein bereits laufendes oder bereits registriertes Segment, dessen
/// Lesevorgang vor diesem Schreibvorgang begonnen haben könnte, wird dafür nie wiederverwendet, selbst
/// wenn es `heute` bereits abdeckt. `neueAusgaben` spiegelt deshalb zuverlässig die durch diese
/// Änderung fällig gewordenen Termine wider, auch wenn zum Zeitpunkt des Commits bereits ein Lauf mit
/// identischem `heute` lief.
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
        // Erst NACH dem Schreibvorgang lesen (siehe Typdokumentation): garantiert, dass ein dafür
        // erzwungenes Segment die soeben angelegte Serie/Version sieht.
        let generation = await lauf.generationNachSchreibenErmitteln()
        let ergebnis = try await lauf.durchfuehren(heute: heute, mindestensGeneration: generation)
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
        // Erst NACH dem Schreibvorgang lesen (siehe Typdokumentation): garantiert, dass ein dafür
        // erzwungenes Segment die soeben geänderte Version sieht.
        let generation = await lauf.generationNachSchreibenErmitteln()
        let ergebnis = try await lauf.durchfuehren(heute: heute, mindestensGeneration: generation)
        let neueAusgaben = ergebnis.neueAusgabenJeSerie[serieID] ?? []
        return (geschlossen, neu, neueAusgaben)
    }
}
