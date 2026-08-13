import Foundation

/// Die gemeinsamen Metadaten, die laut Produktspezifikation Kapitel 5 („Modellierungsgrundsätze")
/// jede persistierte Entität erhält: eine stabile UUID, Erstell- und Änderungszeitpunkt sowie die
/// Änderungskennung für spätere Zusammenführung/Synchronisation (ADR-009).
///
/// Als eigener Wertetyp statt vier wiederholter Felder je Entität (`Ausgabe`, `Kategorie`,
/// `Unterkategorie`, `Haendler`, `Zahlungsquelle`) – dieselben Felder und dieselbe Invariante fünfmal
/// zu duplizieren wäre reine Wiederholung ohne fachlichen Unterschied zwischen den Entitäten.
///
/// `erstelltAm`/`geaendertAm` sind bewusst `Kalendertag` (Tagesgranularität), nicht `Date`: Die
/// injizierte `Uhr` (ADR-006, K13) liefert ausschließlich `heute() -> Kalendertag`; eine feinere
/// Auflösung würde eine neue Zeit-Abstraktion erfordern, die für reine Anzeige-/Diagnosezwecke
/// (ADR-009 §4.2: „dient ausschließlich Anzeige und Diagnose") nicht gebraucht wird. Für die
/// Vorrangentscheidung bei einer Zusammenführung zählt ausschließlich `aenderungskennung`.
public struct EntitaetsMetadaten: Equatable, Hashable, Sendable {
    /// Stabile Identität der Entität.
    public let id: UUID
    /// Der Tag, an dem die Entität angelegt wurde.
    public let erstelltAm: Kalendertag
    /// Der Tag der letzten Änderung. Reiner Anzeige-/Diagnosewert (ADR-009 §4.2) – geht in keine
    /// Vorrangentscheidung bei einer Zusammenführung ein.
    public let geaendertAm: Kalendertag
    /// Änderungskennung für spätere Zusammenführung/Synchronisation (ADR-009). Die Vergabe einer
    /// neuen Revision ist eine Zusicherung der Repository-Schicht, nicht dieses Wertetyps.
    public let aenderungskennung: Aenderungskennung

    /// Erzeugt validierte Metadaten. `geaendertAm` darf nicht vor `erstelltAm` liegen – eine Änderung
    /// kann nicht vor der Erzeugung der Entität stattgefunden haben.
    public init(
        id: UUID,
        erstelltAm: Kalendertag,
        geaendertAm: Kalendertag,
        aenderungskennung: Aenderungskennung
    ) throws(EntitaetsMetadatenFehler) {
        guard erstelltAm <= geaendertAm else {
            throw EntitaetsMetadatenFehler.geaendertVorErstellt(erstelltAm: erstelltAm, geaendertAm: geaendertAm)
        }
        self.id = id
        self.erstelltAm = erstelltAm
        self.geaendertAm = geaendertAm
        self.aenderungskennung = aenderungskennung
    }

    /// Liefert eine Kopie mit aktualisiertem Änderungszeitpunkt und neuer Änderungskennung, wie sie
    /// bei jeder inhaltlichen Änderung der umgebenden Entität anfällt. Die neue Änderungskennung
    /// selbst zu berechnen bleibt Aufgabe der Repository-Schicht (siehe oben); dieser Wertetyp nimmt
    /// hier nur eine bereits berechnete Kennung entgegen.
    public func aktualisiert(
        geaendertAm: Kalendertag,
        aenderungskennung: Aenderungskennung
    ) throws(EntitaetsMetadatenFehler) -> EntitaetsMetadaten {
        try EntitaetsMetadaten(
            id: id,
            erstelltAm: erstelltAm,
            geaendertAm: geaendertAm,
            aenderungskennung: aenderungskennung
        )
    }
}

extension EntitaetsMetadaten: Codable {
    /// Keine erneute Prüfung von `geaendertAm >= erstelltAm` nötig über den validierenden Init
    /// hinaus – anders als bei `Ausgabe`s Zukunftsprüfung (K10) handelt es sich hier um eine absolute,
    /// zeitunabhängige Invariante, die für Bestandsdaten genauso gelten muss wie für Neuanlagen.
    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        let werte = try container.decode(RohWerte.self)
        do {
            try self.init(
                id: werte.id,
                erstelltAm: werte.erstelltAm,
                geaendertAm: werte.geaendertAm,
                aenderungskennung: werte.aenderungskennung
            )
        } catch {
            throw DecodingError.dataCorruptedError(
                in: container,
                debugDescription: "Entitätsmetadaten sind fachlich ungültig: \(error)"
            )
        }
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(
            RohWerte(id: id, erstelltAm: erstelltAm, geaendertAm: geaendertAm, aenderungskennung: aenderungskennung)
        )
    }

    private struct RohWerte: Codable {
        let id: UUID
        let erstelltAm: Kalendertag
        let geaendertAm: Kalendertag
        let aenderungskennung: Aenderungskennung
    }
}

/// Fehler rund um die Erzeugung von `EntitaetsMetadaten`.
public enum EntitaetsMetadatenFehler: Error, Equatable, Sendable {
    case geaendertVorErstellt(erstelltAm: Kalendertag, geaendertAm: Kalendertag)
}

extension EntitaetsMetadatenFehler: LocalizedError {
    public var errorDescription: String? {
        switch self {
        case .geaendertVorErstellt:
            return "Der Änderungszeitpunkt darf nicht vor dem Erstellzeitpunkt liegen."
        }
    }
}
