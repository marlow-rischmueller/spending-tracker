import AusgabenDomain
import Foundation
import Testing

@testable import AusgabenPersistenz

/// Ein absichtlicher, eindeutig identifizierbarer Testfehler für
/// `SwiftDataSpeicher.naechsterTestFehlerBeimSpeichern`.
private enum InjizierterTestFehler: Error, Equatable {
    case absichtlich
}

/// Nachbesserung zu P4: Die Ersteinrichtung (F-01) speicherte ursprünglich neun Kategorien einzeln,
/// während `AusgabenApp` jeden nichtleeren Kategorienbestand bereits als abgeschlossene Einrichtung
/// wertete. Ein Speicherfehler zwischen zwei Einzel-Speichervorgängen konnte so dauerhaft unvollständige
/// Standardkategorien hinterlassen, ohne dass die Einrichtung je erneut angeboten worden wäre. Diese
/// Suite belegt, dass `ErsteinrichtungAbschluss.abschliessen(...)` – über `StammdatenEinrichtung`
/// aufgerufen – das nicht mehr zulässt: Kategorien und Zahlungsquellen entstehen entweder vollständig
/// oder gar nicht, im selben `save()` wie beim Speichern einer einzelnen Entität.
@Suite("ErsteinrichtungAbschluss – Persistenz")
struct ErsteinrichtungAbschlussPersistenzTests {
    private func heute() throws -> Kalendertag { try Kalendertag(jahr: 2026, monat: 8, tag: 14) }

    private func dienst(_ speicher: SwiftDataSpeicher) -> StammdatenEinrichtung {
        let abschluss: any ErsteinrichtungAbschluss = speicher
        return StammdatenEinrichtung(abschluss: abschluss)
    }

    @Test(
        "Ein erfolgreicher Abschluss legt exakt die neun Standardkategorien und die gewählten Zahlungsquellen ohne Duplikate an"
    )
    func testErfolgreicherAbschlussLegtVollstaendigenBestandAn() async throws {
        let speicher = try neuerSpeicher()
        let kategorieRepo: any KategorieRepository = speicher
        let zahlungsquelleRepo: any ZahlungsquelleRepository = speicher
        let eingaben = [
            StammdatenEinrichtung.ZahlungsquelleEingabe(name: "Girokonto"),
            StammdatenEinrichtung.ZahlungsquelleEingabe(name: "Bargeld", symbol: "banknote"),
        ]

        let hatEingerichtet = try await dienst(speicher).abschliessen(zahlungsquellen: eingaben, heute: heute())

        #expect(hatEingerichtet)
        let kategorien = try await kategorieRepo.alle(einschliesslichArchivierter: true)
        // Reihenfolge/`sortierung`, nicht nur die Namensmenge – siehe `StandardKategorien.swift`:
        // „Reihenfolge ist zugleich die vorgegebene sortierung".
        #expect(kategorien.map(\.name) == StandardKategorien.alle.map(\.name))
        #expect(Set(kategorien.map(\.metadaten.id)).count == kategorien.count)

        let zahlungsquellen = try await zahlungsquelleRepo.alle(einschliesslichArchivierter: true)
        #expect(zahlungsquellen.map(\.name) == ["Girokonto", "Bargeld"])
        #expect(Set(zahlungsquellen.map(\.metadaten.id)).count == 2)

        // Genau ein `save()` für den gesamten Abschluss – nicht elf einzelne.
        #expect(await speicher.anzahlSpeichernAufrufe == 1)
    }

    @Test("Zwei zeitgleiche Abschlussversuche legen die Standardkategorien nur einmal an (kein TOCTOU)")
    func testGleichzeitigeAufrufeVerhindernDoppeltenBestand() async throws {
        // Prüft die Nachbesserung aus dem Opus-Review (Befund B-2): Prüfung und Schreiben liegen in
        // `ErsteinrichtungAbschluss.abschliessen(...)` in derselben aktor-isolierten Operation. Zwei
        // gleichzeitige Aufrufe auf demselben `SwiftDataSpeicher` müssen deshalb serialisiert werden –
        // nicht beide einen leeren Bestand sehen und beide schreiben.
        let speicher = try neuerSpeicher()
        let kategorieRepo: any KategorieRepository = speicher

        async let ersterVersuch = dienst(speicher).abschliessen(zahlungsquellen: [], heute: heute())
        async let zweiterVersuch = dienst(speicher).abschliessen(zahlungsquellen: [], heute: heute())
        let ergebnisse = try await [ersterVersuch, zweiterVersuch]

        #expect(
            ergebnisse.filter { $0 }.count == 1,
            "Genau einer der beiden gleichzeitigen Versuche darf tatsächlich geschrieben haben."
        )
        let kategorien = try await kategorieRepo.alle(einschliesslichArchivierter: true)
        #expect(kategorien.count == StandardKategorien.alle.count)
        #expect(Set(kategorien.map(\.metadaten.id)).count == StandardKategorien.alle.count)
    }

    @Test(
        "Ein injizierter Speicherfehler hinterlässt weder einen Kategorien- noch einen Zahlungsquellen-Teilbestand"
    )
    func testInjizierterFehlerHinterlaesstKeinenTeilbestand() async throws {
        let container = try AusgabenModelContainer.erzeugeInMemory()
        let speicher = SwiftDataSpeicher(container: container)
        let kategorieRepo: any KategorieRepository = speicher
        let zahlungsquelleRepo: any ZahlungsquelleRepository = speicher
        let eingaben = [StammdatenEinrichtung.ZahlungsquelleEingabe(name: "Girokonto")]

        await speicher.setzeNaechstenTestFehlerBeimSpeichern(InjizierterTestFehler.absichtlich)

        await #expect(throws: InjizierterTestFehler.absichtlich) {
            try await dienst(speicher).abschliessen(zahlungsquellen: eingaben, heute: heute())
        }

        // Zunächst über denselben Actor/Context (schnelles, unmittelbares Feedback) …
        #expect(try await kategorieRepo.alle(einschliesslichArchivierter: true).isEmpty)
        #expect(try await zahlungsquelleRepo.alle(einschliesslichArchivierter: true).isEmpty)
        let zustandNachher = try await speicher.lesen()
        #expect(zustandNachher.lokalerZaehler == 0)

        // … und entscheidend zusätzlich über einen völlig frischen `SwiftDataSpeicher` gegen denselben
        // `ModelContainer`: Ein neuer `ModelContext` sieht ausschließlich tatsächlich persistierte
        // Daten, keine ungespeicherten Änderungen des ursprünglichen Actors (siehe
        // `TransaktionsFehlerinjektionTests.swift` für dieselbe Begründung).
        let frischerSpeicher = SwiftDataSpeicher(container: container)
        let frischesKategorieRepo: any KategorieRepository = frischerSpeicher
        let frischesZahlungsquelleRepo: any ZahlungsquelleRepository = frischerSpeicher
        #expect(try await frischesKategorieRepo.alle(einschliesslichArchivierter: true).isEmpty)
        #expect(try await frischesZahlungsquelleRepo.alle(einschliesslichArchivierter: true).isEmpty)
    }

    @Test(
        "Ein Neustart nach dem fehlgeschlagenen Abschluss lässt den Kategorienbestand leer und die Einrichtung erneut zulässig"
    )
    func testNeustartNachFehlgeschlagenemAbschlussZeigtEinrichtungErneut() async throws {
        // Ein leerer Kategorienbestand ist die Bedingung, unter der `ErsteinrichtungAbschluss` einen
        // erneuten Aufruf nicht als No-op behandelt (I-11). Der entscheidende Nachweis ist daher nicht
        // die UI selbst (der sichtbare Fehler-/Retry-Ablauf ist Sache von `AppStartUITests.swift`),
        // sondern dass dieser Bestand über einen echten Neustart – neuer `ModelContainer` an derselben
        // Store-Datei – tatsächlich leer bleibt, nachdem ein Abschlussversuch fehlgeschlagen ist.
        let verzeichnis = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: verzeichnis, withIntermediateDirectories: true)
        let url = verzeichnis.appendingPathComponent("ersteinrichtung-fehlschlag.store")

        do {
            let container = try AusgabenModelContainer.erzeugeAnURL(url)
            let speicher = SwiftDataSpeicher(container: container)
            await speicher.setzeNaechstenTestFehlerBeimSpeichern(InjizierterTestFehler.absichtlich)
            await #expect(throws: InjizierterTestFehler.absichtlich) {
                try await dienst(speicher).abschliessen(zahlungsquellen: [], heute: heute())
            }
        }

        // „Neustart": ein komplett neuer Container an derselben Datei, wie ihn ein echter App-Start
        // erzeugen würde.
        let neustartContainer = try AusgabenModelContainer.erzeugeAnURL(url)
        let neustartSpeicher = SwiftDataSpeicher(container: neustartContainer)
        let neustartKategorieRepo: any KategorieRepository = neustartSpeicher

        let bestandBeimNeustart = try await neustartKategorieRepo.alle(einschliesslichArchivierter: true)
        #expect(
            bestandBeimNeustart.isEmpty,
            "Ein leerer Bestand ist die Bedingung, unter der AusgabenApp die Einrichtung erneut zeigt.")

        // Die Einrichtung muss beim Neustart erneut vollständig gelingen können.
        let hatEingerichtet = try await dienst(neustartSpeicher).abschliessen(zahlungsquellen: [], heute: heute())
        #expect(hatEingerichtet)
        #expect(
            try await neustartKategorieRepo.alle(einschliesslichArchivierter: true).count
                == StandardKategorien.alle.count)
    }

    @Test(
        "Ein erfolgreicher Abschluss mit markierter „Bar“-Eingabe schreibt Standardkategorien und Standardmarkierung atomar mit genau einem Speichervorgang (P9.1 Schritt 5)"
    )
    func testErfolgreicherAbschlussMarkiertBarAtomarMitGenauEinemSpeichervorgang() async throws {
        let speicher = try neuerSpeicher()
        let kategorieRepo: any KategorieRepository = speicher
        let zahlungsquelleRepo: any ZahlungsquelleRepository = speicher
        let eingaben = [StammdatenEinrichtung.ZahlungsquelleEingabe(name: "Bar", istStandard: true)]

        let hatEingerichtet = try await dienst(speicher).abschliessen(zahlungsquellen: eingaben, heute: heute())

        #expect(hatEingerichtet)
        let kategorien = try await kategorieRepo.alle(einschliesslichArchivierter: true)
        #expect(kategorien.map(\.name) == StandardKategorien.alle.map(\.name))

        let zahlungsquellen = try await zahlungsquelleRepo.alle(einschliesslichArchivierter: true)
        #expect(zahlungsquellen.map(\.name) == ["Bar"])
        #expect(zahlungsquellen.first?.istStandard == true)

        // Genau ein `save()` für Standardkategorien und markiertes „Bar“ gemeinsam.
        #expect(await speicher.anzahlSpeichernAufrufe == 1)
    }

    @Test(
        "Ein injizierter Speicherfehler bei markierter „Bar“-Eingabe hinterlässt keinen Teilbestand; die Wiederholung erzeugt genau eine markierte „Bar“-Quelle (P9.1 Schritt 5)"
    )
    func testInjizierterFehlerBeiMarkierterBarEingabeHinterlaesstKeinenTeilbestand() async throws {
        let container = try AusgabenModelContainer.erzeugeInMemory()
        let speicher = SwiftDataSpeicher(container: container)
        let kategorieRepo: any KategorieRepository = speicher
        let zahlungsquelleRepo: any ZahlungsquelleRepository = speicher
        let eingaben = [StammdatenEinrichtung.ZahlungsquelleEingabe(name: "Bar", istStandard: true)]

        await speicher.setzeNaechstenTestFehlerBeimSpeichern(InjizierterTestFehler.absichtlich)
        await #expect(throws: InjizierterTestFehler.absichtlich) {
            try await dienst(speicher).abschliessen(zahlungsquellen: eingaben, heute: heute())
        }

        // Kein Teilbestand nach dem Fehlschlag – weder Kategorien noch „Bar“.
        #expect(try await kategorieRepo.alle(einschliesslichArchivierter: true).isEmpty)
        #expect(try await zahlungsquelleRepo.alle(einschliesslichArchivierter: true).isEmpty)

        // Kein injizierter Fehler mehr – die Wiederholung muss regulär durchlaufen und darf „Bar“
        // nicht doppelt anlegen.
        let hatEingerichtet = try await dienst(speicher).abschliessen(zahlungsquellen: eingaben, heute: heute())

        #expect(hatEingerichtet)
        let zahlungsquellenNachWiederholung = try await zahlungsquelleRepo.alle(einschliesslichArchivierter: true)
        #expect(zahlungsquellenNachWiederholung.map(\.name) == ["Bar"])
        #expect(zahlungsquellenNachWiederholung.first?.istStandard == true)
        #expect(
            try await kategorieRepo.alle(einschliesslichArchivierter: true).count == StandardKategorien.alle.count
        )
    }

    @Test(
        "Bei vorhandenem Kategorienbestand bleibt der Abschluss mit markierter „Bar“-Eingabe ein No-op und lässt eine bereits markierte Quelle unverändert (P9.1 Schritt 5, I-11)"
    )
    func testNoOpBeiVorhandenemBestandAendertVorhandeneMarkierungNicht() async throws {
        let speicher = try neuerSpeicher()
        let kategorieRepo: any KategorieRepository = speicher
        let zahlungsquelleRepo: any ZahlungsquelleRepository = speicher
        let tag = try heute()

        let vorhandeneKategorie = try await kategorieRepo.speichern(
            Kategorie(metadaten: try testMetadaten(tag: tag), name: "Eigene Kategorie", sortierung: 0),
            heute: tag
        )
        let angelegteZahlungsquelle = try await zahlungsquelleRepo.speichern(
            Zahlungsquelle(metadaten: try testMetadaten(tag: tag), name: "Girokonto", sortierung: 0),
            heute: tag
        )
        // Markierung über den regulären Vertrag setzen, nicht über `speichern(_:heute:)` – der
        // übernimmt `istStandard` bei einer Neuanlage nie (siehe `ZahlungsquelleRepository`-Doku).
        try await zahlungsquelleRepo.standardZahlungsquelleSetzen(id: angelegteZahlungsquelle.metadaten.id, heute: tag)
        let vorhandeneZahlungsquelle = try #require(
            try await zahlungsquelleRepo.finden(id: angelegteZahlungsquelle.metadaten.id)
        )
        #expect(vorhandeneZahlungsquelle.istStandard == true)

        let speichervorgaengeVorher = await speicher.anzahlSpeichernAufrufe
        let eingaben = [StammdatenEinrichtung.ZahlungsquelleEingabe(name: "Bar", istStandard: true)]

        let hatEingerichtet = try await dienst(speicher).abschliessen(zahlungsquellen: eingaben, heute: tag)

        #expect(!hatEingerichtet)
        let kategorien = try await kategorieRepo.alle(einschliesslichArchivierter: true)
        #expect(kategorien.map(\.metadaten.id) == [vorhandeneKategorie.metadaten.id])

        let zahlungsquellenNachher = try await zahlungsquelleRepo.alle(einschliesslichArchivierter: true)
        #expect(
            zahlungsquellenNachher.map(\.name) == ["Girokonto"],
            "Kein „Bar“-Backfill in einem bereits befüllten Bestand (I-11)."
        )
        #expect(zahlungsquellenNachher == [vorhandeneZahlungsquelle], "Weder Markierung noch Metadaten ändern sich.")
        #expect(await speicher.anzahlSpeichernAufrufe == speichervorgaengeVorher, "Kein zusätzlicher Speichervorgang.")
    }

    @Test(
        "T-25: Eine Bestandsinstallation bleibt über einen echten Neustart (neuer SwiftDataSpeicher an derselben Store-Datei) unverändert – kein „Bar“, keine Duplizierung"
    )
    func testBestandsinstallationBleibtUeberEchtenNeustartUnveraendert() async throws {
        // App-Start-Ebene der Bar-spezifischen No-op-Zusicherung aus
        // `testNoOpBeiVorhandenemBestandAendertVorhandeneMarkierungNicht`: Hier nicht derselbe Actor
        // in einem In-Memory-Store, sondern ein dateibasierter Store, der geschlossen und mit einem
        // komplett frischen `SwiftDataSpeicher` erneut geöffnet wird – exakt das Muster, das
        // `AusgabenApp.initialisieren()` bei jedem echten App-Start durchläuft.
        let verzeichnis = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: verzeichnis, withIntermediateDirectories: true)
        let url = verzeichnis.appendingPathComponent("t25-bestandsinstallation.store")
        let tag = try heute()

        let vorhandeneKategorie: Kategorie
        let vorhandeneZahlungsquellen: [Zahlungsquelle]
        do {
            let ersterContainer = try AusgabenModelContainer.erzeugeAnURL(url)
            let ersterSpeicher = SwiftDataSpeicher(container: ersterContainer)
            let kategorieRepo: any KategorieRepository = ersterSpeicher
            let zahlungsquelleRepo: any ZahlungsquelleRepository = ersterSpeicher

            vorhandeneKategorie = try await kategorieRepo.speichern(
                Kategorie(metadaten: try testMetadaten(tag: tag), name: "Fremde Kategorie", sortierung: 0),
                heute: tag
            )
            let girokonto = try await zahlungsquelleRepo.speichern(
                Zahlungsquelle(metadaten: try testMetadaten(tag: tag), name: "Girokonto", sortierung: 0),
                heute: tag
            )
            try await zahlungsquelleRepo.standardZahlungsquelleSetzen(id: girokonto.metadaten.id, heute: tag)
            vorhandeneZahlungsquellen = try await zahlungsquelleRepo.alle(einschliesslichArchivierter: true)
        }

        // „Neustart": komplett neuer Container/Speicher an derselben Datei, wie ihn ein echter
        // App-Start erzeugen würde – derselbe Aufruf wie in `AusgabenApp.initialisieren()`.
        let neustartContainer = try AusgabenModelContainer.erzeugeAnURL(url)
        let neustartSpeicher = SwiftDataSpeicher(container: neustartContainer)
        let neustartKategorieRepo: any KategorieRepository = neustartSpeicher
        let neustartZahlungsquelleRepo: any ZahlungsquelleRepository = neustartSpeicher

        let hatEingerichtet = try await dienst(neustartSpeicher).abschliessen(
            zahlungsquellen: [StammdatenEinrichtung.ZahlungsquelleEingabe(name: "Bar", istStandard: true)],
            heute: tag
        )

        #expect(!hatEingerichtet)
        let kategorienNachher = try await neustartKategorieRepo.alle(einschliesslichArchivierter: true)
        #expect(
            kategorienNachher == [vorhandeneKategorie],
            "Weder Werte noch Metadaten der Bestandskategorie ändern sich über den Neustart."
        )

        let zahlungsquellenNachher = try await neustartZahlungsquelleRepo.alle(einschliesslichArchivierter: true)
        #expect(
            zahlungsquellenNachher.map(\.name) == ["Girokonto"],
            "Kein „Bar“ entsteht bei einer Bestandsinstallation, auch nicht über einen echten Neustart (I-11)."
        )
        #expect(
            zahlungsquellenNachher == vorhandeneZahlungsquellen,
            "Weder Markierung noch Metadaten der Bestandsquelle ändern sich über den Neustart."
        )
    }

    @Test("Wiederholung nach einem Fehler legt bei erneutem Versuch den vollständigen Bestand ohne Duplikate an")
    func testWiederholungNachFehlerBleibtKorrekt() async throws {
        let container = try AusgabenModelContainer.erzeugeInMemory()
        let speicher = SwiftDataSpeicher(container: container)
        let kategorieRepo: any KategorieRepository = speicher
        let zahlungsquelleRepo: any ZahlungsquelleRepository = speicher
        let eingaben = [StammdatenEinrichtung.ZahlungsquelleEingabe(name: "Girokonto")]

        await speicher.setzeNaechstenTestFehlerBeimSpeichern(InjizierterTestFehler.absichtlich)
        await #expect(throws: InjizierterTestFehler.absichtlich) {
            try await dienst(speicher).abschliessen(zahlungsquellen: eingaben, heute: heute())
        }

        // Kein injizierter Fehler mehr – der Wiederholungsversuch muss regulär durchlaufen.
        let hatEingerichtet = try await dienst(speicher).abschliessen(zahlungsquellen: eingaben, heute: heute())

        #expect(hatEingerichtet)
        let kategorien = try await kategorieRepo.alle(einschliesslichArchivierter: true)
        #expect(kategorien.count == StandardKategorien.alle.count)
        #expect(Set(kategorien.map(\.metadaten.id)).count == kategorien.count)

        let zahlungsquellen = try await zahlungsquelleRepo.alle(einschliesslichArchivierter: true)
        #expect(zahlungsquellen.map(\.name) == ["Girokonto"])

        // Die Änderungskennung des erfolgreichen Versuchs setzt sich lückenlos vom fehlgeschlagenen
        // Versuch fort (der Zähler wurde durch den fehlgeschlagenen `save()` nicht verbraucht, siehe
        // `testInjizierterFehlerHinterlaesstKeinenTeilbestand`) – zehn neue Entitäten, Revisionen 1...10.
        let alleRevisionen =
            (kategorien.map(\.metadaten.aenderungskennung.revision)
            + zahlungsquellen.map(\.metadaten.aenderungskennung.revision))
            .sorted()
        #expect(alleRevisionen == Array(1...10).map(Int64.init))
    }
}
