import Foundation

/// Eine rein organisatorische Zahlungsquelle – Name und optionales Symbol, keine Salden, IBANs oder
/// Kartendaten (F-08).
///
/// `istStandard` markiert die Quelle, mit der eine neue Erfassung vorbelegt wird (P9.1, E-10). Das
/// Flag liegt bewusst an der Entität selbst statt in `Installationszustand` oder einer eigenen
/// Einstellungstabelle: So reist es ohne Sonderbehandlung durch Export, Import, Zusammenführung und
/// Migration und bleibt CloudKit-tauglich (Vorgabewert, kein `.unique`).
///
/// Das Flag ist **nur eine Vorbelegung**: Ein Standardwechsel verändert nie eine bestehende `Ausgabe`
/// (I-1a).
///
/// **Das Feld ist kein frei beschreibbares Fachfeld.** Seit P9.1 Schritt 4 leitet
/// `StandardZahlungsquelle.ermitteln(_:)` daraus die *wirksame* Standardquelle ab, und gesetzt wird es
/// ausschließlich über `ZahlungsquelleRepository.standardZahlungsquelleSetzen(id:heute:)` bzw.
/// `archivierenMitStandardwechsel(id:neuerStandard:heute:)` sowie über die Import-Normalisierung –
/// je in genau einer Transaktion. `ZahlungsquelleRepository.speichern(_:heute:)` übernimmt den Wert
/// bewusst **nicht** aus der übergebenen Fassung, damit weder eine veraltete Fassung noch ein
/// Entarchivieren die Einzigkeit (I-5) unterlaufen kann. Wer hier einen Wert setzt, bestimmt die
/// Markierung also nicht – siehe die Dokumentation von `ZahlungsquelleRepository`.
public struct Zahlungsquelle: Equatable, Hashable, Sendable {
    public let metadaten: EntitaetsMetadaten
    public let name: String
    public let symbol: String?
    public let sortierung: Int
    /// Markierung als Standard-Zahlungsquelle (E-10). Vorgabewert `false` – weder die Migration noch
    /// die App-Initialisierung setzt die Markierung rückwirkend in einem Bestand (I-11).
    public let istStandard: Bool
    public let archiviert: Bool

    public init(
        metadaten: EntitaetsMetadaten,
        name: String,
        symbol: String? = nil,
        sortierung: Int,
        istStandard: Bool = false,
        archiviert: Bool = false
    ) throws(ZahlungsquelleFehler) {
        guard !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw ZahlungsquelleFehler.nameLeer
        }
        self.metadaten = metadaten
        self.name = name
        self.symbol = symbol
        self.sortierung = sortierung
        self.istStandard = istStandard
        self.archiviert = archiviert
    }

    private init(
        geprueft metadaten: EntitaetsMetadaten,
        name: String,
        symbol: String?,
        sortierung: Int,
        istStandard: Bool,
        archiviert: Bool
    ) {
        self.metadaten = metadaten
        self.name = name
        self.symbol = symbol
        self.sortierung = sortierung
        self.istStandard = istStandard
        self.archiviert = archiviert
    }

    private func mit(archiviert neuerWert: Bool) -> Zahlungsquelle {
        Zahlungsquelle(
            geprueft: metadaten,
            name: name,
            symbol: symbol,
            sortierung: sortierung,
            istStandard: istStandard,
            archiviert: neuerWert
        )
    }

    /// Liefert eine archivierte Kopie.
    ///
    /// `istStandard` bleibt dabei bewusst unverändert: Das Zusammenspiel „archivierte Standardquelle"
    /// wird nicht hier, sondern in **einer** Transaktion gemeinsam mit der Umsetzung auf eine andere
    /// Quelle aufgelöst (E-10, I-6) – ein stilles Löschen der Markierung an dieser Stelle würde diese
    /// Entscheidung unsichtbar vorwegnehmen.
    public func archivieren() -> Zahlungsquelle {
        mit(archiviert: true)
    }

    /// Liefert eine nicht mehr archivierte Kopie.
    public func entarchivieren() -> Zahlungsquelle {
        mit(archiviert: false)
    }
}

extension Zahlungsquelle: EntitaetMitMetadaten {
    public func mitMetadaten(_ metadaten: EntitaetsMetadaten) -> Zahlungsquelle {
        Zahlungsquelle(
            geprueft: metadaten,
            name: name,
            symbol: symbol,
            sortierung: sortierung,
            istStandard: istStandard,
            archiviert: archiviert
        )
    }
}

extension Zahlungsquelle: Codable {
    private enum CodingKeys: String, CodingKey {
        case metadaten, name, symbol, sortierung, istStandard, archiviert
    }

    /// `istStandard` wird über `decodeIfPresent(...) ?? false` gelesen: Eine Sicherungsdatei der
    /// Formatversion 1 kennt das Feld nicht und bleibt vollständig lesbar (E-10, T-22).
    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        do {
            try self.init(
                metadaten: try container.decode(EntitaetsMetadaten.self, forKey: .metadaten),
                name: try container.decode(String.self, forKey: .name),
                symbol: try container.decodeIfPresent(String.self, forKey: .symbol),
                sortierung: try container.decode(Int.self, forKey: .sortierung),
                istStandard: try container.decodeIfPresent(Bool.self, forKey: .istStandard) ?? false,
                archiviert: try container.decode(Bool.self, forKey: .archiviert)
            )
        } catch let fehler as ZahlungsquelleFehler {
            throw DecodingError.dataCorruptedError(
                forKey: .name,
                in: container,
                debugDescription: "Zahlungsquelle ist fachlich ungültig: \(fehler)"
            )
        }
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(metadaten, forKey: .metadaten)
        try container.encode(name, forKey: .name)
        try container.encodeIfPresent(symbol, forKey: .symbol)
        try container.encode(sortierung, forKey: .sortierung)
        try container.encode(istStandard, forKey: .istStandard)
        try container.encode(archiviert, forKey: .archiviert)
    }
}

/// Fehler rund um die Erzeugung von `Zahlungsquelle`.
public enum ZahlungsquelleFehler: Error, Equatable, Sendable {
    case nameLeer
}

extension ZahlungsquelleFehler: LocalizedError {
    public var errorDescription: String? {
        switch self {
        case .nameLeer:
            return "Der Name der Zahlungsquelle darf nicht leer sein."
        }
    }
}
