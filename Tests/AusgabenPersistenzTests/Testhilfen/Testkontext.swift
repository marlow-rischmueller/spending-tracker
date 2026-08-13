import AusgabenDomain
import AusgabenPersistenz
import Foundation

/// Baut einen frischen `SwiftDataSpeicher` gegen einen leeren In-Memory-Container (ADR-003 §6).
func neuerSpeicher() throws -> SwiftDataSpeicher {
    let container = try AusgabenModelContainer.erzeugeInMemory()
    return SwiftDataSpeicher(container: container)
}

func testMetadaten(id: UUID = UUID(), tag: Kalendertag) throws -> EntitaetsMetadaten {
    try EntitaetsMetadaten(
        id: id,
        erstelltAm: tag,
        geaendertAm: tag,
        aenderungskennung: Aenderungskennung(revision: 0, geraeteID: UUID())
    )
}
