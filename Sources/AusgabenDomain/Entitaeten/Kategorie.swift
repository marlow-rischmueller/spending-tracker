import Foundation

/// Eine Hauptkategorie für Ausgaben (Produktspezifikation F-06, F-07, Kapitel 5).
///
/// `archiviert` ist bewusst nicht direkt setzbar, sondern nur über `archivieren()`/`entarchivieren()`
/// erreichbar: So kann die Invariante „die Systemkategorie ‚Sonstiges‘ ist nicht archivierbar“ (F-07)
/// an genau einer Stelle erzwungen werden, unabhängig davon, über welchen Pfad ein Aufrufer eine
/// Kategorie verändert. Die Systemkategorie wird über `istSystemkategorie` erkannt, nicht über den
/// Namen (Kleinere Präzisierungen, Spezifikations-Review) – Umbenennen bleibt möglich.
public struct Kategorie: Equatable, Hashable, Sendable {
    public let metadaten: EntitaetsMetadaten
    public let name: String
    public let symbol: String?
    public let farbe: String?
    public let sortierung: Int
    /// Kennzeichnet die vordefinierte, nicht archivierbare Kategorie „Sonstiges“ (F-07).
    public let istSystemkategorie: Bool
    public let archiviert: Bool
    /// Angeheftete Kategorien stehen in den Schnellkategorien (F-04) vor allen anderen, unabhängig
    /// von ihrer Nutzungshäufigkeit – siehe `Schnellkategorien.auswahl(...)`. Reine Anzeige-/
    /// Priorisierungssteuerung ohne Bezug zu `archiviert`/`istSystemkategorie`; auch die
    /// Systemkategorie „Sonstiges“ kann angeheftet werden.
    public let istAngeheftet: Bool

    /// Erzeugt eine validierte Kategorie. Lehnt einen leeren Namen ab (keine stille Ersatzbezeichnung)
    /// sowie eine bereits archivierte Systemkategorie – diese Kombination ist unabhängig vom
    /// Entstehungsweg (Neuanlage, Import, Bestandsdaten) fachlich ungültig, anders als etwa die
    /// Zukunftsprüfung bei `Ausgabe` (K10).
    public init(
        metadaten: EntitaetsMetadaten,
        name: String,
        symbol: String? = nil,
        farbe: String? = nil,
        sortierung: Int,
        istSystemkategorie: Bool = false,
        archiviert: Bool = false,
        istAngeheftet: Bool = false
    ) throws(KategorieFehler) {
        guard !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw KategorieFehler.nameLeer
        }
        guard !(istSystemkategorie && archiviert) else {
            throw KategorieFehler.systemkategorieNichtArchivierbar
        }
        self.metadaten = metadaten
        self.name = name
        self.symbol = symbol
        self.farbe = farbe
        self.sortierung = sortierung
        self.istSystemkategorie = istSystemkategorie
        self.archiviert = archiviert
        self.istAngeheftet = istAngeheftet
    }

    /// Interner, nicht validierender Initialisierer für Kopien mit bereits geprüften Feldern (die
    /// Wither-Methoden unten) – analog zu `Kalendertag.init(geprueft:)`. Vermeidet, dass
    /// `entarchivieren()` einen strukturell nie werfenden Aufruf dennoch als `throws` behandeln oder
    /// per Force-Unwrap entpacken müsste.
    private init(
        geprueft metadaten: EntitaetsMetadaten,
        name: String,
        symbol: String?,
        farbe: String?,
        sortierung: Int,
        istSystemkategorie: Bool,
        archiviert: Bool,
        istAngeheftet: Bool
    ) {
        self.metadaten = metadaten
        self.name = name
        self.symbol = symbol
        self.farbe = farbe
        self.sortierung = sortierung
        self.istSystemkategorie = istSystemkategorie
        self.archiviert = archiviert
        self.istAngeheftet = istAngeheftet
    }

    /// Liefert eine archivierte Kopie. Schlägt für die Systemkategorie fehl (F-07).
    public func archivieren() throws(KategorieFehler) -> Kategorie {
        guard !istSystemkategorie else {
            throw KategorieFehler.systemkategorieNichtArchivierbar
        }
        return Kategorie(
            geprueft: metadaten,
            name: name,
            symbol: symbol,
            farbe: farbe,
            sortierung: sortierung,
            istSystemkategorie: istSystemkategorie,
            archiviert: true,
            istAngeheftet: istAngeheftet
        )
    }

    /// Liefert eine nicht mehr archivierte Kopie.
    public func entarchivieren() -> Kategorie {
        Kategorie(
            geprueft: metadaten,
            name: name,
            symbol: symbol,
            farbe: farbe,
            sortierung: sortierung,
            istSystemkategorie: istSystemkategorie,
            archiviert: false,
            istAngeheftet: istAngeheftet
        )
    }

    /// Liefert eine angeheftete Kopie (F-04) – auch für die Systemkategorie zulässig.
    public func angeheftet() -> Kategorie {
        Kategorie(
            geprueft: metadaten,
            name: name,
            symbol: symbol,
            farbe: farbe,
            sortierung: sortierung,
            istSystemkategorie: istSystemkategorie,
            archiviert: archiviert,
            istAngeheftet: true
        )
    }

    /// Liefert eine nicht mehr angeheftete Kopie.
    public func geloest() -> Kategorie {
        Kategorie(
            geprueft: metadaten,
            name: name,
            symbol: symbol,
            farbe: farbe,
            sortierung: sortierung,
            istSystemkategorie: istSystemkategorie,
            archiviert: archiviert,
            istAngeheftet: false
        )
    }
}

extension Kategorie: EntitaetMitMetadaten {
    public func mitMetadaten(_ metadaten: EntitaetsMetadaten) -> Kategorie {
        Kategorie(
            geprueft: metadaten,
            name: name,
            symbol: symbol,
            farbe: farbe,
            sortierung: sortierung,
            istSystemkategorie: istSystemkategorie,
            archiviert: archiviert,
            istAngeheftet: istAngeheftet
        )
    }
}

extension Kategorie: Codable {
    private enum CodingKeys: String, CodingKey {
        case metadaten, name, symbol, farbe, sortierung, istSystemkategorie, archiviert, istAngeheftet
    }

    /// `istAngeheftet` wird beim Dekodieren mit `decodeIfPresent`/Vorgabewert `false` gelesen: Ein
    /// vor P5 exportierter oder anderweitig älterer Datensatz kennt dieses Feld noch nicht und soll
    /// als nicht angeheftet gelten, statt beim Import abgelehnt zu werden (analog zur
    /// Vorwärtskompatibilität, die die SwiftData-Migration für dasselbe Feld über einen
    /// Attribut-Vorgabewert erreicht).
    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        do {
            try self.init(
                metadaten: try container.decode(EntitaetsMetadaten.self, forKey: .metadaten),
                name: try container.decode(String.self, forKey: .name),
                symbol: try container.decodeIfPresent(String.self, forKey: .symbol),
                farbe: try container.decodeIfPresent(String.self, forKey: .farbe),
                sortierung: try container.decode(Int.self, forKey: .sortierung),
                istSystemkategorie: try container.decode(Bool.self, forKey: .istSystemkategorie),
                archiviert: try container.decode(Bool.self, forKey: .archiviert),
                istAngeheftet: try container.decodeIfPresent(Bool.self, forKey: .istAngeheftet) ?? false
            )
        } catch let fehler as KategorieFehler {
            throw DecodingError.dataCorruptedError(
                forKey: .name,
                in: container,
                debugDescription: "Kategorie ist fachlich ungültig: \(fehler)"
            )
        }
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(metadaten, forKey: .metadaten)
        try container.encode(name, forKey: .name)
        try container.encodeIfPresent(symbol, forKey: .symbol)
        try container.encodeIfPresent(farbe, forKey: .farbe)
        try container.encode(sortierung, forKey: .sortierung)
        try container.encode(istSystemkategorie, forKey: .istSystemkategorie)
        try container.encode(archiviert, forKey: .archiviert)
        try container.encode(istAngeheftet, forKey: .istAngeheftet)
    }
}

/// Fehler rund um die Erzeugung von `Kategorie`.
public enum KategorieFehler: Error, Equatable, Sendable {
    case nameLeer
    case systemkategorieNichtArchivierbar
}

extension KategorieFehler: LocalizedError {
    public var errorDescription: String? {
        switch self {
        case .nameLeer:
            return "Der Name der Kategorie darf nicht leer sein."
        case .systemkategorieNichtArchivierbar:
            return "Die Kategorie „Sonstiges“ kann nicht archiviert werden."
        }
    }
}
