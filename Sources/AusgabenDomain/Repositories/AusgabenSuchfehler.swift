import Foundation

/// Fehler bei einer Abfrage über `AusgabeRepository.suchen(...)`.
public enum AusgabenSuchfehler: Error, Equatable, Sendable {
    /// `limit` war negativ. Nur `nil` (unbegrenzt) und Werte `>= 0` sind gültig; `0` ist ausdrücklich
    /// erlaubt und liefert ein leeres Ergebnis statt eines Fehlers (siehe `AusgabeRepository.suchen(...)`).
    case ungueltigesLimit(Int)
}

extension AusgabenSuchfehler: LocalizedError {
    public var errorDescription: String? {
        switch self {
        case .ungueltigesLimit(let limit):
            return "Die Begrenzung der Ergebnisanzahl darf nicht negativ sein (erhalten: \(limit))."
        }
    }
}

/// Prüft ein `limit` für `AusgabeRepository.suchen(...)` nach dem dort dokumentierten Vertrag.
///
/// Als eigenständige, reine Funktion statt einer Kopie derselben Prüfung in jeder
/// Repository-Implementierung (Test-Doppelgänger jetzt, `AusgabenPersistenz` später) – dieselbe
/// Begründung wie bei `Aenderungskennungsvergabe`: Ein negatives `limit` an die Persistenzschicht
/// durchzureichen würde deren Verhalten (leeres Ergebnis? Absturz? stillschweigend ignoriert?)
/// implementierungsabhängig machen, obwohl es sich um einen eindeutigen fachlichen Abfragefehler
/// handelt.
public enum AusgabenSuche {
    /// - Returns: `limit` unverändert, wenn es gültig ist.
    /// - Throws: `AusgabenSuchfehler.ungueltigesLimit`, wenn `limit` negativ ist. `nil` (unbegrenzt)
    ///   und `0` (führt zu einem leeren Ergebnis) sind gültig und werden unverändert zurückgegeben.
    public static func validiertesLimit(_ limit: Int?) throws(AusgabenSuchfehler) -> Int? {
        if let limit, limit < 0 {
            throw AusgabenSuchfehler.ungueltigesLimit(limit)
        }
        return limit
    }

    /// Normalisiert `AusgabenFilter.volltext` für `AusgabeRepository.suchen(...)` nach dem dort
    /// dokumentierten Vertrag.
    ///
    /// Als eigenständige, reine Funktion statt einer Kopie derselben Prüfung in jeder
    /// Repository-Implementierung – dieselbe Begründung wie bei `validiertesLimit(_:)`. Ohne sie prüft
    /// jede Implementierung für sich nur `!volltext.isEmpty`: Ein Suchtext aus ausschließlich
    /// Leerzeichen/Tabs/Zeilenumbrüchen besteht diese Prüfung, wird also aktiv als Filter angewendet,
    /// trifft aber praktisch nie eine Notiz oder einen Händlernamen – aus Nutzersicht ein unerklärter
    /// Leerzustand statt „kein Textfilter aktiv“.
    ///
    /// - Returns: Der um `.whitespacesAndNewlines` getrimmte Text, oder `nil`, wenn die Eingabe bereits
    ///   `nil` war oder nach dem Trimmen leer ist.
    public static func normalisierterVolltext(_ volltext: String?) -> String? {
        guard let volltext else { return nil }
        let getrimmt = volltext.trimmingCharacters(in: .whitespacesAndNewlines)
        return getrimmt.isEmpty ? nil : getrimmt
    }
}
