import AusgabenDomain
import Foundation

/// Gemeinsame Testdaten für die Entitäten-Suiten: eine gültige `EntitaetsMetadaten`-Instanz mit
/// sinnvollen Vorgabewerten, um nicht in jedem einzelnen Testfall alle vier Felder erneut aufbauen zu
/// müssen. Als `throws`-Funktion statt mit `try!` in Default-Parametern, da `NeverUseForceTry` auch
/// für `Tests/` gilt (`scripts/pruefen.sh`, Formatprüfung).
func testMetadaten(
    revision: Int64 = 1,
    geraeteID: UUID = UUID()
) throws -> EntitaetsMetadaten {
    let tag = try Kalendertag(jahr: 2026, monat: 1, tag: 1)
    return try EntitaetsMetadaten(
        id: UUID(),
        erstelltAm: tag,
        geaendertAm: tag,
        aenderungskennung: Aenderungskennung(revision: revision, geraeteID: geraeteID)
    )
}
