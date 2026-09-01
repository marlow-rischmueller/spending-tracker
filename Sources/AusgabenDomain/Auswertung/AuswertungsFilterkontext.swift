import Foundation

/// Der gemeinsame Filterkontext einer einzelnen Ansicht (Übersicht, Ausgabenliste oder Auswertungen –
/// P9-Akzeptanzmatrix Entscheidung 3): bündelt alle Filterfelder außer dem Zeitraum zusammen mit der
/// gewählten `Auswertungszeitraumart`.
///
/// `aktuellerFilter(heute:)` und `vorperiodeFilter(heute:)` leiten **beide** aus demselben
/// gespeicherten Zustand ab – nie durch manuelles Kopieren einzelner Felder an zwei Stellen im
/// Aufrufercode. Das ist die strukturelle Umsetzung von K11/UC-09 („Kennzahlen, Listen, Diagramme und
/// Vergleichswerte einer Ansicht verwenden immer denselben Filterkontext“): Ein Bug, der Kennzahl und
/// Vergleichswert unterschiedliche Filter zuweist, ist damit nicht mehr an einer einzelnen Aufrufstelle
/// möglich, sondern müsste diesen gemeinsamen Typ selbst falsch implementieren.
public struct AuswertungsFilterkontext: Equatable, Hashable, Sendable {
    public var zeitraumArt: Auswertungszeitraumart
    public var kategorieID: UUID?
    public var unterkategorieID: UUID?
    public var haendlerID: UUID?
    public var zahlungsquelleID: UUID?
    public var herkunft: Herkunft?
    public var volltext: String?

    public init(
        zeitraumArt: Auswertungszeitraumart,
        kategorieID: UUID? = nil,
        unterkategorieID: UUID? = nil,
        haendlerID: UUID? = nil,
        zahlungsquelleID: UUID? = nil,
        herkunft: Herkunft? = nil,
        volltext: String? = nil
    ) {
        self.zeitraumArt = zeitraumArt
        self.kategorieID = kategorieID
        self.unterkategorieID = unterkategorieID
        self.haendlerID = haendlerID
        self.zahlungsquelleID = zahlungsquelleID
        self.herkunft = herkunft
        self.volltext = volltext
    }

    /// Der `AusgabenFilter` für den aktuell gewählten Zeitraum.
    public func aktuellerFilter(heute: Kalendertag) throws(AuswertungszeitraumFehler) -> AusgabenFilter {
        let aufgeloest = try Auswertungszeitraum(art: zeitraumArt, heute: heute)
        return filter(fuer: aufgeloest.zeitraum)
    }

    /// Der `AusgabenFilter` für den K11-Vergleichszeitraum (Vorperiode) – identisch zu
    /// `aktuellerFilter(heute:)` in jedem Feld außer dem Zeitraum.
    public func vorperiodeFilter(heute: Kalendertag) throws(AuswertungszeitraumFehler) -> AusgabenFilter {
        let aufgeloest = try Auswertungszeitraum(art: zeitraumArt, heute: heute)
        return filter(fuer: aufgeloest.vorperiode())
    }

    private func filter(fuer zeitraum: Kalenderzeitraum) -> AusgabenFilter {
        AusgabenFilter(
            zeitraum: zeitraum,
            kategorieID: kategorieID,
            unterkategorieID: unterkategorieID,
            haendlerID: haendlerID,
            zahlungsquelleID: zahlungsquelleID,
            herkunft: herkunft,
            volltext: volltext
        )
    }

    /// Setzt eine neue Hauptkategorie (oder `nil` für „alle Kategorien“) und hält dabei
    /// `unterkategorieID` strukturell konsistent (Entscheidung 15, Invariante 13): Eine bestehende
    /// Unterkategorie-Auswahl wird zurückgesetzt, sobald sie nicht in `gueltigeUnterkategorienIDs`
    /// enthalten ist – insbesondere immer bei `kategorieID == nil`, da eine Unterkategorie ohne
    /// gewählte Hauptkategorie im Drill-down-Modell nicht erreichbar ist. Gilt gleichermaßen für einen
    /// Kreisdiagramm-Drill-down (Entscheidung 7) und dessen Rücksprung – beide rufen diese Methode auf,
    /// statt die Felder unabhängig zu setzen.
    ///
    /// - Parameter gueltigeUnterkategorienIDs: Die IDs der Unterkategorien der neu gewählten
    ///   `kategorieID`, geliefert vom Aufrufer aus bereits geladenen Stammdaten. Dieser Typ bleibt
    ///   persistenzfrei und kennt keine `Unterkategorie`-Entität.
    public func mitKategorie(
        _ kategorieID: UUID?,
        gueltigeUnterkategorienIDs: Set<UUID>
    ) -> AuswertungsFilterkontext {
        var kopie = self
        kopie.kategorieID = kategorieID
        if kategorieID == nil {
            kopie.unterkategorieID = nil
        } else if let bestehende = unterkategorieID, !gueltigeUnterkategorienIDs.contains(bestehende) {
            kopie.unterkategorieID = nil
        }
        return kopie
    }

    /// Setzt eine neue Unterkategorie-Auswahl unterhalb der bereits gewählten Hauptkategorie
    /// (Opus-Review-Befund I-3, P9). Ersetzt eine direkte Feldzuweisung an `unterkategorieID` durch
    /// den Aufrufer (Invariante 13): Der Aufrufer wählt zwingend aus der zu `kategorieID` bereits
    /// geladenen Unterkategorienliste aus (siehe `AusgabenListeFilterleiste`), ein hier übergebener
    /// Wert gehört also strukturell bereits zur aktuellen Hauptkategorie – anders als bei
    /// `mitKategorie(...)` gibt es deshalb keine eigene, erneute Prüfung gegen eine Menge gültiger IDs.
    public func mitUnterkategorie(_ unterkategorieID: UUID?) -> AuswertungsFilterkontext {
        var kopie = self
        kopie.unterkategorieID = unterkategorieID
        return kopie
    }
}
