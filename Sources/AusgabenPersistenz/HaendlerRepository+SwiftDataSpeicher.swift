import AusgabenDomain
import Foundation
import SwiftData

extension SwiftDataSpeicher: HaendlerRepository {
    /// Nicht `private`: Wird auch von `AusgabeErfassung+SwiftDataSpeicher.swift` genutzt, um vor der
    /// Neuanlage eines Händlers zu prüfen, dass dessen ID nicht bereits vergeben ist (`id` trägt aus
    /// CloudKit-Gründen bewusst kein `.unique`-Attribut, siehe `SchemaV3.swift`).
    func zeile(haendlerID id: UUID) throws -> SDHaendler? {
        var deskriptor = FetchDescriptor<SDHaendler>(predicate: #Predicate { $0.id == id })
        deskriptor.fetchLimit = 1
        return try context.fetch(deskriptor).first
    }

    public func finden(id: UUID) async throws -> Haendler? {
        try zeile(haendlerID: id).map(domaene)
    }

    @discardableResult
    public func speichern(_ haendler: Haendler, heute: Kalendertag) async throws -> Haendler {
        // Referentielle Integrität der Standardkategorie liegt in der Repository-Schicht, nicht in der
        // Datenbank (E-1, ADR-004 §4: kein harter Fremdschlüssel im Schema). Vor jeder Kontextmutation
        // geprüft, damit ein Verstoß den Installationszustand nicht berührt – dieselbe Reihenfolge wie
        // die Namensprüfung in `UnterkategorieRepository.speichern(_:heute:)`.
        if let standardKategorieID = haendler.standardKategorieID {
            guard try zeile(kategorieID: standardKategorieID) != nil else {
                throw HaendlerSpeichernFehler.standardKategorieUnbekannt
            }
        }

        let bestehendeZeile = try zeile(haendlerID: haendler.metadaten.id)
        let bestehendeMetadaten = try bestehendeZeile.map(leseMetadaten)
        do {
            let neueMetadaten = try metadatenFuerSchreiben(
                id: haendler.metadaten.id,
                bestehend: bestehendeMetadaten,
                heute: heute
            )
            let zielZeile = bestehendeZeile ?? neueLeereHaendlerZeile(id: haendler.metadaten.id)
            schreibeFachfelder(zielZeile, haendler)
            schreibeMetadaten(zielZeile, neueMetadaten)
            try sichernMitRollback()
            return haendler.mitMetadaten(neueMetadaten)
        } catch {
            context.rollback()
            throw error
        }
    }

    /// Nicht `private`: Wird auch von `AusgabeErfassung+SwiftDataSpeicher.swift` wiederverwendet, das
    /// einen neu eingetragenen Händler und die zugehörige Ausgabe gemeinsam in einer Transaktion
    /// schreibt (`neuerHaendler` dort ist stets eine Neuanlage, nie eine Aktualisierung).
    func neueLeereHaendlerZeile(id: UUID) -> SDHaendler {
        let neue = SDHaendler(
            id: id,
            erstelltAm: .distantPast,
            geaendertAm: .distantPast,
            revision: 0,
            geraeteID: UUID(),
            anzeigename: "",
            standardKategorieID: nil,
            symbol: nil,
            logoFormat: nil,
            logoKantenlaenge: nil,
            logoByteGroesse: nil,
            logoPruefsumme: nil,
            archiviert: false
        )
        context.insert(neue)
        return neue
    }

    public func alle(einschliesslichArchivierter: Bool) async throws -> [Haendler] {
        let alleZeilen = try context.fetch(FetchDescriptor<SDHaendler>())
        return
            try alleZeilen
            .filter { einschliesslichArchivierter || !$0.archiviert }
            .sorted {
                $0.anzeigename != $1.anzeigename ? $0.anzeigename < $1.anzeigename : $0.id.uuidString < $1.id.uuidString
            }
            .map(domaene)
    }

    public func vorschlaege(fuerEingabe text: String) async throws -> [Haendler] {
        let normalisierteEingabe = Haendler.normalisiert(text)
        let alleZeilen = try context.fetch(FetchDescriptor<SDHaendler>())
        return
            try alleZeilen
            .filter { !$0.archiviert && Haendler.normalisiert($0.anzeigename).contains(normalisierteEingabe) }
            .sorted {
                $0.anzeigename != $1.anzeigename ? $0.anzeigename < $1.anzeigename : $0.id.uuidString < $1.id.uuidString
            }
            .map(domaene)
    }

    public func loeschen(haendlerID: UUID) async throws {
        guard let zielZeile = try zeile(haendlerID: haendlerID) else { return }
        let referenziert = try zeileExistiert(
            FetchDescriptor<SDAusgabe>(predicate: #Predicate { $0.haendlerID == haendlerID })
        )
        guard !referenziert else { throw StammdatenLoeschFehler.nochReferenziert }
        context.delete(zielZeile)
        try sichernMitRollback()
    }
}
