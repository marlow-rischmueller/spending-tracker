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

    /// **Alle** Fachfelder der eingehenden Fassung reisen mit, einschließlich `logo`.
    ///
    /// Der Logo-Deskriptor wird ausdrücklich **nicht** verworfen, obwohl die Logodatei über
    /// `metadaten.id` adressiert ist (E-3) und die Kopie per Konstruktion eine neue ID erhält. E-7 legt
    /// fest: „Insbesondere wird ein `logo`-Deskriptor ohne passende Datei **nicht** stillschweigend auf
    /// `nil` gesetzt: Genau dieser Deskriptor ist der Anker, an dem ein erneuter Import die Datei
    /// wiederherstellen kann." Ein Duplikat ohne Deskriptor wäre nach I-10 ein stiller Verlust: Der
    /// P4-Abgleich (E-9) iteriert über Händler **mit** Deskriptor, würde die Kopie also nie benennen,
    /// und ein erneuter Import derselben Sicherung könnte nichts reparieren – er erzeugte lediglich ein
    /// weiteres Duplikat mit wiederum neuer UUID. Die `pruefsumme` ist zudem der einzige Anker, über den
    /// der spätere Ablauf die passenden Bytes überhaupt zuordnen kann: Der
    /// `ZusammenfuehrungsSchreibplan` führt Duplikate ohne Rückverweis auf ihre Quellfassung.
    ///
    /// **Abgrenzung.** Diese reine Funktion kopiert keine Bytes. Die Zuordnung und Ablage der Datei
    /// unter der neuen Händler-ID gehört in den Vier-Phasen-Import-Ablauf (E-9) und damit in Schritt 7/8.
    /// Bis dahin trägt die Kopie einen Deskriptor ohne Datei – ein nach E-9 wohldefinierter Zustand,
    /// für den der **sichtbare** Fehlerzustand (Fallbackkette E-7, Hinweis „Logo nicht lesbar" in der
    /// Händlerverwaltung) allerdings erst mit Schritt 7 entsteht. Bis dahin ist der Deskriptor stumm,
    /// aber erhalten – und genau das ist gegenüber dem Verwerfen die reparierbare Variante.
    ///
    /// I-4 bleibt gewahrt, weil `eingehend` bereits über den validierenden Initialisierer entstanden ist
    /// und `symbol`/`logo` dort nie gleichzeitig gesetzt sein können.
    public static func beideBehalten(haendler eingehend: Haendler, heute: Kalendertag) throws(HaendlerFehler)
        -> Haendler
    {
        try Haendler(
            metadaten: .neuAngelegt(heute: heute),
            anzeigename: eingehend.anzeigename + namenssuffix,
            standardKategorieID: eingehend.standardKategorieID,
            symbol: eingehend.symbol,
            logo: eingehend.logo,
            archiviert: eingehend.archiviert
        )
    }

    /// Die Kopie trägt bewusst **keine** Standardmarkierung – begründet aus der Neuanlage-Semantik von
    /// E-10 Regel 2: „Das Anlegen einer Zahlungsquelle setzt niemals selbst eine Standardmarkierung."
    /// Ein „beide behalten"-Duplikat ist per Konstruktion eine **neu entstehende lokale** Quelle
    /// (`.neuAngelegt(heute:)`, neue UUID), keine fortgeführte fremde Fassung – für sie gilt die Regel
    /// unmittelbar.
    ///
    /// Der zunächst naheliegende Verweis auf I-5 („höchstens eine aktive Quelle trägt die Markierung")
    /// trägt nur einen Teil der Fälle: Wäre die lokale Quelle unmarkiert und nur die eingehende
    /// markiert, entstünde durch eine Übernahme genau **eine** Markierung und damit kein I-5-Verstoß.
    /// Die Neuanlage-Semantik ist deshalb die tragfähige Begründung, I-5 nur die zusätzliche Absicherung.
    ///
    /// **Sichtbarkeit (seit Schritt 4 hergestellt).** E-10 verlangt für die Import-Normalisierung: „Die
    /// Wirkungsübersicht weist eine dadurch verworfene Markierung aus, damit der Wechsel nicht still
    /// geschieht." Dieselbe Sichtbarkeit gilt für die hier verworfene Markierung – und sie braucht einen
    /// **eigenen** Ausweis: Die Normalisierung sieht diesen Fall nicht, weil das Duplikat die Markierung
    /// gar nicht erst erhält. `StandardquellenWirkung.verworfenDurchDuplikat` führt ihn deshalb getrennt,
    /// und `ImportAnsicht` zeigt ihn vor der finalen Bestätigung an. Die Darstellung wurde bewusst
    /// gemeinsam mit der Normalisierung in Schritt 4 eingeführt statt erst in Schritt 8: Andernfalls
    /// verwürfe Schritt 4 eine Markierung, ohne dass es jemand sehen könnte.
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
