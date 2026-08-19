import Foundation

/// Baut eine vollständige `SicherungsDatei` aus dem aktuellen Bestand (F-21, ADR-007 §4.1).
///
/// Liest alle sechs Repository-Bestände vollständig – inklusive archivierter Stammdaten,
/// Papierkorb-Ausgaben und Grabsteinen. `UnterkategorieRepository` bietet bewusst kein eigenes
/// „alle()" (siehe dessen Dokumentation, `fuerKategorie(_:einschliesslichArchivierter:)` ist auf die
/// Verwaltungsansicht einer einzelnen Kategorie zugeschnitten) – der Export sammelt sie deshalb je
/// Kategorie ein.
public struct ExportErzeugung: Sendable {
    public init() {}

    public func erzeugen(
        kategorieRepository: any KategorieRepository,
        unterkategorieRepository: any UnterkategorieRepository,
        haendlerRepository: any HaendlerRepository,
        zahlungsquelleRepository: any ZahlungsquelleRepository,
        ausgabeRepository: any AusgabeRepository,
        grabsteinRepository: any GrabsteinRepository,
        installationszustandSpeicher: any InstallationszustandSpeicher,
        appVersion: String,
        heute: Kalendertag
    ) async throws -> SicherungsDatei {
        let kategorien = try await kategorieRepository.alle(einschliesslichArchivierter: true)

        var unterkategorien: [Unterkategorie] = []
        for kategorie in kategorien {
            unterkategorien +=
                try await unterkategorieRepository.fuerKategorie(
                    kategorie.metadaten.id,
                    einschliesslichArchivierter: true
                )
        }

        let haendler = try await haendlerRepository.alle(einschliesslichArchivierter: true)
        let zahlungsquellen = try await zahlungsquelleRepository.alle(einschliesslichArchivierter: true)

        let aktiveAusgaben = try await ausgabeRepository.suchen(AusgabenFilter(nurPapierkorb: false))
        let papierkorbAusgaben = try await ausgabeRepository.suchen(AusgabenFilter(nurPapierkorb: true))

        let grabsteine = try await grabsteinRepository.alle()
        let installationszustand = try await installationszustandSpeicher.lesen()

        return SicherungsDatei(
            erstelltAm: heute,
            appVersion: appVersion,
            geraeteID: installationszustand.geraeteID,
            kategorien: kategorien,
            unterkategorien: unterkategorien,
            haendler: haendler,
            zahlungsquellen: zahlungsquellen,
            ausgaben: aktiveAusgaben + papierkorbAusgaben,
            ausgabenGrabsteine: grabsteine
        )
    }
}
