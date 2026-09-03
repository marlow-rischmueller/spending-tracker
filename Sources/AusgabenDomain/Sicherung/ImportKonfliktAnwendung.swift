import Foundation

/// Typspezifische Anwendung von `KonfliktEntscheidung.beideBehalten` (ADR-009 §4.6, P6): legt eine
/// Kopie der eingehenden Fassung mit **neuer UUID** und sichtbarer Markierung an, damit bei einer
/// echten parallelen Änderung keine der beiden Fassungen verloren geht.
///
/// Bewusst kein generischer Mechanismus: Die Markierung unterscheidet sich fachlich zwischen den vier
/// benannten Stammdatentypen (Namenssuffix) und `Ausgabe` (Notiz-Suffix, weil eine Ausgabe keinen
/// Namen hat) – eine generische Lösung müsste diesen Unterschied ohnehin über einen Typparameter
/// auflösen und würde dadurch nicht einfacher als fünf kleine, benannte Funktionen.
public enum ImportKonfliktAnwendung {
    /// Namenssuffix für die vier Stammdatentypen.
    public static let namenssuffix = " (Import-Duplikat)"
    /// Notiz-Markierung für `Ausgabe` (kein Name vorhanden).
    public static let notizMarkierung = "[Import-Duplikat]"

    public static func beideBehalten(kategorie eingehend: Kategorie, heute: Kalendertag) throws(KategorieFehler)
        -> Kategorie
    {
        try Kategorie(
            metadaten: .neuAngelegt(heute: heute),
            name: eingehend.name + namenssuffix,
            symbol: eingehend.symbol,
            farbe: eingehend.farbe,
            sortierung: eingehend.sortierung,
            // Eine Kopie der Systemkategorie „Sonstiges" darf selbst keine Systemkategorie sein – es
            // darf nur eine geben (F-07); die Kopie ist eine reguläre, archivierbare Kategorie.
            istSystemkategorie: false,
            archiviert: eingehend.archiviert,
            istAngeheftet: eingehend.istAngeheftet
        )
    }

    public static func beideBehalten(unterkategorie eingehend: Unterkategorie, heute: Kalendertag)
        throws(UnterkategorieFehler) -> Unterkategorie
    {
        try Unterkategorie(
            metadaten: .neuAngelegt(heute: heute),
            elternKategorieID: eingehend.elternKategorieID,
            name: eingehend.name + namenssuffix,
            symbol: eingehend.symbol,
            farbe: eingehend.farbe,
            sortierung: eingehend.sortierung,
            archiviert: eingehend.archiviert
        )
    }

    /// `standardKategorieID` und `symbol` reisen mit; `logo` bewusst **nicht**: Die Logodatei ist über
    /// `metadaten.id` adressiert (E-3), und die Kopie erhält per Konstruktion eine neue ID. Ein
    /// übernommener Deskriptor zeigte damit dauerhaft auf eine nicht existierende Datei – die Kopie
    /// fällt stattdessen auf das Ersatzsymbol zurück (E-7). Bytes für die Kopie mitzuschreiben wäre
    /// eine Dateioperation und gehört in den Import-Ablauf (E-9), nicht in diese reine Funktion.
    public static func beideBehalten(haendler eingehend: Haendler, heute: Kalendertag) throws(HaendlerFehler)
        -> Haendler
    {
        try Haendler(
            metadaten: .neuAngelegt(heute: heute),
            anzeigename: eingehend.anzeigename + namenssuffix,
            standardKategorieID: eingehend.standardKategorieID,
            symbol: eingehend.symbol,
            logo: nil,
            archiviert: eingehend.archiviert
        )
    }

    /// Die Kopie trägt bewusst **keine** Standardmarkierung: Zwei gleichzeitig markierte aktive Quellen
    /// wären ein Verstoß gegen I-5, und die Entscheidung, welche Quelle Standard ist, gehört zur
    /// ausdrücklichen Wahl (E-10), nicht zu einer Duplikatauflösung.
    public static func beideBehalten(zahlungsquelle eingehend: Zahlungsquelle, heute: Kalendertag)
        throws(ZahlungsquelleFehler) -> Zahlungsquelle
    {
        try Zahlungsquelle(
            metadaten: .neuAngelegt(heute: heute),
            name: eingehend.name + namenssuffix,
            symbol: eingehend.symbol,
            sortierung: eingehend.sortierung,
            istStandard: false,
            archiviert: eingehend.archiviert
        )
    }

    /// Notiz-Suffix statt Namenssuffix. Bei `nil`/leerer Notiz wird die Markierung selbst zur Notiz.
    ///
    /// Baut die Kopie über denselben In-Prozess-JSON-Rundlauf wie `AusgabeMapping.domaene(_ sd:)` in
    /// `AusgabenPersistenz` (dort nicht wiederverwendbar, da `AusgabenDomain` nicht von
    /// `AusgabenPersistenz` abhängen darf): `Ausgabe.init(from:)` verwendet bereits den nicht
    /// validierenden Bestandsdaten-Pfad, der die Zukunftsprüfung (F-02) nicht anwendet (K10 – dies ist
    /// die Rekonstruktion einer bereits bestehenden, importierten Ausgabe, keine frische
    /// Benutzereingabe).
    public static func beideBehalten(ausgabe eingehend: Ausgabe, heute: Kalendertag) throws -> Ausgabe {
        let getrimmteNotiz = eingehend.notiz?.trimmingCharacters(in: .whitespacesAndNewlines)
        let neueNotiz: String
        if let getrimmteNotiz, !getrimmteNotiz.isEmpty {
            neueNotiz = "\(getrimmteNotiz) \(notizMarkierung)"
        } else {
            neueNotiz = notizMarkierung
        }
        let rohdaten = AusgabeDuplikatRohdaten(
            metadaten: .neuAngelegt(heute: heute),
            betrag: eingehend.betrag,
            datum: eingehend.datum,
            kategorieID: eingehend.kategorieID,
            unterkategorieID: eingehend.unterkategorieID,
            haendlerID: eingehend.haendlerID,
            zahlungsquelleID: eingehend.zahlungsquelleID,
            notiz: neueNotiz,
            herkunft: eingehend.herkunft,
            geloeschtAm: eingehend.geloeschtAm
        )
        let kodiert = try JSONEncoder().encode(rohdaten)
        return try JSONDecoder().decode(Ausgabe.self, from: kodiert)
    }
}

/// Spiegelbild von `Ausgabe`s (privaten) `CodingKeys` – siehe Dokumentation von
/// `beideBehalten(ausgabe:heute:)` oben.
private struct AusgabeDuplikatRohdaten: Encodable {
    let metadaten: EntitaetsMetadaten
    let betrag: Geldbetrag
    let datum: Kalendertag
    let kategorieID: UUID
    let unterkategorieID: UUID?
    let haendlerID: UUID?
    let zahlungsquelleID: UUID?
    let notiz: String?
    let herkunft: Herkunft
    let geloeschtAm: Kalendertag?
}
