import Foundation

/// Reine Prüfung, dass ein gegebener Bestand referentiell vollständig ist (Invariante 11, P6).
///
/// Das Schema selbst trägt keine harte Fremdschlüssel-Zusicherung (ADR-004 §4) – diese Prüfung ist
/// bewusst Aufgabe der Import-Orchestrierung, nicht der Datenbank. Wird sowohl auf den reinen
/// Dateiinhalt (Modus „vollständig wiederherstellen") als auch auf den finalen, nach allen
/// Konfliktentscheidungen zusammengeführten Bestand (Modus „zusammenführen") angewendet.
public enum ReferentielleValidierung {
    /// Prüft je Ausgabe, dass `kategorieID` sowie die optionalen `unterkategorieID`/`haendlerID`/
    /// `zahlungsquelleID` auf tatsächlich vorhandene Datensätze desselben geprüften Bestands zeigen,
    /// und – falls `unterkategorieID` gesetzt ist – dass deren `elternKategorieID` exakt der
    /// `kategorieID` derselben Ausgabe entspricht. Prüft unabhängig davon zusätzlich für **jede**
    /// Unterkategorie im Bestand, dass ihre `elternKategorieID` auf eine vorhandene Kategorie zeigt.
    ///
    /// Seit P9.1 (E-1) prüft sie ebenso für **jeden** Händler im Bestand, dass eine gesetzte
    /// `standardKategorieID` auf eine vorhandene Kategorie zeigt. `nil` ist dabei ausdrücklich zulässig
    /// – ein Händler ohne Standardkategorie ist fachlich gültig, er ist lediglich kein
    /// Schnellzugriffs-Kandidat (I-2). Diese Prüfung gehört hierher und nicht in eine Wiederverwendung
    /// von `HaendlerRepository.speichern(...)`: `ImportSchreiber` schreibt die Händlerzeilen in beiden
    /// Modi bewusst direkt über `schreibeFachfelder(_:_:)` und durchläuft die Repository-Validierung
    /// nicht. Ohne die Prüfung an dieser Stelle wäre der Import der einzige Eingang, über den eine
    /// hängende Standardkategorie überhaupt in den Bestand gelangen kann.
    ///
    /// Sammelt je Fehlerkategorie **alle** Treffer, statt beim ersten abzubrechen (Pflicht-Test:
    /// „mehrere gleichzeitige Hänger werden vollständig aufgelistet, nicht nur der erste").
    public static func pruefen(
        kategorien: [Kategorie],
        unterkategorien: [Unterkategorie],
        haendler: [Haendler],
        zahlungsquellen: [Zahlungsquelle],
        ausgaben: [Ausgabe]
    ) throws(ImportFehler) {
        let kategorieIDs = Set(kategorien.map { $0.metadaten.id })
        // `uniquingKeysWith:` statt `uniqueKeysWithValues:` (Opus-Review-Befund B-1): Diese Funktion
        // wird sowohl gegen den reinen Dateiinhalt als auch gegen einen bereits – aus welchem Grund
        // auch immer – beschädigten lokalen Bestand aufgerufen. Eine doppelte ID darf hier höchstens zu
        // einer beliebig gewählten Zuordnung führen, niemals zu einem Absturz (siehe
        // `EindeutigkeitsValidierung` für die eigentliche, vorgelagerte Ablehnung einer Datei mit
        // doppelten IDs).
        let unterkategorienNachID = Dictionary(
            unterkategorien.map { ($0.metadaten.id, $0) },
            uniquingKeysWith: { erste, _ in erste }
        )
        let haendlerIDs = Set(haendler.map { $0.metadaten.id })
        let zahlungsquellenIDs = Set(zahlungsquellen.map { $0.metadaten.id })

        var haengend: [HaengendeReferenz] = []
        var mismatch: [UnterkategorieKategorieMismatch] = []

        for ausgabe in ausgaben {
            if !kategorieIDs.contains(ausgabe.kategorieID) {
                haengend.append(
                    HaengendeReferenz(
                        ausgabeID: ausgabe.metadaten.id, feld: .kategorie, fehlendeID: ausgabe.kategorieID)
                )
            }
            if let unterkategorieID = ausgabe.unterkategorieID {
                if let unterkategorie = unterkategorienNachID[unterkategorieID] {
                    if unterkategorie.elternKategorieID != ausgabe.kategorieID {
                        mismatch.append(
                            UnterkategorieKategorieMismatch(
                                ausgabeID: ausgabe.metadaten.id,
                                unterkategorieID: unterkategorieID,
                                erwarteteKategorieID: ausgabe.kategorieID,
                                tatsaechlicheElternKategorieID: unterkategorie.elternKategorieID
                            )
                        )
                    }
                } else {
                    haengend.append(
                        HaengendeReferenz(
                            ausgabeID: ausgabe.metadaten.id, feld: .unterkategorie, fehlendeID: unterkategorieID)
                    )
                }
            }
            if let haendlerID = ausgabe.haendlerID, !haendlerIDs.contains(haendlerID) {
                haengend.append(
                    HaengendeReferenz(ausgabeID: ausgabe.metadaten.id, feld: .haendler, fehlendeID: haendlerID)
                )
            }
            if let zahlungsquelleID = ausgabe.zahlungsquelleID, !zahlungsquellenIDs.contains(zahlungsquelleID) {
                haengend.append(
                    HaengendeReferenz(
                        ausgabeID: ausgabe.metadaten.id, feld: .zahlungsquelle, fehlendeID: zahlungsquelleID)
                )
            }
        }
        guard haengend.isEmpty else { throw ImportFehler.haengendeReferenzen(haengend) }
        guard mismatch.isEmpty else { throw ImportFehler.unterkategorieGehoertNichtZurKategorie(mismatch) }

        let verwaisteUnterkategorien =
            unterkategorien
            .filter { !kategorieIDs.contains($0.elternKategorieID) }
            .map { $0.metadaten.id }
        guard verwaisteUnterkategorien.isEmpty else {
            throw ImportFehler.unterkategorieOhneKategorie(verwaisteUnterkategorien)
        }

        // P9.1 (E-1): Sammelt wie die Prüfungen oben **alle** Treffer, statt beim ersten abzubrechen –
        // die Meldung benennt jeden betroffenen Händler namentlich, damit die Datei gezielt geprüft
        // werden kann.
        let haendlerOhneKategorie = haendler.compactMap { eintrag -> HaendlerStandardkategorieHaenger? in
            guard let standardKategorieID = eintrag.standardKategorieID,
                !kategorieIDs.contains(standardKategorieID)
            else { return nil }
            return HaendlerStandardkategorieHaenger(
                haendlerID: eintrag.metadaten.id,
                anzeigename: eintrag.anzeigename,
                fehlendeKategorieID: standardKategorieID
            )
        }
        guard haendlerOhneKategorie.isEmpty else {
            throw ImportFehler.haendlerOhneStandardkategorie(haendlerOhneKategorie)
        }
    }
}
