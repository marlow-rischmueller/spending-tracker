import AusgabenDomain
import Foundation
import Testing

@testable import AusgabenPersistenz

/// Ein absichtlicher, eindeutig identifizierbarer Testfehler für
/// `SwiftDataSpeicher.naechsterTestFehlerBeimSpeichern`.
private enum InjizierterImportFehler: Error, Equatable {
    case absichtlich
}

/// T-20b: Import und Normalisierung der Standardmarkierungen laufen in **derselben** Transaktion, und
/// die Wirkungsübersicht sagt genau das voraus, was anschließend gespeichert ist (E-10).
@Suite("Standard-Zahlungsquelle – Import und Normalisierung")
struct StandardZahlungsquelleImportPersistenzTests {
    private func heute() throws -> Kalendertag { try Kalendertag(jahr: 2026, monat: 9, tag: 3) }

    private func datei(
        tag: Kalendertag,
        geraeteID: UUID = UUID(),
        zahlungsquellen: [Zahlungsquelle]
    ) -> SicherungsDatei {
        SicherungsDatei(
            erstelltAm: tag,
            appVersion: "1.0",
            geraeteID: geraeteID,
            kategorien: [],
            unterkategorien: [],
            haendler: [],
            zahlungsquellen: zahlungsquellen,
            ausgaben: [],
            ausgabenGrabsteine: []
        )
    }

    private func lokalerBestand(_ speicher: SwiftDataSpeicher) async throws -> LokalerBestand {
        let zahlungsquelleRepo: any ZahlungsquelleRepository = speicher
        let ausgabeRepo: any AusgabeRepository = speicher
        let grabsteinRepo: any GrabsteinRepository = speicher
        return LokalerBestand(
            kategorien: [],
            unterkategorien: [],
            haendler: [],
            zahlungsquellen: try await zahlungsquelleRepo.alle(einschliesslichArchivierter: true),
            ausgaben: try await ausgabeRepo.suchen(AusgabenFilter()),
            grabsteine: try await grabsteinRepo.alle()
        )
    }

    private func gespeicherteQuellen(_ speicher: SwiftDataSpeicher) async throws -> [Zahlungsquelle] {
        let repo: any ZahlungsquelleRepository = speicher
        return try await repo.alle(einschliesslichArchivierter: true)
    }

    private func markierte(_ speicher: SwiftDataSpeicher) async throws -> [UUID] {
        try await gespeicherteQuellen(speicher).filter(\.istStandard).map(\.metadaten.id)
    }

    /// Prüft, dass die vor dem Schreiben angezeigte Wirkung exakt dem gespeicherten Ergebnis
    /// entspricht – die zentrale Zusicherung „Vorschau und Schreibvorgang wenden dieselben Regeln auf
    /// denselben Endbestand an".
    private func vorschauStimmtMitBestandUeberein(
        _ wirkung: StandardquellenWirkung,
        _ speicher: SwiftDataSpeicher
    ) async throws {
        let bestand = try await gespeicherteQuellen(speicher)
        #expect(StandardZahlungsquelle.ermitteln(bestand) == wirkung.wirksameStandardquelleDanach)
        let verworfeneIDs = Set(wirkung.verworfenDurchNormalisierung.map(\.metadaten.id))
        for quelle in bestand where verworfeneIDs.contains(quelle.metadaten.id) {
            #expect(quelle.istStandard == false)
        }
    }

    // MARK: - Vollständig wiederherstellen

    @Test("Vollständige Wiederherstellung normalisiert mehrere Markierungen der Datei")
    func testVollstaendigMehrereMarkierungen() async throws {
        let speicher = try neuerSpeicher()
        let tag = try heute()
        let frueh = try testZahlungsquelle(name: "Bar", tag: tag, sortierung: 0, istStandard: true)
        let spaet = try testZahlungsquelle(name: "Karte", tag: tag, sortierung: 1, istStandard: true)
        let eingehendeDatei = datei(tag: tag, zahlungsquellen: [spaet, frueh])

        let orchestrierung = try ImportOrchestrierung(
            bestand: try await lokalerBestand(speicher), datei: eingehendeDatei)
        let wirkung = try orchestrierung.standardquellenWirkung(
            modus: .vollstaendigWiederherstellen, entscheidungen: KonfliktEntscheidungen(), heute: tag)
        #expect(wirkung.verworfenDurchNormalisierung.map(\.metadaten.id) == [spaet.metadaten.id])
        #expect(wirkung.wirksameStandardquelleDanach?.metadaten.id == frueh.metadaten.id)

        let importSchreiber: any ImportSchreiber = speicher
        try await importSchreiber.vollstaendigWiederherstellen(eingehendeDatei, heute: tag)

        #expect(try await markierte(speicher) == [frueh.metadaten.id])
        try await vorschauStimmtMitBestandUeberein(wirkung, speicher)
    }

    @Test("Vollständige Wiederherstellung löscht die Markierung einer archivierten Quelle (I-6)")
    func testVollstaendigArchivierteMarkierung() async throws {
        let speicher = try neuerSpeicher()
        let tag = try heute()
        let archivierte = try testZahlungsquelle(
            name: "Altes Konto", tag: tag, sortierung: 0, istStandard: true, archiviert: true)
        let bar = try testZahlungsquelle(name: "Bar", tag: tag, sortierung: 1)
        let karte = try testZahlungsquelle(name: "Karte", tag: tag, sortierung: 2)
        let eingehendeDatei = datei(tag: tag, zahlungsquellen: [archivierte, bar, karte])

        let orchestrierung = try ImportOrchestrierung(
            bestand: try await lokalerBestand(speicher), datei: eingehendeDatei)
        let wirkung = try orchestrierung.standardquellenWirkung(
            modus: .vollstaendigWiederherstellen, entscheidungen: KonfliktEntscheidungen(), heute: tag)
        #expect(wirkung.verworfenDurchNormalisierung.map(\.metadaten.id) == [archivierte.metadaten.id])
        // Zwei aktive Quellen ohne Markierung: danach gibt es keine wirksame Standardquelle.
        #expect(wirkung.wirksameStandardquelleDanach == nil)

        let importSchreiber: any ImportSchreiber = speicher
        try await importSchreiber.vollstaendigWiederherstellen(eingehendeDatei, heute: tag)

        #expect(try await markierte(speicher).isEmpty)
        try await vorschauStimmtMitBestandUeberein(wirkung, speicher)
    }

    @Test("Eine Datei mit genau einer gültigen Markierung bleibt unverändert")
    func testVollstaendigOhneNormalisierungsbedarf() async throws {
        let speicher = try neuerSpeicher()
        let tag = try heute()
        let bar = try testZahlungsquelle(name: "Bar", tag: tag, sortierung: 0, istStandard: true)
        let karte = try testZahlungsquelle(name: "Karte", tag: tag, sortierung: 1)
        let eingehendeDatei = datei(tag: tag, zahlungsquellen: [bar, karte])

        let orchestrierung = try ImportOrchestrierung(
            bestand: try await lokalerBestand(speicher), datei: eingehendeDatei)
        let wirkung = try orchestrierung.standardquellenWirkung(
            modus: .vollstaendigWiederherstellen, entscheidungen: KonfliktEntscheidungen(), heute: tag)
        #expect(wirkung.ohneVerworfeneMarkierung)

        let importSchreiber: any ImportSchreiber = speicher
        try await importSchreiber.vollstaendigWiederherstellen(eingehendeDatei, heute: tag)

        let bestand = try await gespeicherteQuellen(speicher)
        // Ohne Normalisierungsbedarf reisen die Fassungen unverändert durch – auch die Metadaten.
        #expect(bestand.sorted { $0.sortierung < $1.sortierung } == [bar, karte])
        try await vorschauStimmtMitBestandUeberein(wirkung, speicher)
    }

    @Test("Eine Wiederherstellung über einen bereits markierten Bestand normalisiert nur die neuen Zeilen")
    func testVollstaendigUeberBestehendemBestand() async throws {
        let speicher = try neuerSpeicher()
        let repo: any ZahlungsquelleRepository = speicher
        let tag = try heute()
        // Lokaler Bestand mit gesetzter Markierung, der vollständig ersetzt wird.
        let lokal = try await repo.speichern(
            Zahlungsquelle(metadaten: try testMetadaten(tag: tag), name: "Bar lokal", sortierung: 0), heute: tag)
        try await repo.standardZahlungsquelleSetzen(id: lokal.metadaten.id, heute: tag)

        let frueh = try testZahlungsquelle(name: "Karte", tag: tag, sortierung: 0, istStandard: true)
        let spaet = try testZahlungsquelle(name: "Konto", tag: tag, sortierung: 1, istStandard: true)
        let eingehendeDatei = datei(tag: tag, zahlungsquellen: [frueh, spaet])

        let orchestrierung = try ImportOrchestrierung(
            bestand: try await lokalerBestand(speicher), datei: eingehendeDatei)
        let wirkung = try orchestrierung.standardquellenWirkung(
            modus: .vollstaendigWiederherstellen, entscheidungen: KonfliktEntscheidungen(), heute: tag)

        let importSchreiber: any ImportSchreiber = speicher
        try await importSchreiber.vollstaendigWiederherstellen(eingehendeDatei, heute: tag)

        // Die gelöschte lokale Zeile darf die Normalisierung weder beeinflussen noch überleben.
        #expect(try await repo.finden(id: lokal.metadaten.id) == nil)
        #expect(try await markierte(speicher) == [frueh.metadaten.id])
        try await vorschauStimmtMitBestandUeberein(wirkung, speicher)
    }

    // MARK: - Zusammenführen

    @Test("Merge-Import normalisiert eine zweite Markierung und behält die vorrangige")
    func testMergeNormalisiert() async throws {
        let speicher = try neuerSpeicher()
        let repo: any ZahlungsquelleRepository = speicher
        let tag = try heute()
        let lokal = try await repo.speichern(
            Zahlungsquelle(metadaten: try testMetadaten(tag: tag), name: "Bar", sortierung: 0), heute: tag)
        try await repo.standardZahlungsquelleSetzen(id: lokal.metadaten.id, heute: tag)
        let eingehend = try testZahlungsquelle(
            name: "Fremdkarte", revision: 99, tag: tag, sortierung: 1, istStandard: true)
        let eingehendeDatei = datei(tag: tag, zahlungsquellen: [eingehend])

        let orchestrierung = try ImportOrchestrierung(
            bestand: try await lokalerBestand(speicher), datei: eingehendeDatei)
        let wirkung = try orchestrierung.standardquellenWirkung(
            modus: .zusammenfuehren, entscheidungen: KonfliktEntscheidungen(), heute: tag)
        #expect(wirkung.verworfenDurchNormalisierung.map(\.metadaten.id) == [eingehend.metadaten.id])
        #expect(wirkung.wirksameStandardquelleDanach?.metadaten.id == lokal.metadaten.id)

        let plan = try orchestrierung.schreibplanFuerZusammenfuehren(
            entscheidungen: KonfliktEntscheidungen(), heute: tag)
        let importSchreiber: any ImportSchreiber = speicher
        try await importSchreiber.zusammenfuehrenSchreiben(plan, heute: tag)

        #expect(try await markierte(speicher) == [lokal.metadaten.id])
        try await vorschauStimmtMitBestandUeberein(wirkung, speicher)
    }

    @Test("Gewinnt die eingehende Markierung, verliert die lokale – Vorschau und Ergebnis stimmen überein")
    func testMergeEingehendeMarkierungGewinnt() async throws {
        let speicher = try neuerSpeicher()
        let repo: any ZahlungsquelleRepository = speicher
        let tag = try heute()
        let lokal = try await repo.speichern(
            Zahlungsquelle(metadaten: try testMetadaten(tag: tag), name: "Bar", sortierung: 5), heute: tag)
        try await repo.standardZahlungsquelleSetzen(id: lokal.metadaten.id, heute: tag)
        let eingehend = try testZahlungsquelle(
            name: "Fremdkarte", revision: 99, tag: tag, sortierung: 1, istStandard: true)
        let eingehendeDatei = datei(tag: tag, zahlungsquellen: [eingehend])

        let orchestrierung = try ImportOrchestrierung(
            bestand: try await lokalerBestand(speicher), datei: eingehendeDatei)
        let wirkung = try orchestrierung.standardquellenWirkung(
            modus: .zusammenfuehren, entscheidungen: KonfliktEntscheidungen(), heute: tag)
        #expect(wirkung.verworfenDurchNormalisierung.map(\.metadaten.id) == [lokal.metadaten.id])
        #expect(wirkung.wirksameStandardquelleDanach?.metadaten.id == eingehend.metadaten.id)

        let plan = try orchestrierung.schreibplanFuerZusammenfuehren(
            entscheidungen: KonfliktEntscheidungen(), heute: tag)
        let importSchreiber: any ImportSchreiber = speicher
        try await importSchreiber.zusammenfuehrenSchreiben(plan, heute: tag)

        #expect(try await markierte(speicher) == [eingehend.metadaten.id])
        try await vorschauStimmtMitBestandUeberein(wirkung, speicher)
    }

    @Test("Die entmarkierte Zeile erhält eine neue lokale Änderungskennung statt der fremden")
    func testNormalisierungVergibtLokaleAenderungskennung() async throws {
        let speicher = try neuerSpeicher()
        let tag = try heute()
        let eigeneGeraeteID = try await speicher.lesen().geraeteID
        let fremdeGeraeteID = UUID()
        let frueh = try testZahlungsquelle(
            name: "Bar", revision: 40, geraeteID: fremdeGeraeteID, tag: tag, sortierung: 0, istStandard: true)
        let spaet = try testZahlungsquelle(
            name: "Karte", revision: 41, geraeteID: fremdeGeraeteID, tag: tag, sortierung: 1, istStandard: true)
        let eingehendeDatei = datei(tag: tag, zahlungsquellen: [frueh, spaet])

        let importSchreiber: any ImportSchreiber = speicher
        try await importSchreiber.vollstaendigWiederherstellen(eingehendeDatei, heute: tag)

        let repo: any ZahlungsquelleRepository = speicher
        let entmarkiert = try #require(try await repo.finden(id: spaet.metadaten.id))
        #expect(entmarkiert.istStandard == false)
        // Ohne neue Kennung trüge diese Zeile die fremde Revision 41, obwohl ihr Inhalt hier ein
        // anderer ist als auf dem Ursprungsgerät – ein späterer Merge würde die Abweichung als
        // „unverändert" einstufen. Die Kennung ist deshalb lokal und liegt über allen Dateirevisionen.
        #expect(entmarkiert.metadaten.aenderungskennung.geraeteID == eigeneGeraeteID)
        #expect(entmarkiert.metadaten.aenderungskennung.revision > spaet.metadaten.aenderungskennung.revision)
        // Die gewinnende Zeile bleibt dagegen unverändert die fremde Fassung.
        #expect(try await repo.finden(id: frueh.metadaten.id) == frueh)
    }

    @Test("Ein injizierter Fehler rollt Import und Normalisierung gemeinsam zurück")
    func testInjizierterFehlerRolltBeidesZurueck() async throws {
        let container = try AusgabenModelContainer.erzeugeInMemory()
        let speicher = SwiftDataSpeicher(container: container)
        let repo: any ZahlungsquelleRepository = speicher
        let tag = try heute()
        let lokal = try await repo.speichern(
            Zahlungsquelle(metadaten: try testMetadaten(tag: tag), name: "Bar", sortierung: 0), heute: tag)
        try await repo.standardZahlungsquelleSetzen(id: lokal.metadaten.id, heute: tag)
        let bestandVorher = try await gespeicherteQuellen(speicher)
        let zaehlerVorher = try await speicher.lesen().lokalerZaehler

        let eingehend = try testZahlungsquelle(
            name: "Fremdkarte", revision: 99, tag: tag, sortierung: 1, istStandard: true)
        let eingehendeDatei = datei(tag: tag, zahlungsquellen: [eingehend])
        let orchestrierung = try ImportOrchestrierung(
            bestand: try await lokalerBestand(speicher), datei: eingehendeDatei)
        let plan = try orchestrierung.schreibplanFuerZusammenfuehren(
            entscheidungen: KonfliktEntscheidungen(), heute: tag)

        let importSchreiber: any ImportSchreiber = speicher
        await speicher.setzeNaechstenTestFehlerBeimSpeichern(InjizierterImportFehler.absichtlich)
        await #expect(throws: InjizierterImportFehler.absichtlich) {
            try await importSchreiber.zusammenfuehrenSchreiben(plan, heute: tag)
        }

        // Weder die eingehende Zeile noch die Normalisierung der lokalen Markierung ist übrig.
        #expect(try await gespeicherteQuellen(speicher) == bestandVorher)
        #expect(try await speicher.lesen().lokalerZaehler == zaehlerVorher)

        let frischerSpeicher = SwiftDataSpeicher(container: container)
        #expect(try await gespeicherteQuellen(frischerSpeicher) == bestandVorher)
        #expect(try await frischerSpeicher.lesen().lokalerZaehler == zaehlerVorher)
    }

    // MARK: - „Beide behalten"

    @Test("Ein „beide behalten\"-Duplikat bleibt unmarkiert, und die verworfene Markierung wird ausgewiesen")
    func testBeideBehaltenDuplikatBleibtUnmarkiert() async throws {
        let speicher = try neuerSpeicher()
        let repo: any ZahlungsquelleRepository = speicher
        let tag = try heute()
        let geteilteID = UUID()
        let lokal = try await repo.speichern(
            Zahlungsquelle(
                metadaten: try testFassungMetadaten(id: geteilteID, revision: 7, geraeteID: UUID(), tag: tag),
                name: "Bar",
                sortierung: 0
            ),
            heute: tag
        )
        // Gleiche Revision, andere geraeteID → echter Konflikt (ADR-009 §4.5).
        let eingehend = try testZahlungsquelle(
            id: geteilteID,
            name: "Bar fremd",
            revision: lokal.metadaten.aenderungskennung.revision,
            geraeteID: UUID(),
            tag: tag,
            sortierung: 1,
            istStandard: true
        )
        let eingehendeDatei = datei(tag: tag, zahlungsquellen: [eingehend])

        let orchestrierung = try ImportOrchestrierung(
            bestand: try await lokalerBestand(speicher), datei: eingehendeDatei)
        var entscheidungen = KonfliktEntscheidungen()
        entscheidungen.zahlungsquellen[geteilteID] = .beideBehalten

        let wirkung = try orchestrierung.standardquellenWirkung(
            modus: .zusammenfuehren, entscheidungen: entscheidungen, heute: tag)
        // Die Normalisierung sieht diese Verwerfung nicht – sie muss trotzdem sichtbar sein.
        #expect(wirkung.verworfenDurchNormalisierung.isEmpty)
        #expect(wirkung.verworfenDurchDuplikat.map(\.metadaten.id) == [geteilteID])
        #expect(wirkung.ohneVerworfeneMarkierung == false)
        // Der lokale Bestand hat nur diese eine aktive Quelle plus das Duplikat → keine wirksame
        // Standardquelle, weil keine Markierung übrig bleibt und zwei aktive Quellen existieren.
        #expect(wirkung.wirksameStandardquelleDanach == nil)

        let plan = try orchestrierung.schreibplanFuerZusammenfuehren(entscheidungen: entscheidungen, heute: tag)
        let importSchreiber: any ImportSchreiber = speicher
        try await importSchreiber.zusammenfuehrenSchreiben(plan, heute: tag)

        let bestand = try await gespeicherteQuellen(speicher)
        #expect(bestand.count == 2)
        #expect(bestand.allSatisfy { $0.istStandard == false })
        try await vorschauStimmtMitBestandUeberein(wirkung, speicher)
    }

    /// Der einzige Fall, in dem die Vorschau eine Quelle benennt, deren **Identität** so nie
    /// gespeichert wird (Opus-Befund B-3): Die lokale Konfliktfassung ist archiviert, die eingehende
    /// aktiv und markiert, entschieden wird „beide behalten". Das Duplikat ist danach die einzige
    /// aktive Quelle und wird über Ableitungsregel 2 wirksame Standardquelle – seine UUID vergibt
    /// `.neuAngelegt(heute:)` aber je Aufruf neu, Vorschau und Schreibplan lösen den Merge getrennt
    /// auf. Name und Aussage stimmen deshalb überein, die UUID nicht. Dieser Test hält genau das fest,
    /// damit die Abweichung dokumentiert und nicht versehentlich zu einer Identitätszusicherung wird.
    @Test("Ein Duplikat als künftige Standardquelle trägt in der Vorschau eine andere Identität")
    func testDuplikatAlsKuenftigeStandardquelleTraegtInDerVorschauEineAndereIdentitaet() async throws {
        let speicher = try neuerSpeicher()
        let repo: any ZahlungsquelleRepository = speicher
        let tag = try heute()
        let geteilteID = UUID()
        let lokalBasis = try await repo.speichern(
            Zahlungsquelle(
                metadaten: try testFassungMetadaten(id: geteilteID, revision: 7, geraeteID: UUID(), tag: tag),
                name: "Bar",
                sortierung: 0
            ),
            heute: tag
        )
        let lokal = try await repo.speichern(lokalBasis.archivieren(), heute: tag)
        #expect(lokal.archiviert)

        let eingehend = try testZahlungsquelle(
            id: geteilteID,
            name: "Bar fremd",
            revision: lokal.metadaten.aenderungskennung.revision,
            geraeteID: UUID(),
            tag: tag,
            sortierung: 1,
            istStandard: true
        )
        var entscheidungen = KonfliktEntscheidungen()
        entscheidungen.zahlungsquellen[geteilteID] = .beideBehalten

        let orchestrierung = try ImportOrchestrierung(
            bestand: try await lokalerBestand(speicher),
            datei: datei(tag: tag, zahlungsquellen: [eingehend])
        )
        let wirkung = try orchestrierung.standardquellenWirkung(
            modus: .zusammenfuehren, entscheidungen: entscheidungen, heute: tag)
        let vorhergesagt = try #require(wirkung.wirksameStandardquelleDanach)
        #expect(vorhergesagt.name == eingehend.name + ImportKonfliktAnwendung.namenssuffix)
        #expect(vorhergesagt.istStandard == false)
        #expect(wirkung.verworfenDurchDuplikat.map(\.metadaten.id) == [geteilteID])

        let plan = try orchestrierung.schreibplanFuerZusammenfuehren(entscheidungen: entscheidungen, heute: tag)
        let importSchreiber: any ImportSchreiber = speicher
        try await importSchreiber.zusammenfuehrenSchreiben(plan, heute: tag)

        let gespeichert = try #require(StandardZahlungsquelle.ermitteln(try await gespeicherteQuellen(speicher)))
        // Die fachliche Aussage der Vorschau stimmt …
        #expect(gespeichert.name == vorhergesagt.name)
        #expect(gespeichert.istStandard == false)
        #expect(gespeichert.archiviert == false)
        // … ihre Identität ist aber die des Vorschau-Duplikats, nicht die der geschriebenen Zeile.
        #expect(gespeichert.metadaten.id != vorhergesagt.metadaten.id)
    }

    @Test("Ohne vollständige Entscheidungen liefert die Wirkungsvorschau keinen Wert")
    func testWirkungBrauchtVollstaendigeEntscheidungen() async throws {
        let speicher = try neuerSpeicher()
        let repo: any ZahlungsquelleRepository = speicher
        let tag = try heute()
        let geteilteID = UUID()
        let lokal = try await repo.speichern(
            Zahlungsquelle(
                metadaten: try testFassungMetadaten(id: geteilteID, revision: 7, geraeteID: UUID(), tag: tag),
                name: "Bar",
                sortierung: 0
            ),
            heute: tag
        )
        let eingehend = try testZahlungsquelle(
            id: geteilteID,
            name: "Bar fremd",
            revision: lokal.metadaten.aenderungskennung.revision,
            geraeteID: UUID(),
            tag: tag,
            sortierung: 1,
            istStandard: true
        )
        let orchestrierung = try ImportOrchestrierung(
            bestand: try await lokalerBestand(speicher),
            datei: datei(tag: tag, zahlungsquellen: [eingehend])
        )

        #expect(throws: ImportFehler.entscheidungenUnvollstaendig) {
            _ = try orchestrierung.standardquellenWirkung(
                modus: .zusammenfuehren, entscheidungen: KonfliktEntscheidungen(), heute: tag)
        }
    }
}
