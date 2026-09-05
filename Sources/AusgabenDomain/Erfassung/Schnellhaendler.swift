import Foundation

/// Berechnet die als Schnellzugriffe angezeigten Händler für die Zwei-Schritt-Erfassung (P9.1, E-12,
/// S-3).
///
/// Reine, deterministische Funktion ohne Persistenzzugriff – analog zu `Schnellkategorien.auswahl(...)`,
/// aber mit eigener, engerer Kandidatenregel (I-2) und ohne Anheften. Der Aufrufer (Erfassungsansicht)
/// liefert bereits geladene Händler, die zur Kandidatenprüfung nötige Kategorienauflösung (via
/// `Haendler.istSchnellzugriffsKandidat(standardKategorie:)`) und eine vorab ermittelte
/// Nutzungszählung (`AusgabenNutzungszaehler.zaehleHaendlerNutzung(_:)`).
public enum Schnellhaendler {
    /// E-12/D-E: höchstens vier Plätze in der eigenen Händlerzeile, unabhängig von den bis zu acht
    /// Kategorieplätzen – beide Abschnitte konkurrieren nicht um Platz.
    public static let standardMaxAnzahl = 4

    /// Liefert die Schnellzugriffs-Händler in Anzeigereihenfolge: Kandidaten (nicht archiviert, mit
    /// gesetzter, vorhandener und nicht archivierter Standardkategorie – `Haendler
    /// .istSchnellzugriffsKandidat(standardKategorie:)`) absteigend nach Nutzungshäufigkeit, begrenzt
    /// auf `maxAnzahl` Einträge.
    ///
    /// **Deterministischer Tie-Break**, wenn `maxAnzahl` mehr Kandidaten abschneidet, als Platz ist,
    /// oder bei identischer Nutzungszahl: absteigend nach Nutzungsanzahl, bei Gleichstand aufsteigend
    /// nach `Haendler.normalisiert(anzeigename)`, bei erneutem Gleichstand aufsteigend nach
    /// `metadaten.id.uuidString`.
    ///
    /// - Parameter kategorienNachID: Bereits geladene Kategorien, indiziert nach `metadaten.id`, zur
    ///   Auflösung von `Haendler.standardKategorieID`. Ein fehlender Eintrag (Kategorie nicht mehr
    ///   vorhanden oder – da hier nur aktive Kategorien übergeben werden sollten – archiviert) führt
    ///   dazu, dass der Händler kein Kandidat ist (I-2).
    public static func auswahl(
        haendler: [Haendler],
        kategorienNachID: [UUID: Kategorie],
        nutzungAnzahl: [UUID: Int],
        maxAnzahl: Int = standardMaxAnzahl
    ) -> [Haendler] {
        guard maxAnzahl > 0 else { return [] }

        let kandidaten = haendler.filter { einzelner in
            let standardKategorie = einzelner.standardKategorieID.flatMap { kategorienNachID[$0] }
            return einzelner.istSchnellzugriffsKandidat(standardKategorie: standardKategorie)
        }

        let sortiert = kandidaten.sorted { erster, zweiter in
            let ersteAnzahl = nutzungAnzahl[erster.metadaten.id] ?? 0
            let zweiteAnzahl = nutzungAnzahl[zweiter.metadaten.id] ?? 0
            guard ersteAnzahl == zweiteAnzahl else { return ersteAnzahl > zweiteAnzahl }

            let ersterName = Haendler.normalisiert(erster.anzeigename)
            let zweiterName = Haendler.normalisiert(zweiter.anzeigename)
            guard ersterName == zweiterName else { return ersterName < zweiterName }

            return erster.metadaten.id.uuidString < zweiter.metadaten.id.uuidString
        }

        return Array(sortiert.prefix(maxAnzahl))
    }
}
