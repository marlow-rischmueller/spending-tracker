import Foundation

/// Das Ergebnis eines Exports: die Datei und die Logos, die nicht mitgesichert werden konnten
/// (P9.1 Schritt 8).
///
/// Die Fehler werden **mitgeliefert statt geworfen**: Ein fehlendes Logo darf die Sicherung des
/// Finanzbestands nicht verhindern – aber es darf auch nicht still übergangen werden, sonst hielte
/// die Person eine Sicherung für vollständig, die es nicht ist (E-4, I-10).
public struct ExportErgebnis: Sendable {
    public let datei: SicherungsDatei
    /// Händler, deren Logodatei fehlt oder deren Prüfsumme nicht zum Deskriptor passt.
    public let logoFehler: [LogoDateiFehler]

    public init(datei: SicherungsDatei, logoFehler: [LogoDateiFehler]) {
        self.datei = datei
        self.logoFehler = logoFehler
    }

    public var logosVollstaendig: Bool { logoFehler.isEmpty }
}

/// Baut eine vollständige `SicherungsDatei` aus dem aktuellen Bestand (F-21, ADR-007 §4.1).
///
/// Liest alle sechs Repository-Bestände vollständig – inklusive archivierter Stammdaten,
/// Papierkorb-Ausgaben und Grabsteinen. `UnterkategorieRepository` bietet bewusst kein eigenes
/// „alle()" (siehe dessen Dokumentation, `fuerKategorie(_:einschliesslichArchivierter:)` ist auf die
/// Verwaltungsansicht einer einzelnen Kategorie zugeschnitten) – der Export sammelt sie deshalb je
/// Kategorie ein.
///
/// Seit Formatversion 2 (P9.1 Schritt 8, E-4) werden zusätzlich die Händlerlogos gesichert. Die
/// Bytes werden **einmalig** über `HaendlerLogoSpeicher` gelesen, ausschließlich für Händler mit
/// Deskriptor, und landen in der eigenen Top-Level-Liste `haendlerLogos` – nie in den Händlerzeilen,
/// damit `HaendlerRepository.alle(...)` frei von Bilddaten bleibt (K14, T-35).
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
        haendlerLogoSpeicher: any HaendlerLogoSpeicher,
        appVersion: String,
        heute: Kalendertag
    ) async throws -> ExportErgebnis {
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

        var logos: [HaendlerLogoFassung] = []
        var logoFehler: [LogoDateiFehler] = []
        for einzelnerHaendler in haendler {
            guard let deskriptor = einzelnerHaendler.logo else { continue }
            do {
                let daten = try await haendlerLogoSpeicher.lesen(
                    haendlerID: einzelnerHaendler.metadaten.id, deskriptor: deskriptor)
                logos.append(
                    HaendlerLogoFassung(
                        haendlerID: einzelnerHaendler.metadaten.id, deskriptor: deskriptor, daten: daten)
                )
            } catch let fehler as LogoDateiFehler {
                // Gesammelt, nicht geworfen – siehe `ExportErgebnis`.
                logoFehler.append(fehler)
            }
        }

        let datei = SicherungsDatei(
            erstelltAm: heute,
            appVersion: appVersion,
            geraeteID: installationszustand.geraeteID,
            kategorien: kategorien,
            unterkategorien: unterkategorien,
            haendler: haendler,
            zahlungsquellen: zahlungsquellen,
            ausgaben: aktiveAusgaben + papierkorbAusgaben,
            ausgabenGrabsteine: grabsteine,
            haendlerLogos: logos
        )
        return ExportErgebnis(datei: datei, logoFehler: logoFehler)
    }
}
