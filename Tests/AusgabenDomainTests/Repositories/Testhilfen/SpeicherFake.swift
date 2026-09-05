import AusgabenDomain
import Foundation

/// Reiner Test-Doppelgänger für die Vertragstests dieses Pakets – **keine Produktivimplementierung**.
/// Die echte SwiftData-Umsetzung der Repository-Protokolle entsteht in `AusgabenPersistenz` (P3,
/// ADR-003). Dieser Fake existiert ausschließlich, um zu belegen, dass die Protokolle aus
/// `Sources/AusgabenDomain/Repositories/` tatsächlich implementierbar sind und sich so verhalten, wie
/// es die zugehörigen ADRs verlangen (Vergabe der Änderungskennung, Referenzprüfung beim Löschen,
/// Namenseindeutigkeit, Filterung).
///
/// Ein einzelner Actor hält alle fünf Entitätsbestände und den Installationszustand zusammen, weil
/// auch eine reale SwiftData-Implementierung in einem gemeinsamen Kontext arbeitet – insbesondere die
/// Volltextsuche über Händlernamen in `AusgabeRepository.suchen` braucht eine gemeinsame Sicht auf
/// Ausgaben und Händler.
actor SpeicherFake {
    private var installationszustand: Installationszustand
    private var ausgaben: [UUID: Ausgabe] = [:]
    private var kategorien: [UUID: Kategorie] = [:]
    private var unterkategorien: [UUID: Unterkategorie] = [:]
    private var haendlerBestand: [UUID: Haendler] = [:]
    private var zahlungsquellen: [UUID: Zahlungsquelle] = [:]
    private var grabsteine: [UUID: Grabstein] = [:]

    /// Für Tests, die einen fehlschlagenden Einzeltreffer innerhalb einer Sammel-Bereinigung
    /// simulieren wollen (`PapierkorbBereinigungTests`): Wenn gesetzt, schlägt
    /// `endgueltigLoeschen(ausgabeID:heute:)` für genau diese ID einmalig fehl.
    private var naechsterFehlerBeiEndgueltigLoeschen: UUID?

    func setzeNaechstenFehlerBeiEndgueltigLoeschen(_ id: UUID?) {
        naechsterFehlerBeiEndgueltigLoeschen = id
    }

    init(geraeteID: UUID = UUID()) {
        self.installationszustand = Installationszustand(geraeteID: geraeteID)
    }

    /// Für Tests, die den Installationszustand direkt prüfen wollen (z. B. den Zähler nach mehreren
    /// Schreibvorgängen).
    func aktuellerInstallationszustand() -> Installationszustand {
        installationszustand
    }

    // MARK: - Gemeinsame Vergabe der Metadaten (ADR-009 §4.3)

    private func vorbereitetZumSchreiben<Entitaet: EntitaetMitMetadaten>(
        _ entitaet: Entitaet,
        heute: Kalendertag,
        bestehend: Entitaet?
    ) throws -> Entitaet {
        let neueMetadaten = try Aenderungskennungsvergabe.metadatenFuerSchreiben(
            id: entitaet.metadaten.id,
            bestehend: bestehend?.metadaten,
            heute: heute,
            installationszustand: &installationszustand
        )
        return entitaet.mitMetadaten(neueMetadaten)
    }
}

// MARK: - InstallationszustandSpeicher

extension SpeicherFake: InstallationszustandSpeicher {
    func lesen() async throws -> Installationszustand {
        installationszustand
    }

    func schreiben(_ zustand: Installationszustand) async throws {
        installationszustand = zustand
    }
}

// MARK: - KategorieRepository

extension SpeicherFake: KategorieRepository {
    func finden(id: UUID) async throws -> Kategorie? {
        kategorien[id]
    }

    @discardableResult
    func speichern(_ entitaet: Kategorie, heute: Kalendertag) async throws -> Kategorie {
        let ergebnis = try vorbereitetZumSchreiben(
            entitaet,
            heute: heute,
            bestehend: kategorien[entitaet.metadaten.id]
        )
        kategorien[ergebnis.metadaten.id] = ergebnis
        return ergebnis
    }

    func alle(einschliesslichArchivierter: Bool) async throws -> [Kategorie] {
        kategorien.values
            .filter { einschliesslichArchivierter || !$0.archiviert }
            .sorted { $0.sortierung < $1.sortierung }
    }

    /// Seit P9.1 (E-1) zählt auch ein Händler mit dieser `standardKategorieID` als Verweis – wie in der
    /// SwiftData-Umsetzung, damit der Vertragstest beide Implementierungen gleich prüft.
    func loeschen(kategorieID: UUID) async throws {
        let referenziert =
            ausgaben.values.contains { $0.kategorieID == kategorieID }
            || unterkategorien.values.contains { $0.elternKategorieID == kategorieID }
            || haendlerBestand.values.contains { $0.standardKategorieID == kategorieID }
        guard !referenziert else { throw StammdatenLoeschFehler.nochReferenziert }
        kategorien.removeValue(forKey: kategorieID)
    }
}

// MARK: - UnterkategorieRepository

extension SpeicherFake: UnterkategorieRepository {
    func finden(id: UUID) async throws -> Unterkategorie? {
        unterkategorien[id]
    }

    @discardableResult
    func speichern(_ entitaet: Unterkategorie, heute: Kalendertag) async throws -> Unterkategorie {
        let dupliziert = unterkategorien.values.contains {
            $0.metadaten.id != entitaet.metadaten.id && $0.elternKategorieID == entitaet.elternKategorieID
                && $0.name.caseInsensitiveCompare(entitaet.name) == .orderedSame
        }
        guard !dupliziert else { throw UnterkategorieSpeichernFehler.nameBereitsVergeben }
        let ergebnis = try vorbereitetZumSchreiben(
            entitaet,
            heute: heute,
            bestehend: unterkategorien[entitaet.metadaten.id]
        )
        unterkategorien[ergebnis.metadaten.id] = ergebnis
        return ergebnis
    }

    func fuerKategorie(_ kategorieID: UUID, einschliesslichArchivierter: Bool) async throws -> [Unterkategorie] {
        unterkategorien.values
            .filter { $0.elternKategorieID == kategorieID && (einschliesslichArchivierter || !$0.archiviert) }
            .sorted { $0.sortierung < $1.sortierung }
    }

    func loeschen(unterkategorieID: UUID) async throws {
        let referenziert = ausgaben.values.contains { $0.unterkategorieID == unterkategorieID }
        guard !referenziert else { throw StammdatenLoeschFehler.nochReferenziert }
        unterkategorien.removeValue(forKey: unterkategorieID)
    }
}

// MARK: - HaendlerRepository

extension SpeicherFake: HaendlerRepository {
    func finden(id: UUID) async throws -> Haendler? {
        haendlerBestand[id]
    }

    /// Prüft die `standardKategorieID` vor jeder Zustandsänderung – dieselbe Zusicherung wie in der
    /// SwiftData-Umsetzung (P9.1, E-1). Der Fake muss sie mittragen, sonst prüfte der Vertragstest eine
    /// Zusicherung, die nur eine der beiden Implementierungen leistet.
    @discardableResult
    func speichern(_ entitaet: Haendler, heute: Kalendertag) async throws -> Haendler {
        if let standardKategorieID = entitaet.standardKategorieID {
            guard kategorien[standardKategorieID] != nil else {
                throw HaendlerSpeichernFehler.standardKategorieUnbekannt
            }
        }
        let ergebnis = try vorbereitetZumSchreiben(
            entitaet,
            heute: heute,
            bestehend: haendlerBestand[entitaet.metadaten.id]
        )
        haendlerBestand[ergebnis.metadaten.id] = ergebnis
        return ergebnis
    }

    func alle(einschliesslichArchivierter: Bool) async throws -> [Haendler] {
        haendlerBestand.values
            .filter { einschliesslichArchivierter || !$0.archiviert }
            .sorted { $0.anzeigename < $1.anzeigename }
    }

    func vorschlaege(fuerEingabe text: String) async throws -> [Haendler] {
        let normalisierteEingabe = Haendler.normalisiert(text)
        return
            haendlerBestand.values
            .filter { !$0.archiviert && $0.normalisierterSuchwert().contains(normalisierteEingabe) }
            .sorted { $0.anzeigename < $1.anzeigename }
    }

    func loeschen(haendlerID: UUID) async throws {
        let referenziert = ausgaben.values.contains { $0.haendlerID == haendlerID }
        guard !referenziert else { throw StammdatenLoeschFehler.nochReferenziert }
        haendlerBestand.removeValue(forKey: haendlerID)
    }
}

// MARK: - ZahlungsquelleRepository

extension SpeicherFake: ZahlungsquelleRepository {
    func finden(id: UUID) async throws -> Zahlungsquelle? {
        zahlungsquellen[id]
    }

    /// Spiegelt die E-10-Zusicherung der SwiftData-Umsetzung: `istStandard` ist über diesen Pfad nicht
    /// änderbar – der gespeicherte Wert gewinnt, eine archivierte Fassung verliert die Markierung.
    /// Ohne diese Nachbildung würde der Vertragstest gegen den Fake eine Zusicherung bestätigen, die
    /// nur die echte Implementierung leistet.
    @discardableResult
    func speichern(_ entitaet: Zahlungsquelle, heute: Kalendertag) async throws -> Zahlungsquelle {
        let bestehende = zahlungsquellen[entitaet.metadaten.id]
        let wirksameMarkierung = (bestehende?.istStandard ?? false) && !entitaet.archiviert
        let ergebnis = try vorbereitetZumSchreiben(
            try Zahlungsquelle(
                metadaten: entitaet.metadaten,
                name: entitaet.name,
                symbol: entitaet.symbol,
                sortierung: entitaet.sortierung,
                istStandard: wirksameMarkierung,
                archiviert: entitaet.archiviert
            ),
            heute: heute,
            bestehend: bestehende
        )
        zahlungsquellen[ergebnis.metadaten.id] = ergebnis
        return ergebnis
    }

    func alle(einschliesslichArchivierter: Bool) async throws -> [Zahlungsquelle] {
        zahlungsquellen.values
            .filter { einschliesslichArchivierter || !$0.archiviert }
            .sorted { $0.sortierung < $1.sortierung }
    }

    func loeschen(zahlungsquelleID: UUID) async throws {
        let referenziert = ausgaben.values.contains { $0.zahlungsquelleID == zahlungsquelleID }
        guard !referenziert else { throw StammdatenLoeschFehler.nochReferenziert }
        zahlungsquellen.removeValue(forKey: zahlungsquelleID)
    }

    /// Wie die SwiftData-Umsetzung: Vorbedingungen zuerst, danach genau ein Durchlauf über **alle**
    /// Quellen. Der Fake modelliert bewusst keine Transaktionsgrenze (dafür gibt es die
    /// Fehlerinjektionstests gegen `SwiftDataSpeicher`), wohl aber dieselbe Prüf- und
    /// Metadatensemantik: unveränderte Quellen bleiben unberührt, jede geänderte Quelle erhält genau
    /// **eine** neue Änderungskennung, und keine `Ausgabe` wird angefasst (I-1a).
    func standardZahlungsquelleSetzen(id: UUID?, heute: Kalendertag) async throws {
        if let id {
            guard let ziel = zahlungsquellen[id] else { throw ZahlungsquelleStandardFehler.zahlungsquelleUnbekannt }
            guard !ziel.archiviert else { throw ZahlungsquelleStandardFehler.zahlungsquelleArchiviert }
        }
        try zustandSchreiben(archivieren: nil, markieren: id, heute: heute)
    }

    func archivierenMitStandardwechsel(id: UUID, neuerStandard: UUID?, heute: Kalendertag) async throws {
        guard zahlungsquellen[id] != nil else { throw ZahlungsquelleStandardFehler.zahlungsquelleUnbekannt }
        if let neuerStandard {
            guard neuerStandard != id else { throw ZahlungsquelleStandardFehler.zahlungsquelleArchiviert }
            guard let ziel = zahlungsquellen[neuerStandard] else {
                throw ZahlungsquelleStandardFehler.zahlungsquelleUnbekannt
            }
            guard !ziel.archiviert else { throw ZahlungsquelleStandardFehler.zahlungsquelleArchiviert }
        }
        try zustandSchreiben(archivieren: id, markieren: neuerStandard, heute: heute)
    }

    /// Gemeinsamer Schreibdurchlauf beider Standardquellen-Verträge – dieselbe Struktur wie die eine
    /// Schleife der SwiftData-Umsetzung, damit eine Quelle, die zugleich archiviert wird und ihre
    /// Markierung verliert, auch hier genau eine neue Änderungskennung erhält statt zwei.
    private func zustandSchreiben(archivieren: UUID?, markieren: UUID?, heute: Kalendertag) throws {
        for (quellenID, quelle) in zahlungsquellen {
            let sollArchiviert = quelle.archiviert || quellenID == archivieren
            let sollMarkiert = quellenID == markieren
            guard quelle.archiviert != sollArchiviert || quelle.istStandard != sollMarkiert else { continue }
            let geaendert = try Zahlungsquelle(
                metadaten: quelle.metadaten,
                name: quelle.name,
                symbol: quelle.symbol,
                sortierung: quelle.sortierung,
                istStandard: sollMarkiert,
                archiviert: sollArchiviert
            )
            zahlungsquellen[quellenID] = try vorbereitetZumSchreiben(geaendert, heute: heute, bestehend: quelle)
        }
    }
}

// MARK: - ErsteinrichtungAbschluss

extension SpeicherFake: ErsteinrichtungAbschluss {
    /// Kein eigenes Rollback-Verhalten nötig: Dieser Fake modelliert weder einen fehlschlagenden
    /// Speichervorgang noch eine Transaktionsgrenze (dafür gibt es die echte SwiftData-Umsetzung samt
    /// Fehlerinjektion in `AusgabenPersistenzTests`). Hier genügt die reine Orchestrierungslogik –
    /// dieselbe sequenzielle Metadatenvergabe wie bei jedem einzelnen `speichern(_:heute:)`. Der Guard
    /// unten spiegelt nur die **Form** der Idempotenzprüfung aus dem echten `SwiftDataSpeicher` – anders
    /// als dort stehen hier `await`-Aufrufe (die `speichern(...)`-Schleifen) danach, sodass dieser Fake
    /// **nicht** dieselbe Reentrancy-Zusicherung gegen einen zeitgleichen zweiten Aufruf leistet. Für die
    /// reine Orchestrierungslogik dieser Suite ohne Nebenläufigkeit ist das ausreichend; die
    /// Zusicherung selbst prüft `testGleichzeitigeAufrufeVerhindernDoppeltenBestand` in
    /// `ErsteinrichtungAbschlussPersistenzTests.swift` gegen die echte SwiftData-Umsetzung.
    @discardableResult
    func abschliessen(
        kategorien: [Kategorie], zahlungsquellen neueZahlungsquellen: [Zahlungsquelle], heute: Kalendertag
    )
        async throws -> Bool
    {
        guard self.kategorien.isEmpty else { return false }
        for kategorie in kategorien {
            _ = try await speichern(kategorie, heute: heute)
        }
        // Bewusst **nicht** über `speichern(_:heute:)`: Dieser Pfad legt ausschließlich neue Zeilen an
        // (siehe Typdokumentation von `ErsteinrichtungAbschluss`) und übernimmt `istStandard` deshalb
        // wie die echte `ErsteinrichtungAbschluss+SwiftDataSpeicher`-Umsetzung unverändert aus der
        // übergebenen Fassung – `speichern(_:heute:)` würde die Markierung einer neuen Zeile hier sonst
        // immer auf `false` zurücksetzen (E-10 Regel 2/3) und „Bar“ könnte über diesen Fake nie markiert
        // ankommen (P9.1 Schritt 5).
        for zahlungsquelle in neueZahlungsquellen {
            zahlungsquellen[zahlungsquelle.metadaten.id] = try vorbereitetZumSchreiben(
                zahlungsquelle,
                heute: heute,
                bestehend: nil
            )
        }
        return true
    }
}

// MARK: - AusgabeRepository

extension SpeicherFake: AusgabeRepository {
    func finden(id: UUID) async throws -> Ausgabe? {
        ausgaben[id]
    }

    @discardableResult
    func speichern(_ entitaet: Ausgabe, heute: Kalendertag) async throws -> Ausgabe {
        let ergebnis = try vorbereitetZumSchreiben(
            entitaet,
            heute: heute,
            bestehend: ausgaben[entitaet.metadaten.id]
        )
        ausgaben[ergebnis.metadaten.id] = ergebnis
        return ergebnis
    }

    /// Gemeinsame Filterkette für `suchen(...)` und `ausgabenOhneReihenfolge(...)`
    /// (Schritt-11-K14-Gegenmaßnahme, Opus-Review-Befund B-3) – dieselbe vollständige Filtersemantik
    /// wie die SwiftData-Umsetzung, ohne jede Sortierung oder Kürzung.
    private func gefilterteAusgaben(_ filter: AusgabenFilter) -> [Ausgabe] {
        ausgaben.values
            .filter { ausgabe in
                guard (ausgabe.geloeschtAm != nil) == filter.nurPapierkorb else { return false }
                if let zeitraum = filter.zeitraum, !zeitraum.enthaelt(ausgabe.datum) { return false }
                if let kategorieID = filter.kategorieID, ausgabe.kategorieID != kategorieID { return false }
                if let unterkategorieID = filter.unterkategorieID, ausgabe.unterkategorieID != unterkategorieID {
                    return false
                }
                if let haendlerID = filter.haendlerID, ausgabe.haendlerID != haendlerID { return false }
                if let zahlungsquelleID = filter.zahlungsquelleID, ausgabe.zahlungsquelleID != zahlungsquelleID {
                    return false
                }
                if let herkunft = filter.herkunft, ausgabe.herkunft != herkunft { return false }
                if let volltext = AusgabenSuche.normalisierterVolltext(filter.volltext) {
                    let suchtext = volltext.lowercased()
                    let notizTrifft = ausgabe.notiz?.lowercased().contains(suchtext) ?? false
                    let haendlerTrifft =
                        ausgabe.haendlerID
                        .flatMap { haendlerBestand[$0] }?
                        .anzeigename
                        .lowercased()
                        .contains(suchtext) ?? false
                    guard notizTrifft || haendlerTrifft else { return false }
                }
                return true
            }
    }

    /// Bewusst **aufsteigend nach `id.uuidString`** – abweichend von `.datumAbsteigend`
    /// (Opus-Review-Empfehlung 2.4, Schritt-11-K14-Gegenmaßnahme): Eine versehentliche
    /// Reihenfolgeannahme eines Verbrauchers dieser Methode macht dadurch sofort einen Test rot,
    /// statt zufällig durch eine zur Produktivsortierung zufällig passende Fake-Reihenfolge verdeckt
    /// zu werden.
    func ausgabenOhneReihenfolge(_ filter: AusgabenFilter) async throws -> [Ausgabe] {
        gefilterteAusgaben(filter).sorted { $0.metadaten.id.uuidString < $1.metadaten.id.uuidString }
    }

    func suchen(
        _ filter: AusgabenFilter,
        sortierung: AusgabenSortierung,
        limit: Int?
    ) async throws -> [Ausgabe] {
        let limit = try AusgabenSuche.validiertesLimit(limit)

        var treffer = gefilterteAusgaben(filter)

        // Sekundäre Sortierung nach `metadaten.id.uuidString` aufsteigend bei Gleichstand im primären
        // Schlüssel (dokumentierter Vertrag von `AusgabenSortierung`) – ohne sie wäre die Reihenfolge
        // gleichrangiger Treffer von der Iterationsreihenfolge des Dictionarys abhängig.
        switch sortierung {
        case .datumAbsteigend:
            treffer.sort {
                $0.datum != $1.datum
                    ? $0.datum > $1.datum : $0.metadaten.id.uuidString < $1.metadaten.id.uuidString
            }
        case .datumAufsteigend:
            treffer.sort {
                $0.datum != $1.datum
                    ? $0.datum < $1.datum : $0.metadaten.id.uuidString < $1.metadaten.id.uuidString
            }
        case .betragAbsteigend:
            treffer.sort {
                $0.betrag.cent != $1.betrag.cent
                    ? $0.betrag.cent > $1.betrag.cent : $0.metadaten.id.uuidString < $1.metadaten.id.uuidString
            }
        case .betragAufsteigend:
            treffer.sort {
                $0.betrag.cent != $1.betrag.cent
                    ? $0.betrag.cent < $1.betrag.cent : $0.metadaten.id.uuidString < $1.metadaten.id.uuidString
            }
        }

        if let limit {
            treffer = Array(treffer.prefix(limit))
        }
        return treffer
    }

    func gibtEsAktiveAusgabe() async throws -> Bool {
        ausgaben.values.contains { $0.geloeschtAm == nil }
    }

    @discardableResult
    func endgueltigLoeschen(ausgabeID: UUID, heute: Kalendertag) async throws -> Grabstein {
        guard let ausgabe = ausgaben[ausgabeID] else {
            throw PapierkorbFehler.nichtGefunden
        }
        guard ausgabe.geloeschtAm != nil else {
            throw PapierkorbFehler.nichtImPapierkorb
        }
        if naechsterFehlerBeiEndgueltigLoeschen == ausgabeID {
            naechsterFehlerBeiEndgueltigLoeschen = nil
            struct AbsichtlicherTestfehler: Error {}
            throw AbsichtlicherTestfehler()
        }
        let neueMetadaten = try Aenderungskennungsvergabe.metadatenFuerSchreiben(
            id: ausgabeID,
            bestehend: ausgabe.metadaten,
            heute: heute,
            installationszustand: &installationszustand
        )
        ausgaben.removeValue(forKey: ausgabeID)
        let grabstein = Grabstein(
            id: ausgabeID, entitaetsTyp: .ausgabe, aenderungskennung: neueMetadaten.aenderungskennung)
        grabsteine[ausgabeID] = grabstein
        return grabstein
    }
}

// MARK: - GrabsteinRepository

extension SpeicherFake: GrabsteinRepository {
    func alle() async throws -> [Grabstein] {
        Array(grabsteine.values)
    }

    func finden(id: UUID) async throws -> Grabstein? {
        grabsteine[id]
    }
}
