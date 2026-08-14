import Foundation

/// Berechnet die als Schnellaktionen angezeigten Kategorien für die Zwei-Schritt-Erfassung (F-04).
///
/// „Angeheftete Favoriten stehen zuerst; weitere Plätze werden aus der Nutzungshäufigkeit ergänzt.
/// Auf dem iPhone sind sechs bis acht Aktionen sichtbar.“ Reine, deterministische Funktion ohne
/// Persistenzzugriff – der Aufrufer (Erfassungsansicht) liefert bereits geladene Kategorien und eine
/// vorab ermittelte Nutzungszählung (`AusgabenNutzungszaehler`).
public enum Schnellkategorien {
    /// Vorgabe für „sechs bis acht Aktionen“ – die obere Grenze, damit bei vielen angehefteten oder
    /// häufig genutzten Kategorien möglichst viele Plätze belegt werden können.
    public static let standardMaxAnzahl = 8

    /// Liefert die Schnellkategorien in Anzeigereihenfolge: zuerst alle angehefteten Kategorien
    /// (`Kategorie.istAngeheftet`), danach die übrigen absteigend nach Nutzungshäufigkeit – jeweils
    /// begrenzt auf `maxAnzahl` Einträge insgesamt.
    ///
    /// Archivierte Kategorien werden nie vorgeschlagen, auch nicht, wenn sie angeheftet sind oder
    /// zuvor häufig genutzt wurden – eine archivierte Kategorie ist laut F-06 für neue Eingaben nicht
    /// mehr vorgesehen.
    ///
    /// **Stabiler Tie-Break, wenn `maxAnzahl` mehr Kandidaten abschneidet, als Platz ist:**
    /// - Innerhalb der angehefteten Kategorien: aufsteigend nach `sortierung` (dieselbe Reihenfolge,
    ///   in der sie auch in der Stammdatenverwaltung erscheinen), bei Gleichstand aufsteigend nach
    ///   `metadaten.id.uuidString`.
    /// - Innerhalb der übrigen Kategorien: absteigend nach Nutzungsanzahl, bei Gleichstand aufsteigend
    ///   nach `sortierung`, bei erneutem Gleichstand aufsteigend nach `metadaten.id.uuidString`.
    ///
    /// Übersteigt allein schon die Anzahl angehefteter Kategorien `maxAnzahl`, werden ausschließlich
    /// angeheftete Kategorien angezeigt (in derselben Tie-Break-Reihenfolge) – „angeheftet“ hat immer
    /// Vorrang vor Nutzungshäufigkeit, auch wenn dadurch keine ungenutzte Kategorie mehr Platz findet.
    public static func auswahl(
        kategorien: [Kategorie],
        nutzungAnzahl: [UUID: Int],
        maxAnzahl: Int = standardMaxAnzahl
    ) -> [Kategorie] {
        guard maxAnzahl > 0 else { return [] }

        let aktive = kategorien.filter { !$0.archiviert }
        let angeheftete = aktive.filter(\.istAngeheftet).sorted(by: sortierungsTieBreak)
        let uebrige = aktive.filter { !$0.istAngeheftet }
            .sorted { erste, zweite in
                let ersteAnzahl = nutzungAnzahl[erste.metadaten.id] ?? 0
                let zweiteAnzahl = nutzungAnzahl[zweite.metadaten.id] ?? 0
                guard ersteAnzahl == zweiteAnzahl else { return ersteAnzahl > zweiteAnzahl }
                return sortierungsTieBreak(erste, zweite)
            }

        return Array((angeheftete + uebrige).prefix(maxAnzahl))
    }

    private static func sortierungsTieBreak(_ erste: Kategorie, _ zweite: Kategorie) -> Bool {
        guard erste.sortierung == zweite.sortierung else { return erste.sortierung < zweite.sortierung }
        return erste.metadaten.id.uuidString < zweite.metadaten.id.uuidString
    }
}
