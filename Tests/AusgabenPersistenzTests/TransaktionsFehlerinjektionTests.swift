import AusgabenDomain
import Foundation
import Testing

@testable import AusgabenPersistenz

/// Ein absichtlicher, eindeutig identifizierbarer Testfehler für
/// `SwiftDataSpeicher.naechsterTestFehlerBeimSpeichern`.
private enum InjizierterTestFehler: Error, Equatable {
    case absichtlich
}

/// Schließt zwei Lücken, die die übrigen Persistenztests offen lassen (Opus-Review-Nachbesserung
/// nach P3):
///
/// 1. Ein echter `ModelContext.save()`-Fehlschlag (voller Datenträger, SQLite-Beschädigung) lässt
///    sich in einem Unit-Test nicht erzwingen. `AtomaritaetTests.swift` prüft die Atomaritäts-
///    zusicherung deshalb bislang nur indirekt über fachliche Validierungsfehler (die den Kontext
///    gar nicht erst mutieren). Die hiesigen Tests nutzen stattdessen die
///    `@testable`-Fehlerinjektion `SwiftDataSpeicher.naechsterTestFehlerBeimSpeichern`, um den
///    Rollback-Pfad selbst zu prüfen – für Neuanlage, Aktualisierung **und** Löschung.
/// 2. Der allererste Schreibvorgang einer frischen Installation muss die neu angelegte
///    `SDInstallationszustand`-Zeile, die Entität und den fortgeschriebenen `lokalerZaehler`
///    gemeinsam in **einem** `save()` sichern – nicht in zwei getrennten Aufrufen (Bootstrap separat
///    von der eigentlichen Entität). `SwiftDataSpeicher.anzahlSpeichernAufrufe` macht das direkt
///    zählbar.
@Suite("Transaktionsfehler: Fehlerinjektion und Erstschreibfall")
struct TransaktionsFehlerinjektionTests {
    private func heute() throws -> Kalendertag { try Kalendertag(jahr: 2026, monat: 8, tag: 13) }

    private func kategorie(name: String, tag: Kalendertag) throws -> Kategorie {
        try Kategorie(metadaten: try testMetadaten(tag: tag), name: name, sortierung: 0)
    }

    // MARK: - Fehlerinjektion

    @Test("Ein injizierter Speicherfehler bei einer Neuanlage lässt weder Entität noch Zähler zurück")
    func testInjizierterFehlerBeiNeuanlage() async throws {
        let speicher = try neuerSpeicher()
        let kategorieRepo: any KategorieRepository = speicher
        let tag = try heute()

        // Installationszustand-Zeile vorab anlegen (regulärer, erfolgreicher Aufruf), damit der
        // unten injizierte Fehler eindeutig den eigentlichen Entitäts-Schreibvorgang trifft, nicht
        // den einmaligen Bootstrap der Installationszustand-Zeile.
        let zustandVorher = try await speicher.lesen()

        await speicher.setzeNaechstenTestFehlerBeimSpeichern(InjizierterTestFehler.absichtlich)

        let neueKategorie = try kategorie(name: "Lebensmittel", tag: tag)
        await #expect(throws: InjizierterTestFehler.absichtlich) {
            try await kategorieRepo.speichern(neueKategorie, heute: tag)
        }

        #expect(try await kategorieRepo.finden(id: neueKategorie.metadaten.id) == nil)
        let zustandNachher = try await speicher.lesen()
        #expect(zustandNachher.lokalerZaehler == zustandVorher.lokalerZaehler)
    }

    @Test(
        "Ein injizierter Speicherfehler bei einer Aktualisierung lässt die ursprüngliche Fassung und den Zähler unverändert"
    )
    func testInjizierterFehlerBeiAktualisierung() async throws {
        let speicher = try neuerSpeicher()
        let kategorieRepo: any KategorieRepository = speicher
        let tag = try heute()

        let angelegt = try await kategorieRepo.speichern(kategorie(name: "Lebensmittel", tag: tag), heute: tag)
        let zustandVorher = try await speicher.lesen()

        await speicher.setzeNaechstenTestFehlerBeimSpeichern(InjizierterTestFehler.absichtlich)

        let geaendert = try Kategorie(
            metadaten: angelegt.metadaten,
            name: "Lebensmittel & Drogerie",
            sortierung: angelegt.sortierung
        )
        await #expect(throws: InjizierterTestFehler.absichtlich) {
            try await kategorieRepo.speichern(geaendert, heute: tag)
        }

        let weiterhinUrspruenglich = try #require(await kategorieRepo.finden(id: angelegt.metadaten.id))
        #expect(weiterhinUrspruenglich.name == "Lebensmittel")
        #expect(
            weiterhinUrspruenglich.metadaten.aenderungskennung.revision == angelegt.metadaten.aenderungskennung.revision
        )

        let zustandNachher = try await speicher.lesen()
        #expect(zustandNachher.lokalerZaehler == zustandVorher.lokalerZaehler)
    }

    @Test("Ein injizierter Speicherfehler bei loeschen wird nicht nachträglich in einem späteren save() mitgespeichert")
    func testInjizierterFehlerBeiLoeschenWirdNichtNachtraeglichMitgespeichert() async throws {
        let speicher = try neuerSpeicher()
        let kategorieRepo: any KategorieRepository = speicher
        let tag = try heute()

        let angelegt = try await kategorieRepo.speichern(kategorie(name: "Lebensmittel", tag: tag), heute: tag)

        await speicher.setzeNaechstenTestFehlerBeimSpeichern(InjizierterTestFehler.absichtlich)
        await #expect(throws: InjizierterTestFehler.absichtlich) {
            try await kategorieRepo.loeschen(kategorieID: angelegt.metadaten.id)
        }

        // Die Kategorie muss trotz des fehlgeschlagenen Löschversuchs noch vorhanden sein – das ist
        // die unmittelbare Erwartung.
        #expect(try await kategorieRepo.finden(id: angelegt.metadaten.id) != nil)

        // Entscheidender zweiter Teil (der von der unabhängigen Opus-Prüfung gefundene B1-Fehler vor
        // Einführung von `sichernMitRollback()`): Ein späterer, unabhängiger **erfolgreicher**
        // Schreibvorgang darf die zuvor fehlgeschlagene Löschung nicht nachträglich mitcommitten,
        // weil beide denselben geteilten `ModelContext` verwenden.
        try await kategorieRepo.speichern(kategorie(name: "Sonstiges", tag: tag), heute: tag)

        #expect(try await kategorieRepo.finden(id: angelegt.metadaten.id) != nil)
    }

    // MARK: - Erstschreibfall

    @Test(
        "Der allererste Schreibvorgang einer frischen Installation speichert Entität und Installationszustand in genau einem save()"
    )
    func testErsterSchreibvorgangSpeichertGenauEinmal() async throws {
        let speicher = try neuerSpeicher()
        let kategorieRepo: any KategorieRepository = speicher
        let tag = try heute()

        // Kein vorheriger lesen()/schreiben()-Aufruf: Dies ist der allererste Schreibvorgang der
        // Installation – die Installationszustand-Zeile existiert noch nicht.
        #expect(await speicher.anzahlSpeichernAufrufe == 0)

        try await kategorieRepo.speichern(kategorie(name: "Lebensmittel", tag: tag), heute: tag)

        #expect(await speicher.anzahlSpeichernAufrufe == 1)

        let zustand = try await speicher.lesen()
        #expect(zustand.lokalerZaehler == 1)
    }

    @Test("Ein alleinstehendes erstes lesen() löst innerhalb desselben Kontexts genau einen Speichervorgang aus")
    func testErstesLesenSpeichertSofort() async throws {
        let speicher = try neuerSpeicher()

        #expect(await speicher.anzahlSpeichernAufrufe == 0)
        let zustand = try await speicher.lesen()
        #expect(await speicher.anzahlSpeichernAufrufe == 1)
        #expect(zustand.lokalerZaehler == 0)

        // Ein zweites lesen() findet dieselbe, bereits gespeicherte Zeile wieder und legt keine
        // weitere an.
        let zweitesLesen = try await speicher.lesen()
        #expect(zweitesLesen.geraeteID == zustand.geraeteID)
        #expect(await speicher.anzahlSpeichernAufrufe == 1)
    }

    @Test(
        "Ein alleinstehendes erstes lesen() persistiert die neu erzeugte geraeteID tatsächlich über einen Neustart hinweg"
    )
    func testErstesLesenPersistiertGeraeteIDUeberNeustart() async throws {
        // Reine Aufrufzählung (siehe Test oben) belegt nur, dass innerhalb desselben Kontexts
        // gespeichert wurde – nicht, dass `installationszustandZeileGespeichert()` tatsächlich die
        // ursprünglich dafür genannte Garantie einlöst: dass ein alleinstehendes erstes `lesen()`
        // (ohne jeden folgenden Schreibvorgang) die neu erzeugte `geraeteID` auch über das Schließen
        // und erneute Öffnen des Stores hinweg stabil hält. Das lässt sich nur über einen echten,
        // dateibasierten Container mit unabhängigem Neuöffnen zeigen (analog
        // `DurabilitaetUndNebenlaeufigkeitTests.swift`).
        let verzeichnis = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: verzeichnis, withIntermediateDirectories: true)
        let url = verzeichnis.appendingPathComponent("nur-lesen.store")

        let ersteGeraeteID: UUID
        do {
            let container = try AusgabenModelContainer.erzeugeAnURL(url)
            let speicher = SwiftDataSpeicher(container: container)
            ersteGeraeteID = try await speicher.lesen().geraeteID
            // `container`/`speicher` verlassen hier den Gültigkeitsbereich, ohne dass jemals ein
            // Entitäts-Schreibvorgang stattgefunden hat.
        }

        let zweiterContainer = try AusgabenModelContainer.erzeugeAnURL(url)
        let zweiterSpeicher = SwiftDataSpeicher(container: zweiterContainer)
        let zweiteGeraeteID = try await zweiterSpeicher.lesen().geraeteID

        #expect(zweiteGeraeteID == ersteGeraeteID)
    }
}
