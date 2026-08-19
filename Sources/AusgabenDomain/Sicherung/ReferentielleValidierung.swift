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
    }
}
