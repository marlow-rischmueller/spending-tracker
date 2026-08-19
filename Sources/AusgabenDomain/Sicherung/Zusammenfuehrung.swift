import Foundation

/// Zwei Fassungen derselben Entität (gleiche `id`), deren Vergleich einen echten Konflikt ergab
/// (ADR-009 §4.5/§4.6): gleiche Revision, unterschiedliche `geraeteID`, oder ein Datenfehler (gleiche
/// Revision und `geraeteID`, aber abweichender Inhalt).
public struct Konflikt<F: Aenderungsfassung>: Equatable, Sendable {
    public let lokal: F
    public let eingehend: F

    public init(lokal: F, eingehend: F) {
        self.lokal = lokal
        self.eingehend = eingehend
    }
}

/// Ergebnis eines Zusammenführungs-Vergleichs zweier Listen (ADR-009 §6: „liefert ein Ergebnis mit
/// drei Teilen: zu übernehmende Fassungen, unveränderte Fassungen und Konflikte").
public struct ZusammenfuehrungsErgebnis<F: Aenderungsfassung>: Equatable, Sendable {
    /// Nur in `eingehend` vorhanden – neue Entität.
    public let neu: [F]
    /// In beiden vorhanden, eingehend gewinnt (`Vorrang.eingehend`).
    public let aktualisiert: [F]
    /// In beiden vorhanden, lokal gewinnt (`Vorrang.lokal`) oder identische Änderung (`Vorrang.gleich`
    /// bei inhaltlich gleichen Fassungen).
    public let unveraendert: [F]
    public let konflikte: [Konflikt<F>]

    public init(neu: [F], aktualisiert: [F], unveraendert: [F], konflikte: [Konflikt<F>]) {
        self.neu = neu
        self.aktualisiert = aktualisiert
        self.unveraendert = unveraendert
        self.konflikte = konflikte
    }
}

/// Reine, generische Vergleichsfunktion über Listen von `Aenderungsfassung`, keyed nach `id`
/// (ADR-009 §6). Fünf Aufrufe (vier Stammdatentypen + `AusgabeFassung`) bilden zusammen den
/// vollständigen Merge-Vergleich eines Imports – kein generisches Transaktions- oder
/// Repository-Protokoll, nur reine Listenverarbeitung.
public enum Zusammenfuehrung {
    /// Vergleicht `lokal` gegen `eingehend` nach der ADR-009-§4.5-Tabelle (`vorrang(lokal:eingehend:)`).
    ///
    /// Nur `id`s, die in `eingehend` vorkommen, werden klassifiziert (neu/aktualisiert/unveraendert/
    /// konflikt) – lokale Datensätze, die vom Import nicht berührt werden, tauchen im Ergebnis nicht
    /// auf, weil sie am Vergleich gar nicht teilnehmen (ADR-007 §4.6: Die Wirkungsübersicht weist je
    /// Typ die Zählung neu/aktualisiert/unverändert **der Datei gegen den lokalen Bestand** aus).
    public static func zusammenfuehren<F: Aenderungsfassung>(lokal: [F], eingehend: [F]) -> ZusammenfuehrungsErgebnis<F>
    {
        // `uniquingKeysWith:` statt `uniqueKeysWithValues:` (Opus-Review-Befund B-1): `lokal` stammt
        // aus dem Aufrufer (typischerweise ein bereits gespeicherter Bestand); eine doppelte ID darf
        // hier höchstens zu einer beliebig gewählten Zuordnung führen, niemals zu einem Absturz.
        let lokalNachID = Dictionary(lokal.map { ($0.id, $0) }, uniquingKeysWith: { erste, _ in erste })

        var neu: [F] = []
        var aktualisiert: [F] = []
        var unveraendert: [F] = []
        var konflikte: [Konflikt<F>] = []

        for eingehendeFassung in eingehend {
            guard let lokaleFassung = lokalNachID[eingehendeFassung.id] else {
                neu.append(eingehendeFassung)
                continue
            }
            switch vorrang(lokal: lokaleFassung.aenderungskennung, eingehend: eingehendeFassung.aenderungskennung) {
            case .eingehend:
                aktualisiert.append(eingehendeFassung)
            case .lokal:
                unveraendert.append(lokaleFassung)
            case .gleich:
                // Gleiche Revision und geraeteID: identische Änderung – es sei denn, der Inhalt weicht
                // ab, dann liegt ein Datenfehler vor, der laut ADR-009 §4.5 (letzter Absatz) ebenfalls
                // als Konflikt behandelt wird, statt eine Fassung zu raten.
                if lokaleFassung == eingehendeFassung {
                    unveraendert.append(lokaleFassung)
                } else {
                    konflikte.append(Konflikt(lokal: lokaleFassung, eingehend: eingehendeFassung))
                }
            case .konflikt:
                konflikte.append(Konflikt(lokal: lokaleFassung, eingehend: eingehendeFassung))
            }
        }

        return ZusammenfuehrungsErgebnis(
            neu: neu, aktualisiert: aktualisiert, unveraendert: unveraendert, konflikte: konflikte)
    }
}
