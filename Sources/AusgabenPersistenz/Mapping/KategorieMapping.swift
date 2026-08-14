import AusgabenDomain
import Foundation

/// Liest eine `Kategorie` aus ihrer SwiftData-Abbildung. Wirft, wenn die Zeile fachlich ungültig ist
/// (z. B. leerer Name) – ein Zustand, der über die Repository-Schicht nie entstehen kann, aber bei
/// einer beschädigten Datenbank oder einer künftigen fehlerhaften Migration erkennbar bleiben muss,
/// statt eine ungültige Kategorie stillschweigend zurückzugeben.
func domaene(_ sd: SDKategorie) throws -> Kategorie {
    try Kategorie(
        metadaten: try leseMetadaten(sd),
        name: sd.name,
        symbol: sd.symbol,
        farbe: sd.farbe,
        sortierung: sd.sortierung,
        istSystemkategorie: sd.istSystemkategorie,
        archiviert: sd.archiviert,
        istAngeheftet: sd.istAngeheftet
    )
}

/// Schreibt die Fachfelder von `kategorie` in `sd`. Metadaten werden separat über
/// `schreibeMetadaten(_:_:)` gesetzt, weil deren Vergabe – anders als die Fachfelder – Aufgabe der
/// Repository-Schicht ist (ADR-009 §4.3), nicht dieser reinen Abbildungsfunktion.
func schreibeFachfelder(_ sd: SDKategorie, _ kategorie: Kategorie) {
    sd.name = kategorie.name
    sd.symbol = kategorie.symbol
    sd.farbe = kategorie.farbe
    sd.sortierung = kategorie.sortierung
    sd.istSystemkategorie = kategorie.istSystemkategorie
    sd.archiviert = kategorie.archiviert
    sd.istAngeheftet = kategorie.istAngeheftet
}
