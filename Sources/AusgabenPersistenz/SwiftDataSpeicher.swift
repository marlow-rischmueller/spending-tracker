import AusgabenDomain
import Foundation
import SwiftData

/// SwiftData-Umsetzung aller fünf Repository-Protokolle sowie `InstallationszustandSpeicher`
/// (ADR-003, ADR-009). Ein einzelner Actor hält genau einen `ModelContext` – analog zum
/// `SpeicherFake` aus dem Vorpaket zu P3, aber gegen einen echten SwiftData-`ModelContainer` statt
/// gegen In-Memory-Dictionaries.
///
/// **Atomarität von Entität und Installationszustand (verbindliche Anforderung aus
/// `docs/architecture/repository-vertraege.md`):** Jede schreibende Methode mutiert die betroffene
/// Entitätszeile **und** die `SDInstallationszustand`-Zeile im selben `ModelContext`, bevor genau
/// einmal `context.save()` aufgerufen wird. Schlägt `save()` fehl, macht `context.rollback()` beide
/// Änderungen gemeinsam rückgängig. Fachliche Validierungsfehler (z. B. doppelter Unterkategorie-Name,
/// noch referenzierte Stammdaten) werden vor jeder Kontextmutation geprüft, sodass sie den
/// Installationszustand gar nicht erst berühren.
public actor SwiftDataSpeicher {
    let context: ModelContext

    public init(container: ModelContainer) {
        self.context = ModelContext(container)
    }

    // MARK: - Installationszustand (ADR-009 §4.2)

    /// Liefert die einzige Installationszustand-Zeile, oder legt bei der allerersten Ausführung eine
    /// neue an (neue `geraeteID`, Zähler 0) – siehe `InstallationszustandSpeicher.lesen()`.
    func installationszustandZeile() throws -> SDInstallationszustand {
        var deskriptor = FetchDescriptor<SDInstallationszustand>()
        deskriptor.fetchLimit = 1
        if let vorhandene = try context.fetch(deskriptor).first {
            return vorhandene
        }
        let neue = SDInstallationszustand(id: UUID(), geraeteID: UUID(), lokalerZaehler: 0)
        context.insert(neue)
        try sichernMitRollback()
        return neue
    }

    /// Ruft `context.save()` auf und macht bei einem Fehlschlag alle noch nicht gespeicherten
    /// Kontextänderungen rückgängig, bevor der Fehler weitergereicht wird.
    ///
    /// Notwendig, weil `SwiftDataSpeicher` genau einen `ModelContext` über alle sechs Protokolle
    /// hinweg teilt: Ohne diesen Rollback würde ein fehlgeschlagenes `save()` (z. B. bei
    /// `loeschen(...)`) die bereits vorgenommene Kontextmutation (`context.delete(...)`) als
    /// „pending change" im Kontext zurücklassen. Der ursprüngliche Aufrufer hat einen Fehler erhalten
    /// und hält die Änderung für nicht erfolgt – trotzdem würde sie beim nächsten erfolgreichen
    /// `save()` eines völlig anderen, unabhängigen Aufrufs unbeabsichtigt mitcommittet.
    func sichernMitRollback() throws {
        do {
            try context.save()
        } catch {
            context.rollback()
            throw error
        }
    }

    /// Vergibt eine neue Änderungskennung für eine lokale fachliche Änderung und schreibt den
    /// erhöhten `lokalerZaehler` in dieselbe (noch nicht gespeicherte) Installationszustand-Zeile.
    /// Aufrufer müssen dies innerhalb desselben `do`/`catch`-Blocks wie die anschließende
    /// Entitätsmutation und `context.save()` aufrufen, damit ein Fehlschlag beides gemeinsam
    /// zurückrollt (siehe Typdokumentation).
    func metadatenFuerSchreiben(
        id: UUID,
        bestehend: EntitaetsMetadaten?,
        heute: Kalendertag
    ) throws -> EntitaetsMetadaten {
        let zeile = try installationszustandZeile()
        var zustand = Installationszustand(geraeteID: zeile.geraeteID, lokalerZaehler: zeile.lokalerZaehler)
        let neueMetadaten = try Aenderungskennungsvergabe.metadatenFuerSchreiben(
            id: id,
            bestehend: bestehend,
            heute: heute,
            installationszustand: &zustand
        )
        zeile.lokalerZaehler = zustand.lokalerZaehler
        return neueMetadaten
    }
}

extension SwiftDataSpeicher: InstallationszustandSpeicher {
    public func lesen() async throws -> Installationszustand {
        let zeile = try installationszustandZeile()
        return Installationszustand(geraeteID: zeile.geraeteID, lokalerZaehler: zeile.lokalerZaehler)
    }

    public func schreiben(_ zustand: Installationszustand) async throws {
        let zeile = try installationszustandZeile()
        zeile.geraeteID = zustand.geraeteID
        zeile.lokalerZaehler = zustand.lokalerZaehler
        try sichernMitRollback()
    }
}

// MARK: - KategorieRepository

extension SwiftDataSpeicher: KategorieRepository {
    private func zeile(kategorieID id: UUID) throws -> SDKategorie? {
        var deskriptor = FetchDescriptor<SDKategorie>(predicate: #Predicate { $0.id == id })
        deskriptor.fetchLimit = 1
        return try context.fetch(deskriptor).first
    }

    public func finden(id: UUID) async throws -> Kategorie? {
        try zeile(kategorieID: id).map(domaene)
    }

    @discardableResult
    public func speichern(_ kategorie: Kategorie, heute: Kalendertag) async throws -> Kategorie {
        let bestehendeZeile = try zeile(kategorieID: kategorie.metadaten.id)
        let bestehendeMetadaten = try bestehendeZeile.map(leseMetadaten)
        do {
            let neueMetadaten = try metadatenFuerSchreiben(
                id: kategorie.metadaten.id,
                bestehend: bestehendeMetadaten,
                heute: heute
            )
            let zielZeile = bestehendeZeile ?? neueLeereZeile(id: kategorie.metadaten.id)
            schreibeFachfelder(zielZeile, kategorie)
            schreibeMetadaten(zielZeile, neueMetadaten)
            try sichernMitRollback()
            return kategorie.mitMetadaten(neueMetadaten)
        } catch {
            context.rollback()
            throw error
        }
    }

    private func neueLeereZeile(id: UUID) -> SDKategorie {
        let neue = SDKategorie(
            id: id,
            erstelltAm: .distantPast,
            geaendertAm: .distantPast,
            revision: 0,
            geraeteID: UUID(),
            name: "",
            symbol: nil,
            farbe: nil,
            sortierung: 0,
            istSystemkategorie: false,
            archiviert: false
        )
        context.insert(neue)
        return neue
    }

    public func alle(einschliesslichArchivierter: Bool) async throws -> [Kategorie] {
        let alleZeilen = try context.fetch(FetchDescriptor<SDKategorie>())
        return
            try alleZeilen
            .filter { einschliesslichArchivierter || !$0.archiviert }
            .sorted {
                $0.sortierung != $1.sortierung ? $0.sortierung < $1.sortierung : $0.id.uuidString < $1.id.uuidString
            }
            .map(domaene)
    }

    public func loeschen(kategorieID: UUID) async throws {
        guard let zielZeile = try zeile(kategorieID: kategorieID) else { return }
        let referenziertVonAusgabe = try zeileExistiert(
            FetchDescriptor<SDAusgabe>(predicate: #Predicate { $0.kategorieID == kategorieID })
        )
        let referenziertVonUnterkategorie = try zeileExistiert(
            FetchDescriptor<SDUnterkategorie>(predicate: #Predicate { $0.elternKategorieID == kategorieID })
        )
        guard !referenziertVonAusgabe, !referenziertVonUnterkategorie else {
            throw StammdatenLoeschFehler.nochReferenziert
        }
        context.delete(zielZeile)
        try sichernMitRollback()
    }
}

extension SwiftDataSpeicher {
    /// Prüft platzsparend, ob mindestens ein Treffer für `deskriptor` existiert, ohne alle Treffer zu
    /// laden (`fetchLimit = 1` genügt für eine reine Existenzprüfung). Gemeinsam für alle
    /// Referenzprüfungen der `loeschen(...)`-Methoden verwendet.
    func zeileExistiert<T: PersistentModel>(_ deskriptor: FetchDescriptor<T>) throws -> Bool {
        var deskriptor = deskriptor
        deskriptor.fetchLimit = 1
        return try context.fetch(deskriptor).isEmpty == false
    }
}
