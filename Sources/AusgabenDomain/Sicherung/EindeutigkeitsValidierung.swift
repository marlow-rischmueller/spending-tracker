import Foundation

/// Reine Prüfung, dass keine der sechs Listen einer `SicherungsDatei` eine doppelt vergebene ID
/// enthält (Fix-Commit nach Opus-Review-Befund B-1, gezielte Nachprüfung des P6-Reviews).
///
/// Das JSON-Format erzwingt keine ID-Eindeutigkeit (`AusgabenPersistenz`-Schema trägt aus
/// CloudKit-Gründen bewusst kein `@Attribute(.unique)`, ADR-004 §4). Ohne diese Prüfung würde eine
/// Datei mit doppelter ID `ReferentielleValidierung`/`Zusammenfuehrung`/`ImportOrchestrierung` bei
/// `Dictionary(uniqueKeysWithValues:)` zum Absturz bringen, statt – wie jeder andere strukturelle
/// Fehler einer Importdatei – mit einer deutschen Meldung abgelehnt zu werden. Läuft als Teil der
/// „Datei-Validierung" in `ImportOrchestrierung.init` – vor jeder anderen Verarbeitung, also auch vor
/// der Formatversions-abhängigen Weiterverarbeitung und `pruefeDateiReferenziell()`.
///
/// `ausgaben` und `ausgabenGrabsteine` werden **gemeinsam** geprüft: Beide teilen sich denselben
/// ID-Raum (`AusgabeFassung`, ADR-009 §4.7) – eine Ausgabe und ein Grabstein mit identischer ID in
/// derselben Datei wären ebenso ein Absturzrisiko wie zwei Ausgaben mit identischer ID.
public enum EindeutigkeitsValidierung {
    public static func pruefen(
        kategorien: [Kategorie],
        unterkategorien: [Unterkategorie],
        haendler: [Haendler],
        zahlungsquellen: [Zahlungsquelle],
        ausgaben: [Ausgabe],
        ausgabenGrabsteine: [Grabstein]
    ) throws(ImportFehler) {
        var gefunden: [UUID] = []
        gefunden += ermittleDoppelte(in: kategorien.map { $0.metadaten.id })
        gefunden += ermittleDoppelte(in: unterkategorien.map { $0.metadaten.id })
        gefunden += ermittleDoppelte(in: haendler.map { $0.metadaten.id })
        gefunden += ermittleDoppelte(in: zahlungsquellen.map { $0.metadaten.id })
        gefunden += ermittleDoppelte(in: ausgaben.map { $0.metadaten.id } + ausgabenGrabsteine.map { $0.id })

        guard gefunden.isEmpty else {
            throw ImportFehler.doppelteIDs(Array(Set(gefunden)).sorted { $0.uuidString < $1.uuidString })
        }
    }

    private static func ermittleDoppelte(in ids: [UUID]) -> [UUID] {
        var gesehen = Set<UUID>()
        var doppelt: [UUID] = []
        for id in ids where !gesehen.insert(id).inserted {
            doppelt.append(id)
        }
        return doppelt
    }
}
