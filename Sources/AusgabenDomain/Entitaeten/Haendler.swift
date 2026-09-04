import Foundation

/// Ein Händler, bei dem Ausgaben getätigt wurden (F-05, Kapitel 5).
///
/// `normalisierterSuchwert()` dient laut K12 (Spezifikations-Review) **ausschließlich** dem
/// Auffinden von Vorschlägen beim Tippen – niemals dem automatischen Zusammenführen von
/// Schreibvarianten. Kein Codepfad in `AusgabenDomain` darf diesen Wert verwenden, um zwei Händler
/// als „derselbe" zu behandeln; die Entscheidung, einen vorgeschlagenen Händler zu übernehmen oder
/// einen zweiten mit abweichender Schreibweise anzulegen, bleibt bei der Person.
///
/// `standardKategorieID` ist eine **Vorbelegung, keine Bindung** (P9.1, E-1): Sie wird beim Setzen
/// eines Händler-Schnellzugriffs bzw. beim Auswählen des Händlers im Detailformular als Vorschlagswert
/// in den Formularzustand geschrieben. `Ausgabe.kategorieID` bleibt frei wählbar, und eine Änderung
/// der Standardkategorie schreibt **niemals** eine bestehende `Ausgabe` um (I-1). Dass die
/// referenzierte Kategorie überhaupt existiert, prüft die Repository-Schicht beim Speichern, nicht die
/// Datenbank (ADR-004 §4).
public struct Haendler: Equatable, Hashable, Sendable {
    public let metadaten: EntitaetsMetadaten
    public let anzeigename: String
    /// Optionale Kategorie-Vorbelegung (E-1). Optional, weil jeder Bestandshändler nach der Migration
    /// ohne Wert existiert und ein Händler ohne Standardkategorie fachlich gültig bleibt – er ist dann
    /// lediglich kein Schnellzugriffs-Kandidat (I-2).
    public let standardKategorieID: UUID?
    /// Name eines Systemsymbols als Darstellung. Schließt `logo` aus (I-4).
    public let symbol: String?
    /// Deskriptor eines eigenen Logobildes. Schließt `symbol` aus (I-4).
    public let logo: HaendlerLogo?
    public let archiviert: Bool

    /// Feste deutsche Locale für die Normalisierung – analog zu `Geldbetrag`, damit das Ergebnis
    /// unabhängig von den Systemeinstellungen des Geräts ist.
    private static let deutscheLocale = Locale(identifier: "de_DE")

    public init(
        metadaten: EntitaetsMetadaten,
        anzeigename: String,
        standardKategorieID: UUID? = nil,
        symbol: String? = nil,
        logo: HaendlerLogo? = nil,
        archiviert: Bool = false
    ) throws(HaendlerFehler) {
        guard !anzeigename.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw HaendlerFehler.nameLeer
        }
        // I-4: Ein Händler trägt entweder ein Systemsymbol oder ein eigenes Logo, nie beides – sonst
        // wäre die Darstellungsreihenfolge (E-7) von der Aufrufstelle abhängig statt fest.
        guard symbol == nil || logo == nil else {
            throw HaendlerFehler.symbolUndLogoGleichzeitig
        }
        self.metadaten = metadaten
        self.anzeigename = anzeigename
        self.standardKategorieID = standardKategorieID
        self.symbol = symbol
        self.logo = logo
        self.archiviert = archiviert
    }

    private init(
        geprueft metadaten: EntitaetsMetadaten,
        anzeigename: String,
        standardKategorieID: UUID?,
        symbol: String?,
        logo: HaendlerLogo?,
        archiviert: Bool
    ) {
        self.metadaten = metadaten
        self.anzeigename = anzeigename
        self.standardKategorieID = standardKategorieID
        self.symbol = symbol
        self.logo = logo
        self.archiviert = archiviert
    }

    private func mit(archiviert neuerWert: Bool) -> Haendler {
        Haendler(
            geprueft: metadaten,
            anzeigename: anzeigename,
            standardKategorieID: standardKategorieID,
            symbol: symbol,
            logo: logo,
            archiviert: neuerWert
        )
    }

    /// Liefert eine archivierte Kopie.
    public func archivieren() -> Haendler {
        mit(archiviert: true)
    }

    /// Liefert eine nicht mehr archivierte Kopie.
    public func entarchivieren() -> Haendler {
        mit(archiviert: false)
    }

    /// Der normalisierte Suchwert: Kleinschreibung, ohne Diakritika, mehrfacher Leerraum auf ein
    /// einzelnes Leerzeichen reduziert, führend/folgend getrimmt. Reine Funktion des Anzeigenamens,
    /// nicht gespeichert – vermeidet, dass Name und Suchwert bei einer Umbenennung auseinanderlaufen.
    public func normalisierterSuchwert() -> String {
        Self.normalisiert(anzeigename)
    }

    /// I-2: Ob dieser Händler ein Schnellzugriffs-Kandidat wäre – reine Regel, keine Oberfläche.
    /// Nimmt die bereits aufgelöste `Kategorie?` entgegen, statt selbst nachzuschlagen, damit die
    /// Funktion zustandslos bleibt und der Aufrufer die Auflösung (inkl. „Kategorie existiert nicht
    /// mehr") einmalig für den gesamten Bestand erledigt statt je Händler erneut. Ein Kandidat ist
    /// nur, wer selbst nicht archiviert ist **und** eine gesetzte, noch vorhandene, nicht
    /// archivierte Standardkategorie hat (P9.1 Schritt 9 verwendet dies für die eigentliche
    /// Schnellzugriffsoberfläche; Schritt 6 liefert ausschließlich die Regel).
    public func istSchnellzugriffsKandidat(standardKategorie: Kategorie?) -> Bool {
        guard !archiviert, standardKategorieID != nil, let standardKategorie else { return false }
        return !standardKategorie.archiviert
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
        Haendler(
            geprueft: metadaten,
            anzeigename: anzeigename,
            standardKategorieID: standardKategorieID,
            symbol: symbol,
            logo: logo,
            archiviert: archiviert
        )
    }
}

extension Haendler: Codable {
    private enum CodingKeys: String, CodingKey {
        case metadaten, anzeigename, standardKategorieID, symbol, logo, archiviert
    }

    /// `standardKategorieID`, `symbol` und `logo` werden über `decodeIfPresent` gelesen: Eine
    /// Sicherungsdatei der Formatversion 1 kennt diese Felder nicht und bleibt vollständig lesbar
    /// (E-4, T-22).
    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        do {
            try self.init(
                metadaten: try container.decode(EntitaetsMetadaten.self, forKey: .metadaten),
                anzeigename: try container.decode(String.self, forKey: .anzeigename),
                standardKategorieID: try container.decodeIfPresent(UUID.self, forKey: .standardKategorieID),
                symbol: try container.decodeIfPresent(String.self, forKey: .symbol),
                logo: try container.decodeIfPresent(HaendlerLogo.self, forKey: .logo),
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
        try container.encodeIfPresent(standardKategorieID, forKey: .standardKategorieID)
        try container.encodeIfPresent(symbol, forKey: .symbol)
        try container.encodeIfPresent(logo, forKey: .logo)
        try container.encode(archiviert, forKey: .archiviert)
    }
}

/// Fehler rund um die Erzeugung von `Haendler`.
public enum HaendlerFehler: Error, Equatable, Sendable {
    case nameLeer
    /// I-4: `symbol` und `logo` waren gleichzeitig gesetzt.
    case symbolUndLogoGleichzeitig
}

extension HaendlerFehler: LocalizedError {
    public var errorDescription: String? {
        switch self {
        case .nameLeer:
            return "Der Anzeigename des Händlers darf nicht leer sein."
        case .symbolUndLogoGleichzeitig:
            return "Ein Händler kann entweder ein Symbol oder ein eigenes Logo haben, nicht beides."
        }
    }
}
