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

    /// Nur für Tests (`@testable import`): Wenn gesetzt, schlägt der nächste
    /// `sichernMitRollback()`-Aufruf mit diesem Fehler fehl, statt `context.save()` überhaupt
    /// aufzurufen, und wird danach automatisch zurückgesetzt. Ein echter `ModelContext.save()`-
    /// Fehlschlag (voller Datenträger, SQLite-Beschädigung) lässt sich in einem Unit-Test nicht
    /// zuverlässig erzwingen; diese Injektion prüft stattdessen den Rollback-Pfad selbst –
    /// unabhängig vom tatsächlichen Auslöser eines Fehlschlags.
    ///
    /// **Wichtig für `sichernMitRollback()`:** Der Fehler muss innerhalb desselben `do`-Blocks wie
    /// `context.save()` geworfen werden, nicht davor. Ein separater `if`/`throw` vor dem `do`-Block
    /// (frühere Fassung) würde den produktiven `catch { context.rollback() }`-Zweig bei jedem
    /// injizierten Fehler umgehen – die Tests hätten dann nie den tatsächlichen Rollback-Code
    /// ausgeführt, sondern nur ein Duplikat davon (in Code-Review gefunden).
    var naechsterTestFehlerBeimSpeichern: (any Error)?

    /// Nur für Tests (`@testable import`): setzt `naechsterTestFehlerBeimSpeichern`. Eine eigene
    /// Methode statt einer direkten Zuweisung von außen, damit der Aufruf unabhängig davon
    /// funktioniert, ob Swift eine cross-Actor-Zuweisung an eine gespeicherte Eigenschaft syntaktisch
    /// zulässt.
    func setzeNaechstenTestFehlerBeimSpeichern(_ fehler: (any Error)?) {
        naechsterTestFehlerBeimSpeichern = fehler
    }

    /// Nur für Tests (`@testable import`): Anzahl der bisherigen `sichernMitRollback()`-Aufrufe,
    /// erfolgreich oder nicht. Belegt insbesondere, dass der allererste Schreibvorgang einer frischen
    /// Installation Entität und neu angelegte Installationszustand-Zeile in genau einem `save()`
    /// zusammenfasst (siehe `installationszustandZeile()`).
    private(set) var anzahlSpeichernAufrufe = 0

    public init(container: ModelContainer) {
        self.context = ModelContext(container)
    }

    // MARK: - Installationszustand (ADR-009 §4.2)

    /// Liefert die einzige Installationszustand-Zeile, legt bei Bedarf eine neue an (neue
    /// `geraeteID`, Zähler 0) – **speichert dabei aber nichts**. Für die Verwendung innerhalb eines
    /// umschließenden Schreibvorgangs (`metadatenFuerSchreiben(...)`, aufgerufen aus jeder
    /// `speichern(...)`-Methode): Die aufrufende Methode speichert ohnehin am Ende über
    /// `sichernMitRollback()`, wodurch Entität, Metadaten **und** eine gegebenenfalls neu angelegte
    /// Installationszustand-Zeile gemeinsam in genau einem `save()` landen – auch beim allerersten
    /// Schreibvorgang einer frischen Installation.
    ///
    /// `lesen()` und `schreiben(_:)` sind selbst keine größeren Schreibvorgänge, die das nachholen
    /// würden; sie rufen stattdessen `installationszustandZeileGespeichert()` auf, die diese
    /// Garantie zusätzlich selbst übernimmt. Ohne sie bliebe eine bei einem alleinstehenden
    /// `lesen()` neu erzeugte `geraeteID` nur unsichtbar im Kontext vorgehalten und ginge beim
    /// nächsten Prozessstart verloren – ein Bruch von `Installationszustand.geraeteID`s Zusicherung
    /// „stabile, beim ersten Start erzeugte Kennung".
    func installationszustandZeile() throws -> SDInstallationszustand {
        try fetchOderNeueInstallationszustandZeile().zeile
    }

    /// Wie `installationszustandZeile()`, garantiert aber zusätzlich, dass eine neu angelegte Zeile
    /// sofort gespeichert wird. Siehe Dokumentation dort für die Begründung der Unterscheidung.
    func installationszustandZeileGespeichert() throws -> SDInstallationszustand {
        let (zeile, istNeu) = try fetchOderNeueInstallationszustandZeile()
        if istNeu {
            try sichernMitRollback()
        }
        return zeile
    }

    private func fetchOderNeueInstallationszustandZeile() throws -> (zeile: SDInstallationszustand, istNeu: Bool) {
        var deskriptor = FetchDescriptor<SDInstallationszustand>()
        deskriptor.fetchLimit = 1
        if let vorhandene = try context.fetch(deskriptor).first {
            return (vorhandene, false)
        }
        let neue = SDInstallationszustand(id: UUID(), geraeteID: UUID(), lokalerZaehler: 0)
        context.insert(neue)
        return (neue, true)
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
        anzahlSpeichernAufrufe += 1
        do {
            if let fehler = naechsterTestFehlerBeimSpeichern {
                naechsterTestFehlerBeimSpeichern = nil
                throw fehler
            }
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
        let zeile = try installationszustandZeileGespeichert()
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
    /// Nicht `private`: Wird auch von `ImportSchreiber+SwiftDataSpeicher.swift` wiederverwendet
    /// (find-or-create beim Zusammenführen-Import, P6).
    func zeile(kategorieID id: UUID) throws -> SDKategorie? {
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

    /// Nicht `private`: Wird auch von `ErsteinrichtungAbschluss+SwiftDataSpeicher.swift`
    /// wiederverwendet, das mehrere Kategorien im selben `ModelContext` vorbereitet, bevor ein
    /// einzelnes `sichernMitRollback()` sie gemeinsam mit den Zahlungsquellen speichert.
    func neueLeereZeile(id: UUID) -> SDKategorie {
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
            archiviert: false,
            istAngeheftet: false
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
        // Seit `SchemaV6` (E-1) kann auch ein Händler auf eine Kategorie verweisen. Dieselbe Regel wie
        // für die beiden übrigen Verweise: „nur löschbar, solange kein einziger Verweis existiert"
        // (Doc 02). Archivieren bleibt erlaubt und macht den Händler lediglich
        // schnellzugriffs-untauglich.
        let referenziertVonHaendler = try zeileExistiert(
            FetchDescriptor<SDHaendler>(predicate: #Predicate { $0.standardKategorieID == kategorieID })
        )
        guard !referenziertVonAusgabe, !referenziertVonUnterkategorie, !referenziertVonHaendler else {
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
