import Foundation

/// Unterscheidet, ob eine `Ausgabe` manuell erfasst oder von einer Wiederholungsregel erzeugt wurde
/// (Produktspezifikation Kapitel 5, Feld `origin`).
///
/// Bewusst ein reines Kennzeichen ohne Bezug zu Serie, Regelversion oder Vorkommnis: Der Rückbezug
/// von einem erzeugten Termin auf seine Ausgabe ist laut Kapitel 5 einseitig auf der Seite von
/// `RecurringOccurrence` modelliert („verknüpfte Ausgabe-ID optional"), nicht umgekehrt. `Ausgabe`
/// selbst braucht deshalb – auch nach Einführung der Wiederholungslogik in einem späteren Paket –
/// keine Referenz auf diese erst mit ADR-005 entstehenden Typen.
public enum Herkunft: Equatable, Hashable, Sendable, Codable {
    case manuell
    case wiederkehrend
}

/// Eine tatsächliche, bereits bezahlte Ausgabe (Produktspezifikation F-02, Kapitel 5).
///
/// Kategorie ist Pflicht, alle übrigen fachlichen Felder sind unabhängig voneinander optional.
/// Löschung führt nicht sofort zum Verlust, sondern markiert die Ausgabe für den Papierkorb
/// (`geloeschtAm`, F-10) – die eigentliche 30-Tage-Bereinigung ist Aufgabe der Repository-Schicht.
public struct Ausgabe: Equatable, Hashable, Sendable {
    public let metadaten: EntitaetsMetadaten
    public let betrag: Geldbetrag
    /// Das Ausgabedatum. Bei Neuanlage/Bearbeitung über den validierenden Initialisierer darf es
    /// nicht in der Zukunft liegen (F-02, Kapitel 5); für bereits bestehende Datensätze gilt diese
    /// Prüfung ausdrücklich nicht rückwirkend (K10) – siehe `init(from:)`.
    public let datum: Kalendertag
    public let kategorieID: UUID
    public let unterkategorieID: UUID?
    public let haendlerID: UUID?
    public let zahlungsquelleID: UUID?
    public let notiz: String?
    public let herkunft: Herkunft
    /// Papierkorb-Markierung (F-10). `nil` bedeutet: nicht gelöscht.
    public let geloeschtAm: Kalendertag?

    /// Erzeugt eine validierte Ausgabe aus einer Benutzereingabe oder einer Regelerzeugung.
    ///
    /// - Parameter heute: Das aktuelle Datum, gegen das `datum` geprüft wird (F-02: „bis
    ///   einschließlich heute"). Wird explizit übergeben statt über eine injizierte `Uhr` – die
    ///   Entität selbst bleibt dadurch eine reine, deterministische Zusicherung ohne eigene
    ///   Zeitabhängigkeit; das Beschaffen von „heute" bleibt Aufgabe des Aufrufers (Service-/
    ///   ViewModel-Schicht).
    public init(
        metadaten: EntitaetsMetadaten,
        betrag: Geldbetrag,
        datum: Kalendertag,
        heute: Kalendertag,
        kategorieID: UUID,
        unterkategorieID: UUID? = nil,
        haendlerID: UUID? = nil,
        zahlungsquelleID: UUID? = nil,
        notiz: String? = nil,
        herkunft: Herkunft = .manuell,
        geloeschtAm: Kalendertag? = nil
    ) throws(AusgabeFehler) {
        guard datum <= heute else {
            throw AusgabeFehler.datumInDerZukunft(datum: datum, heute: heute)
        }
        self.metadaten = metadaten
        self.betrag = betrag
        self.datum = datum
        self.kategorieID = kategorieID
        self.unterkategorieID = unterkategorieID
        self.haendlerID = haendlerID
        self.zahlungsquelleID = zahlungsquelleID
        self.notiz = notiz
        self.herkunft = herkunft
        self.geloeschtAm = geloeschtAm
    }

    /// Interner, nicht prüfender Initialisierer für Bestandsdaten (Decoder), bei denen die
    /// Zukunftsprüfung aus dem validierenden Init ausdrücklich nicht gelten darf (K10: „Erzeugte
    /// Ausgaben werden nie automatisch entfernt … die Regel ‚kein Zukunftsdatum‘ gilt für
    /// Benutzereingaben, nicht rückwirkend für Bestandsdaten").
    private init(
        geprueft metadaten: EntitaetsMetadaten,
        betrag: Geldbetrag,
        datum: Kalendertag,
        kategorieID: UUID,
        unterkategorieID: UUID?,
        haendlerID: UUID?,
        zahlungsquelleID: UUID?,
        notiz: String?,
        herkunft: Herkunft,
        geloeschtAm: Kalendertag?
    ) {
        self.metadaten = metadaten
        self.betrag = betrag
        self.datum = datum
        self.kategorieID = kategorieID
        self.unterkategorieID = unterkategorieID
        self.haendlerID = haendlerID
        self.zahlungsquelleID = zahlungsquelleID
        self.notiz = notiz
        self.herkunft = herkunft
        self.geloeschtAm = geloeschtAm
    }

    /// Rekonstruiert eine `Ausgabe` aus bereits gespeicherten Feldern, ohne die Zukunftsprüfung des
    /// validierenden Initialisierers oben – dieselbe K10-Ausnahme, die `init(from: Decoder)` bereits
    /// für den JSON-Import-/Sicherungspfad nutzt, hier als direkte, JSON-freie Alternative für
    /// Repository-/Mapping-Schichten (`AusgabenPersistenz`), die eine bereits persistierte Zeile
    /// zurückverwandeln. Ein voller JSON-Encode-/Decode-Rundlauf je Zeile maß bei mehreren tausend
    /// Treffern (P9-K14-Referenzbestand, Auswertungsaggregat über ein Kalenderjahr) einen spürbaren
    /// Anteil der Gesamtzeit – reine Feldzuweisung hat diesen Aufwand nicht.
    ///
    /// **Nicht für neue Benutzereingaben oder Regelerzeugung** – dafür bleibt der validierende
    /// Initialisierer oben die einzige Stelle, an der ein Zukunftsdatum abgelehnt wird (F-02).
    public static func ausBestandsdaten(
        metadaten: EntitaetsMetadaten,
        betrag: Geldbetrag,
        datum: Kalendertag,
        kategorieID: UUID,
        unterkategorieID: UUID? = nil,
        haendlerID: UUID? = nil,
        zahlungsquelleID: UUID? = nil,
        notiz: String? = nil,
        herkunft: Herkunft = .manuell,
        geloeschtAm: Kalendertag? = nil
    ) -> Ausgabe {
        Ausgabe(
            geprueft: metadaten,
            betrag: betrag,
            datum: datum,
            kategorieID: kategorieID,
            unterkategorieID: unterkategorieID,
            haendlerID: haendlerID,
            zahlungsquelleID: zahlungsquelleID,
            notiz: notiz,
            herkunft: herkunft,
            geloeschtAm: geloeschtAm
        )
    }

    /// Verschiebt die Ausgabe in den Papierkorb (F-10). Reine Wither-Methode auf bereits validierten
    /// Feldern – die Vergabe einer neuen Änderungskennung für diese fachliche Änderung ist beim
    /// nachfolgenden Speichern Aufgabe der Repository-Schicht (ADR-009 §4.3), nicht dieses Typs.
    public func geloescht(am tag: Kalendertag) -> Ausgabe {
        Ausgabe(
            geprueft: metadaten,
            betrag: betrag,
            datum: datum,
            kategorieID: kategorieID,
            unterkategorieID: unterkategorieID,
            haendlerID: haendlerID,
            zahlungsquelleID: zahlungsquelleID,
            notiz: notiz,
            herkunft: herkunft,
            geloeschtAm: tag
        )
    }

    /// Holt die Ausgabe aus dem Papierkorb zurück (F-10, UC-08).
    public func wiederhergestellt() -> Ausgabe {
        Ausgabe(
            geprueft: metadaten,
            betrag: betrag,
            datum: datum,
            kategorieID: kategorieID,
            unterkategorieID: unterkategorieID,
            haendlerID: haendlerID,
            zahlungsquelleID: zahlungsquelleID,
            notiz: notiz,
            herkunft: herkunft,
            geloeschtAm: nil
        )
    }
}

extension Ausgabe: EntitaetMitMetadaten {
    public func mitMetadaten(_ metadaten: EntitaetsMetadaten) -> Ausgabe {
        Ausgabe(
            geprueft: metadaten,
            betrag: betrag,
            datum: datum,
            kategorieID: kategorieID,
            unterkategorieID: unterkategorieID,
            haendlerID: haendlerID,
            zahlungsquelleID: zahlungsquelleID,
            notiz: notiz,
            herkunft: herkunft,
            geloeschtAm: geloeschtAm
        )
    }
}

extension Ausgabe: Codable {
    private enum CodingKeys: String, CodingKey {
        case metadaten, betrag, datum, kategorieID, unterkategorieID, haendlerID, zahlungsquelleID, notiz, herkunft,
            geloeschtAm
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.init(
            geprueft: try container.decode(EntitaetsMetadaten.self, forKey: .metadaten),
            betrag: try container.decode(Geldbetrag.self, forKey: .betrag),
            datum: try container.decode(Kalendertag.self, forKey: .datum),
            kategorieID: try container.decode(UUID.self, forKey: .kategorieID),
            unterkategorieID: try container.decodeIfPresent(UUID.self, forKey: .unterkategorieID),
            haendlerID: try container.decodeIfPresent(UUID.self, forKey: .haendlerID),
            zahlungsquelleID: try container.decodeIfPresent(UUID.self, forKey: .zahlungsquelleID),
            notiz: try container.decodeIfPresent(String.self, forKey: .notiz),
            herkunft: try container.decode(Herkunft.self, forKey: .herkunft),
            geloeschtAm: try container.decodeIfPresent(Kalendertag.self, forKey: .geloeschtAm)
        )
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(metadaten, forKey: .metadaten)
        try container.encode(betrag, forKey: .betrag)
        try container.encode(datum, forKey: .datum)
        try container.encode(kategorieID, forKey: .kategorieID)
        try container.encodeIfPresent(unterkategorieID, forKey: .unterkategorieID)
        try container.encodeIfPresent(haendlerID, forKey: .haendlerID)
        try container.encodeIfPresent(zahlungsquelleID, forKey: .zahlungsquelleID)
        try container.encodeIfPresent(notiz, forKey: .notiz)
        try container.encode(herkunft, forKey: .herkunft)
        try container.encodeIfPresent(geloeschtAm, forKey: .geloeschtAm)
    }
}

/// Fehler rund um die Erzeugung von `Ausgabe`.
public enum AusgabeFehler: Error, Equatable, Sendable {
    case datumInDerZukunft(datum: Kalendertag, heute: Kalendertag)
}

extension AusgabeFehler: LocalizedError {
    public var errorDescription: String? {
        switch self {
        case .datumInDerZukunft:
            return "Das Ausgabedatum darf nicht in der Zukunft liegen."
        }
    }
}
