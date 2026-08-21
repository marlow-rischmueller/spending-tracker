import Foundation

/// Repository-Schnittstelle für `WiederholungsVorkommnis`. Siehe `WiederholungsSerieRepository` zur
/// Begründung, warum keine `loeschen(...)`-Methode existiert (Entscheidung 9).
public protocol WiederholungsVorkommnisRepository: Sendable {
    func finden(id: UUID) async throws -> WiederholungsVorkommnis?

    /// Prüft **vor** jeder Kontextmutation die K1-Eindeutigkeit `(serieID, faelligkeitsdatum)` bei
    /// Neuanlage, sonst `WiederholungsVorkommnisFehler.terminBereitsVorhanden` – exakt das Muster von
    /// `UnterkategorieSpeichernFehler.nameBereitsVergeben`.
    @discardableResult
    func speichern(_ vorkommnis: WiederholungsVorkommnis, heute: Kalendertag) async throws -> WiederholungsVorkommnis

    func vorkommnisse(serieID: UUID) async throws -> [WiederholungsVorkommnis]

    /// Rückwärtssuche von einer erzeugten `Ausgabe` zu ihrem Vorkommnis (P8-Akzeptanzmatrix
    /// Entscheidung 3). `Ausgabe` trägt bewusst keinen Rückbezug auf ADR-005-Typen (P7-Entscheidung
    /// 3) – für das Bearbeiten einer Ausgabe mit `herkunft == .wiederkehrend` (F-14) fehlt sonst der
    /// Weg zum zugehörigen `WiederholungsVorkommnis`. Additive Lesemethode, kein Verstoß gegen
    /// P7-Entscheidung 9 (keine `loeschen`-Methode). Liefert `nil` für eine unbekannte oder für eine
    /// manuell erfasste (`herkunft == .manuell`) `ausgabeID`, für die nie ein Vorkommnis existiert.
    func vorkommnis(ausgabeID: UUID) async throws -> WiederholungsVorkommnis?
}
