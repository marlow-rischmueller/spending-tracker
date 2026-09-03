import AusgabenDomain
import Foundation

/// Gemeinsame Testdaten für die P6-Sicherung/Merge-Suiten.
func testTag(_ jahr: Int = 2026, _ monat: Int = 8, _ tag: Int = 1) throws -> Kalendertag {
    try Kalendertag(jahr: jahr, monat: monat, tag: tag)
}

func testFassungMetadaten(
    id: UUID = UUID(),
    revision: Int64,
    geraeteID: UUID,
    tag: Kalendertag
) throws -> EntitaetsMetadaten {
    try EntitaetsMetadaten(
        id: id,
        erstelltAm: tag,
        geaendertAm: tag,
        aenderungskennung: Aenderungskennung(revision: revision, geraeteID: geraeteID)
    )
}

func testKategorie(
    id: UUID = UUID(),
    name: String = "Lebensmittel",
    revision: Int64 = 1,
    geraeteID: UUID = UUID(),
    tag: Kalendertag,
    sortierung: Int = 0
) throws -> Kategorie {
    try Kategorie(
        metadaten: try testFassungMetadaten(id: id, revision: revision, geraeteID: geraeteID, tag: tag),
        name: name,
        sortierung: sortierung
    )
}

func testUnterkategorie(
    id: UUID = UUID(),
    elternKategorieID: UUID,
    name: String = "Supermarkt",
    revision: Int64 = 1,
    geraeteID: UUID = UUID(),
    tag: Kalendertag,
    sortierung: Int = 0
) throws -> Unterkategorie {
    try Unterkategorie(
        metadaten: try testFassungMetadaten(id: id, revision: revision, geraeteID: geraeteID, tag: tag),
        elternKategorieID: elternKategorieID,
        name: name,
        sortierung: sortierung
    )
}

func testHaendler(
    id: UUID = UUID(),
    anzeigename: String = "Edeka",
    revision: Int64 = 1,
    geraeteID: UUID = UUID(),
    tag: Kalendertag,
    standardKategorieID: UUID? = nil,
    symbol: String? = nil,
    logo: HaendlerLogo? = nil
) throws -> Haendler {
    try Haendler(
        metadaten: try testFassungMetadaten(id: id, revision: revision, geraeteID: geraeteID, tag: tag),
        anzeigename: anzeigename,
        standardKategorieID: standardKategorieID,
        symbol: symbol,
        logo: logo
    )
}

/// Vollständiger Logo-Deskriptor für Sicherungs-/Merge-Tests (P9.1, E-3). Feste Werte, damit ein
/// Vergleich „derselbe Deskriptor" aussagekräftig ist.
func testLogoDeskriptor(pruefsumme: String = "a1b2c3d4") -> HaendlerLogo {
    HaendlerLogo(format: "jpeg", kantenlaenge: 512, byteGroesse: 42_137, pruefsumme: pruefsumme)
}

func testZahlungsquelle(
    id: UUID = UUID(),
    name: String = "Bargeld",
    revision: Int64 = 1,
    geraeteID: UUID = UUID(),
    tag: Kalendertag,
    sortierung: Int = 0,
    istStandard: Bool = false,
    archiviert: Bool = false
) throws -> Zahlungsquelle {
    try Zahlungsquelle(
        metadaten: try testFassungMetadaten(id: id, revision: revision, geraeteID: geraeteID, tag: tag),
        name: name,
        sortierung: sortierung,
        istStandard: istStandard,
        archiviert: archiviert
    )
}

func testAusgabe(
    id: UUID = UUID(),
    betragCent: Int64 = 1000,
    datum: Kalendertag,
    revision: Int64 = 1,
    geraeteID: UUID = UUID(),
    metadatenTag: Kalendertag? = nil,
    kategorieID: UUID,
    unterkategorieID: UUID? = nil,
    haendlerID: UUID? = nil,
    zahlungsquelleID: UUID? = nil,
    notiz: String? = nil,
    geloeschtAm: Kalendertag? = nil
) throws -> Ausgabe {
    let mTag = metadatenTag ?? datum
    return try Ausgabe(
        metadaten: try testFassungMetadaten(id: id, revision: revision, geraeteID: geraeteID, tag: mTag),
        betrag: try Geldbetrag(cent: betragCent),
        datum: datum,
        heute: datum,
        kategorieID: kategorieID,
        unterkategorieID: unterkategorieID,
        haendlerID: haendlerID,
        zahlungsquelleID: zahlungsquelleID,
        notiz: notiz,
        geloeschtAm: geloeschtAm
    )
}

func testGrabstein(
    id: UUID = UUID(),
    revision: Int64 = 1,
    geraeteID: UUID = UUID()
) -> Grabstein {
    Grabstein(
        id: id, entitaetsTyp: .ausgabe, aenderungskennung: Aenderungskennung(revision: revision, geraeteID: geraeteID))
}
