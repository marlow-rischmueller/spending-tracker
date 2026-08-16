import AusgabenDomain
import Foundation
import Testing

@testable import AusgabenPersistenz

/// Ein absichtlicher, eindeutig identifizierbarer Testfehler für
/// `SwiftDataSpeicher.naechsterTestFehlerBeimSpeichern`.
private enum InjizierterTestFehler: Error, Equatable {
    case absichtlich
}

/// P5-Nachbesserung (Opus-Review-Befund B-4): `ErfassungDetailAnsicht` speicherte einen freitextlich
/// eingetragenen neuen Händler und die zugehörige Ausgabe ursprünglich über zwei getrennte
/// `speichern(_:heute:)`-Aufrufe. Schlug der zweite (die Ausgabe) fehl, blieb der bereits gespeicherte
/// Händler dauerhaft unreferenziert zurück. Diese Suite belegt, dass `AusgabeErfassung.speichern(...)`
/// – analog zu `ErsteinrichtungAbschluss` (P4-Nachbesserung) – beides in genau einer Transaktion
/// schreibt: entweder entstehen Händler und Ausgabe gemeinsam, oder keins von beidem.
@Suite("AusgabeErfassung – Persistenz")
struct AusgabeErfassungPersistenzTests {
    private func heute() throws -> Kalendertag { try Kalendertag(jahr: 2026, monat: 8, tag: 14) }

    private func kategorie(tag: Kalendertag) throws -> Kategorie {
        try Kategorie(metadaten: try testMetadaten(tag: tag), name: "Freizeit", sortierung: 0)
    }

    private func neuerHaendlerWert(name: String, heute: Kalendertag) throws -> Haendler {
        try Haendler(metadaten: .neuAngelegt(heute: heute), anzeigename: name)
    }

    private func ausgabe(kategorieID: UUID, haendlerID: UUID?, heute: Kalendertag) throws -> Ausgabe {
        try Ausgabe(
            metadaten: .neuAngelegt(heute: heute),
            betrag: Geldbetrag(cent: 1_599),
            datum: heute,
            heute: heute,
            kategorieID: kategorieID,
            haendlerID: haendlerID,
            notiz: "Kinoabend"
        )
    }

    @Test("Ein erfolgreicher Ablauf persistiert die Händler-ID und alle Ausgabendetails korrekt")
    func testErfolgreicherAblaufPersistiertHaendlerUndAusgabendetails() async throws {
        let speicher = try neuerSpeicher()
        let kategorieRepo: any KategorieRepository = speicher
        let haendlerRepo: any HaendlerRepository = speicher
        let ausgabeRepo: any AusgabeRepository = speicher
        let erfassung: any AusgabeErfassung = speicher
        let tag = try heute()

        let angelegteKategorie = try await kategorieRepo.speichern(kategorie(tag: tag), heute: tag)
        let neuerHaendler = try neuerHaendlerWert(name: "Cineplex", heute: tag)
        let neueAusgabe = try ausgabe(
            kategorieID: angelegteKategorie.metadaten.id,
            haendlerID: neuerHaendler.metadaten.id,
            heute: tag
        )

        let gespeichert = try await erfassung.speichern(neueAusgabe, neuerHaendler: neuerHaendler, heute: tag)

        #expect(gespeichert.betrag.cent == 1_599)
        #expect(gespeichert.notiz == "Kinoabend")
        #expect(gespeichert.haendlerID == neuerHaendler.metadaten.id)
        #expect(gespeichert.metadaten.aenderungskennung.revision >= 1)

        let gefundeneAusgabe = try #require(await ausgabeRepo.finden(id: neueAusgabe.metadaten.id))
        #expect(gefundeneAusgabe.betrag.cent == 1_599)
        #expect(gefundeneAusgabe.datum == tag)
        #expect(gefundeneAusgabe.kategorieID == angelegteKategorie.metadaten.id)
        #expect(gefundeneAusgabe.haendlerID == neuerHaendler.metadaten.id)
        #expect(gefundeneAusgabe.notiz == "Kinoabend")
        #expect(gefundeneAusgabe.herkunft == .manuell)

        let gefundenerHaendler = try #require(await haendlerRepo.finden(id: neuerHaendler.metadaten.id))
        #expect(gefundenerHaendler.anzeigename == "Cineplex")
        #expect(gefundenerHaendler.archiviert == false)
    }

    @Test("Beide Entitäten entstehen in genau einem save() – nicht in zwei getrennten")
    func testGenauEinSaveAufrufFuerHaendlerUndAusgabe() async throws {
        let speicher = try neuerSpeicher()
        let kategorieRepo: any KategorieRepository = speicher
        let erfassung: any AusgabeErfassung = speicher
        let tag = try heute()
        let angelegteKategorie = try await kategorieRepo.speichern(kategorie(tag: tag), heute: tag)
        let neuerHaendler = try neuerHaendlerWert(name: "Rewe", heute: tag)
        let neueAusgabe = try ausgabe(
            kategorieID: angelegteKategorie.metadaten.id,
            haendlerID: neuerHaendler.metadaten.id,
            heute: tag
        )

        let anzahlVorher = await speicher.anzahlSpeichernAufrufe
        try await erfassung.speichern(neueAusgabe, neuerHaendler: neuerHaendler, heute: tag)
        let anzahlNachher = await speicher.anzahlSpeichernAufrufe

        #expect(anzahlNachher - anzahlVorher == 1)
    }

    @Test(
        "Ein injizierter Speicherfehler hinterlässt weder Händler noch Ausgabe noch einen fortgeschriebenen Zähler"
    )
    func testInjizierterFehlerHinterlaesstWederHaendlerNochAusgabeNochZaehler() async throws {
        let container = try AusgabenModelContainer.erzeugeInMemory()
        let speicher = SwiftDataSpeicher(container: container)
        let kategorieRepo: any KategorieRepository = speicher
        let haendlerRepo: any HaendlerRepository = speicher
        let ausgabeRepo: any AusgabeRepository = speicher
        let erfassung: any AusgabeErfassung = speicher
        let tag = try heute()

        let angelegteKategorie = try await kategorieRepo.speichern(kategorie(tag: tag), heute: tag)
        let zaehlerVorFehler = try await speicher.lesen().lokalerZaehler
        let neuerHaendler = try neuerHaendlerWert(name: "Edeka", heute: tag)
        let neueAusgabe = try ausgabe(
            kategorieID: angelegteKategorie.metadaten.id,
            haendlerID: neuerHaendler.metadaten.id,
            heute: tag
        )

        await speicher.setzeNaechstenTestFehlerBeimSpeichern(InjizierterTestFehler.absichtlich)
        await #expect(throws: InjizierterTestFehler.absichtlich) {
            try await erfassung.speichern(neueAusgabe, neuerHaendler: neuerHaendler, heute: tag)
        }

        // Zunächst über denselben Actor/Context (schnelles, unmittelbares Feedback) …
        #expect(try await haendlerRepo.finden(id: neuerHaendler.metadaten.id) == nil)
        #expect(try await ausgabeRepo.finden(id: neueAusgabe.metadaten.id) == nil)
        let zustandNachher = try await speicher.lesen()
        #expect(zustandNachher.lokalerZaehler == zaehlerVorFehler)

        // … und entscheidend zusätzlich über einen völlig frischen `SwiftDataSpeicher` gegen denselben
        // `ModelContainer`: Ein neuer `ModelContext` sieht ausschließlich tatsächlich persistierte
        // Daten, keine ungespeicherten Änderungen des ursprünglichen Actors.
        let frischerSpeicher = SwiftDataSpeicher(container: container)
        let frischesHaendlerRepo: any HaendlerRepository = frischerSpeicher
        let frischesAusgabeRepo: any AusgabeRepository = frischerSpeicher
        #expect(try await frischesHaendlerRepo.finden(id: neuerHaendler.metadaten.id) == nil)
        #expect(try await frischesAusgabeRepo.finden(id: neueAusgabe.metadaten.id) == nil)
        #expect(try await frischerSpeicher.lesen().lokalerZaehler == zaehlerVorFehler)
    }

    @Test("Wiederholung nach einem Fehler erzeugt keinen doppelten Händler")
    func testWiederholungNachFehlerErzeugtKeinenDoppelhaendler() async throws {
        let container = try AusgabenModelContainer.erzeugeInMemory()
        let speicher = SwiftDataSpeicher(container: container)
        let kategorieRepo: any KategorieRepository = speicher
        let haendlerRepo: any HaendlerRepository = speicher
        let ausgabeRepo: any AusgabeRepository = speicher
        let erfassung: any AusgabeErfassung = speicher
        let tag = try heute()

        let angelegteKategorie = try await kategorieRepo.speichern(kategorie(tag: tag), heute: tag)
        let neuerHaendler = try neuerHaendlerWert(name: "Aldi", heute: tag)
        let neueAusgabe = try ausgabe(
            kategorieID: angelegteKategorie.metadaten.id,
            haendlerID: neuerHaendler.metadaten.id,
            heute: tag
        )

        await speicher.setzeNaechstenTestFehlerBeimSpeichern(InjizierterTestFehler.absichtlich)
        await #expect(throws: InjizierterTestFehler.absichtlich) {
            try await erfassung.speichern(neueAusgabe, neuerHaendler: neuerHaendler, heute: tag)
        }

        // Wiederholung mit demselben `Haendler`-Wert (identische ID) wie beim ersten, fehlgeschlagenen
        // Versuch. Das bildet nicht den tatsächlichen UI-Wiederholungspfad nach: `ErfassungDetailAnsicht`
        // setzt `ausgewaehlteHaendlerID` erst NACH erfolgreichem Speichern, ein erneuter Versuch nach
        // einem Fehlschlag konstruiert dort also einen neuen `Haendler` mit neuer UUID. Dieser Test
        // prüft stattdessen direkt die Idempotenz der Operation selbst für genau diesen Fall – Aufruf
        // mit identischem Händlerwert NACH einem fehlgeschlagenen ersten Versuch darf trotzdem nur einen
        // Händler erzeugen. Nach einem *erfolgreichen* ersten Aufruf gilt das nicht mehr: Ein zweiter
        // Aufruf mit demselben `neuerHaendler`-Wert würde `AusgabeErfassungFehler.haendlerExistiertBereits`
        // auslösen (siehe `testNeuerHaendlerMitBereitsVergebenerIDWirdAbgelehnt`). Kein injizierter
        // Fehler mehr – der Wiederholungsversuch muss regulär durchlaufen.
        let gespeichert = try await erfassung.speichern(neueAusgabe, neuerHaendler: neuerHaendler, heute: tag)
        #expect(gespeichert.haendlerID == neuerHaendler.metadaten.id)

        let alleHaendler = try await haendlerRepo.alle(einschliesslichArchivierter: true)
        #expect(alleHaendler.map(\.metadaten.id) == [neuerHaendler.metadaten.id], "Es darf nur ein Händler entstehen.")

        let gefundeneAusgabe = try #require(await ausgabeRepo.finden(id: neueAusgabe.metadaten.id))
        #expect(gefundeneAusgabe.haendlerID == neuerHaendler.metadaten.id)

        // Der fehlgeschlagene Versuch verbraucht keine Revision aus dem Installationszähler: Die
        // Kategorie hat bereits Revision 1 erhalten, der fehlgeschlagene Erfassungsversuch keine
        // weitere verbraucht – die Revisionen des erfolgreichen Versuchs (Händler + Ausgabe) setzen
        // sich deshalb lückenlos mit 2 und 3 fort.
        let revisionen = [
            alleHaendler[0].metadaten.aenderungskennung.revision,
            gefundeneAusgabe.metadaten.aenderungskennung.revision,
        ].sorted()
        #expect(revisionen == [2, 3])
    }

    @Test("speichern ohne neuen Händler aktualisiert nur die Ausgabe (Bearbeiten eines bestehenden Händlerbezugs)")
    func testErfassungOhneNeuenHaendlerAktualisiertNurDieAusgabe() async throws {
        let speicher = try neuerSpeicher()
        let kategorieRepo: any KategorieRepository = speicher
        let haendlerRepo: any HaendlerRepository = speicher
        let erfassung: any AusgabeErfassung = speicher
        let tag = try heute()

        let angelegteKategorie = try await kategorieRepo.speichern(kategorie(tag: tag), heute: tag)
        let bestehenderHaendler = try await haendlerRepo.speichern(
            Haendler(metadaten: .neuAngelegt(heute: tag), anzeigename: "Bestehend"),
            heute: tag
        )
        let neueAusgabe = try ausgabe(
            kategorieID: angelegteKategorie.metadaten.id,
            haendlerID: bestehenderHaendler.metadaten.id,
            heute: tag
        )

        let gespeichert = try await erfassung.speichern(neueAusgabe, neuerHaendler: nil, heute: tag)

        #expect(gespeichert.haendlerID == bestehenderHaendler.metadaten.id)
        let alleHaendler = try await haendlerRepo.alle(einschliesslichArchivierter: true)
        #expect(alleHaendler.count == 1, "Ohne neuerHaendler darf kein zusätzlicher Händler entstehen.")
    }

    @Test("Eine Ausgabe, deren haendlerID nicht auf den übergebenen neuen Händler zeigt, wird abgelehnt")
    func testHaendlerIDStimmtNichtUebereinWirdAbgelehnt() async throws {
        let speicher = try neuerSpeicher()
        let kategorieRepo: any KategorieRepository = speicher
        let haendlerRepo: any HaendlerRepository = speicher
        let ausgabeRepo: any AusgabeRepository = speicher
        let erfassung: any AusgabeErfassung = speicher
        let tag = try heute()

        let angelegteKategorie = try await kategorieRepo.speichern(kategorie(tag: tag), heute: tag)
        let neuerHaendler = try neuerHaendlerWert(name: "Netto", heute: tag)
        // haendlerID der Ausgabe zeigt bewusst auf eine andere ID als der übergebene neue Händler.
        let inkonsistenteAusgabe = try ausgabe(
            kategorieID: angelegteKategorie.metadaten.id,
            haendlerID: UUID(),
            heute: tag
        )

        await #expect(throws: AusgabeErfassungFehler.haendlerIDStimmtNichtUeberein) {
            try await erfassung.speichern(inkonsistenteAusgabe, neuerHaendler: neuerHaendler, heute: tag)
        }

        // Vorbedingung wird vor jeder Kontextmutation geprüft: kein Teilzustand.
        #expect(try await haendlerRepo.finden(id: neuerHaendler.metadaten.id) == nil)
        #expect(try await ausgabeRepo.finden(id: inkonsistenteAusgabe.metadaten.id) == nil)
    }

    @Test("Ein neuerHaendler mit bereits vergebener ID wird abgelehnt, statt einen doppelten Datensatz anzulegen")
    func testNeuerHaendlerMitBereitsVergebenerIDWirdAbgelehnt() async throws {
        let speicher = try neuerSpeicher()
        let kategorieRepo: any KategorieRepository = speicher
        let haendlerRepo: any HaendlerRepository = speicher
        let ausgabeRepo: any AusgabeRepository = speicher
        let erfassung: any AusgabeErfassung = speicher
        let tag = try heute()

        let angelegteKategorie = try await kategorieRepo.speichern(kategorie(tag: tag), heute: tag)
        let bestehenderHaendler = try await haendlerRepo.speichern(
            Haendler(metadaten: .neuAngelegt(heute: tag), anzeigename: "Bestehend"),
            heute: tag
        )
        // `neuerHaendler` behauptet fälschlich, eine Neuanlage zu sein, trägt aber die ID eines bereits
        // gespeicherten Händlers – ein Vertragsbruch des Aufrufers, den `speichern(...)` selbst
        // verhindern muss (nicht nur dokumentieren), sonst entstünden zwei `SDHaendler`-Zeilen mit
        // identischer ID.
        let widerspruechlicheMetadaten = try EntitaetsMetadaten(
            id: bestehenderHaendler.metadaten.id,
            erstelltAm: tag,
            geaendertAm: tag,
            aenderungskennung: Aenderungskennung(revision: 0, geraeteID: UUID())
        )
        let widerspruechlicherHaendler = try Haendler(
            metadaten: widerspruechlicheMetadaten,
            anzeigename: "Bestehend (Duplikat)"
        )
        let neueAusgabe = try ausgabe(
            kategorieID: angelegteKategorie.metadaten.id,
            haendlerID: bestehenderHaendler.metadaten.id,
            heute: tag
        )

        await #expect(throws: AusgabeErfassungFehler.haendlerExistiertBereits) {
            try await erfassung.speichern(neueAusgabe, neuerHaendler: widerspruechlicherHaendler, heute: tag)
        }

        #expect(
            try await ausgabeRepo.finden(id: neueAusgabe.metadaten.id) == nil,
            "Kein Teilzustand: auch die Ausgabe darf nicht entstehen.")
        let alleHaendler = try await haendlerRepo.alle(einschliesslichArchivierter: true)
        #expect(alleHaendler.count == 1, "Es darf weiterhin nur der ursprüngliche Händler existieren.")
        let unveraenderterHaendler = try #require(await haendlerRepo.finden(id: bestehenderHaendler.metadaten.id))
        #expect(
            unveraenderterHaendler.anzeigename == "Bestehend", "Der bestehende Händler darf nicht überschrieben werden."
        )
    }

    @Test("Eine bestehende Ausgabe kann beim Aktualisieren gleichzeitig mit einem neuen Händler verknüpft werden")
    func testBestehendeAusgabeAktualisierenMitNeuemHaendlerFunktioniertAtomar() async throws {
        let speicher = try neuerSpeicher()
        let kategorieRepo: any KategorieRepository = speicher
        let haendlerRepo: any HaendlerRepository = speicher
        let ausgabeRepo: any AusgabeRepository = speicher
        let erfassung: any AusgabeErfassung = speicher
        let tag = try heute()

        let angelegteKategorie = try await kategorieRepo.speichern(kategorie(tag: tag), heute: tag)
        // Zunächst ohne Händlerbezug anlegen (z. B. Schnellerfassung ohne Händlereingabe) – der
        // produktive F-09-Fall „bestehende Ausgabe öffnen und einen Händler nachtragen" muss denselben
        // atomaren Pfad wie die Neuanlage durchlaufen.
        let urspruenglicheAusgabe = try await ausgabeRepo.speichern(
            ausgabe(kategorieID: angelegteKategorie.metadaten.id, haendlerID: nil, heute: tag), heute: tag
        )

        let neuerHaendler = try neuerHaendlerWert(name: "Späti", heute: tag)
        let aktualisierteAusgabe = try Ausgabe(
            metadaten: urspruenglicheAusgabe.metadaten,
            betrag: urspruenglicheAusgabe.betrag,
            datum: urspruenglicheAusgabe.datum,
            heute: tag,
            kategorieID: urspruenglicheAusgabe.kategorieID,
            haendlerID: neuerHaendler.metadaten.id,
            notiz: urspruenglicheAusgabe.notiz,
            herkunft: urspruenglicheAusgabe.herkunft,
            geloeschtAm: urspruenglicheAusgabe.geloeschtAm
        )

        let gespeichert = try await erfassung.speichern(aktualisierteAusgabe, neuerHaendler: neuerHaendler, heute: tag)
        #expect(gespeichert.haendlerID == neuerHaendler.metadaten.id)

        let gefundeneAusgabe = try #require(await ausgabeRepo.finden(id: urspruenglicheAusgabe.metadaten.id))
        #expect(gefundeneAusgabe.haendlerID == neuerHaendler.metadaten.id)
        #expect(
            gefundeneAusgabe.metadaten.aenderungskennung.revision
                > urspruenglicheAusgabe.metadaten.aenderungskennung.revision,
            "Das Aktualisieren muss eine neue Revision derselben Ausgabe erzeugen, keine zweite Zeile."
        )
        let alleAusgaben = try await ausgabeRepo.suchen(AusgabenFilter(), sortierung: .datumAbsteigend)
        #expect(alleAusgaben.count == 1, "Es darf weiterhin nur eine Ausgabe existieren.")

        let gefundenerHaendler = try #require(await haendlerRepo.finden(id: neuerHaendler.metadaten.id))
        #expect(gefundenerHaendler.anzeigename == "Späti")
    }
}
