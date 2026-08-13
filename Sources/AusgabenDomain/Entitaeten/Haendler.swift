import Foundation

/// Ein Händler, bei dem Ausgaben getätigt wurden (F-05, Kapitel 5).
///
/// `normalisierterSuchwert()` dient laut K12 (Spezifikations-Review) **ausschließlich** dem
/// Auffinden von Vorschlägen beim Tippen – niemals dem automatischen Zusammenführen von
/// Schreibvarianten. Kein Codepfad in `AusgabenDomain` darf diesen Wert verwenden, um zwei Händler
/// als „derselbe" zu behandeln; die Entscheidung, einen vorgeschlagenen Händler zu übernehmen oder
/// einen zweiten mit abweichender Schreibweise anzulegen, bleibt bei der Person.
public struct Haendler: Equatable, Hashable, Sendable {
    public let metadaten: EntitaetsMetadaten
    public let anzeigename: String
    public let archiviert: Bool

    /// Feste deutsche Locale für die Normalisierung – analog zu `Geldbetrag`, damit das Ergebnis
    /// unabhängig von den Systemeinstellungen des Geräts ist.
    private static let deutscheLocale = Locale(identifier: "de_DE")

    public init(
        metadaten: EntitaetsMetadaten,
        anzeigename: String,
        archiviert: Bool = false
    ) throws(HaendlerFehler) {
        guard !anzeigename.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw HaendlerFehler.nameLeer
        }
        self.metadaten = metadaten
        self.anzeigename = anzeigename
        self.archiviert = archiviert
    }

    private init(geprueft metadaten: EntitaetsMetadaten, anzeigename: String, archiviert: Bool) {
        self.metadaten = metadaten
        self.anzeigename = anzeigename
        self.archiviert = archiviert
    }

    /// Liefert eine archivierte Kopie.
    public func archivieren() -> Haendler {
        Haendler(geprueft: metadaten, anzeigename: anzeigename, archiviert: true)
    }

    /// Liefert eine nicht mehr archivierte Kopie.
    public func entarchivieren() -> Haendler {
        Haendler(geprueft: metadaten, anzeigename: anzeigename, archiviert: false)
    }

    /// Der normalisierte Suchwert: Kleinschreibung, ohne Diakritika, mehrfacher Leerraum auf ein
    /// einzelnes Leerzeichen reduziert, führend/folgend getrimmt. Reine Funktion des Anzeigenamens,
    /// nicht gespeichert – vermeidet, dass Name und Suchwert bei einer Umbenennung auseinanderlaufen.
    public func normalisierterSuchwert() -> String {
        Self.normalisiert(anzeigename)
    }

    /// Wendet dieselbe Normalisierung wie `normalisierterSuchwert()` auf einen beliebigen Text an.
    ///
    /// Als eigenständige statische Funktion, damit `HaendlerRepository.vorschlaege(fuerEingabe:)` die
    /// vom Benutzer getippte Eingabe exakt nach derselben Regel normalisieren kann wie die
    /// gespeicherten Händlernamen – ohne die Normalisierungslogik ein zweites Mal nachzubauen.
    public static func normalisiert(_ text: String) -> String {
        let ohneDiakritika = text.folding(options: .diacriticInsensitive, locale: Self.deutscheLocale)
        let kleingeschrieben = ohneDiakritika.lowercased(with: Self.deutscheLocale)
        let woerter = kleingeschrieben.split(whereSeparator: { $0.isWhitespace })
        return woerter.joined(separator: " ")
    }
}

extension Haendler: EntitaetMitMetadaten {
    public func mitMetadaten(_ metadaten: EntitaetsMetadaten) -> Haendler {
        Haendler(geprueft: metadaten, anzeigename: anzeigename, archiviert: archiviert)
    }
}

extension Haendler: Codable {
    private enum CodingKeys: String, CodingKey {
        case metadaten, anzeigename, archiviert
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        do {
            try self.init(
                metadaten: try container.decode(EntitaetsMetadaten.self, forKey: .metadaten),
                anzeigename: try container.decode(String.self, forKey: .anzeigename),
                archiviert: try container.decode(Bool.self, forKey: .archiviert)
            )
        } catch let fehler as HaendlerFehler {
            throw DecodingError.dataCorruptedError(
                forKey: .anzeigename,
                in: container,
                debugDescription: "Händler ist fachlich ungültig: \(fehler)"
            )
        }
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(metadaten, forKey: .metadaten)
        try container.encode(anzeigename, forKey: .anzeigename)
        try container.encode(archiviert, forKey: .archiviert)
    }
}

/// Fehler rund um die Erzeugung von `Haendler`.
public enum HaendlerFehler: Error, Equatable, Sendable {
    case nameLeer
}

extension HaendlerFehler: LocalizedError {
    public var errorDescription: String? {
        switch self {
        case .nameLeer:
            return "Der Anzeigename des Händlers darf nicht leer sein."
        }
    }
}
