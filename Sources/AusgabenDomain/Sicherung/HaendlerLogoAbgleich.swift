import Foundation

/// Der Abgleich zwischen Logo-Deskriptoren und tatsächlich vorhandenen Dateien (E-9 Phase 4).
///
/// **Eine einzige Prüflogik für zwei Aufrufer.** Denselben Abgleich brauchen der Import (Phase 4,
/// `HaendlerLogoImportAblauf`) und der App-Start (`HaendlerLogoStartpruefung`, Matrix Abschnitt 6:
/// „Abbruch nach dem DB-Commit → nächster App-Start führt den P4-Abgleich erneut aus und benennt die
/// Lücke"). Eine zweite, eigene Prüfung an der Startstelle wäre genau die Art von Duplikat, die
/// auseinanderläuft – dann meldete der Start etwas anderes als der Import.
///
/// Reine Leseoperation: Der Abgleich verändert weder Datenbank noch Dateien. Ein Deskriptor ohne
/// passende Datei bleibt bestehen (I-7) – er ist der Anker, an dem ein erneuter Import die Datei
/// wiederherstellt (E-9).
public enum HaendlerLogoAbgleich {

    /// Prüft **jede** Händlerzeile mit Logo-Deskriptor gegen ihre Datei und liefert alle Lücken.
    ///
    /// Wirft nie: Der Abgleich muss jeden Fall benennen können, statt beim ersten Fehler abzubrechen
    /// (I-10 „immer benannt, nie stiller Verlust"). Händler ohne Deskriptor sind kein Fall – für sie
    /// gibt es nichts abzugleichen.
    public static func luecken(
        haendler: [Haendler],
        logoSpeicher: any HaendlerLogoSpeicher
    ) async -> [LogoDateiFehler] {
        var luecken: [LogoDateiFehler] = []
        for einzelnerHaendler in haendler {
            guard let deskriptor = einzelnerHaendler.logo else { continue }
            let befund = await logoSpeicher.befund(
                haendlerID: einzelnerHaendler.metadaten.id, deskriptor: deskriptor)
            switch befund {
            case .gueltig:
                continue
            case .fehlt:
                luecken.append(LogoDateiFehler(haendlerID: einzelnerHaendler.metadaten.id, art: .dateiFehlt))
            case .pruefsummeAbweichend:
                luecken.append(
                    LogoDateiFehler(haendlerID: einzelnerHaendler.metadaten.id, art: .pruefsummeAbweichend))
            case .nichtLesbar:
                luecken.append(LogoDateiFehler(haendlerID: einzelnerHaendler.metadaten.id, art: .nichtLesbar))
            }
        }
        return luecken
    }
}
