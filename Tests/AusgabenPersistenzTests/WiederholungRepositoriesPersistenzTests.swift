import AusgabenDomain
import Foundation
import Testing

@testable import AusgabenPersistenz

/// Persistenztests für die vier neuen Repository-Protokolle gegen einen echten
/// In-Memory-SwiftData-Rundlauf (analog `HaendlerRepositoryPersistenzTests` etc.).
@Suite("Wiederholungs-Repositories – Persistenz")
struct WiederholungRepositoriesPersistenzTests {
    private func heute() throws -> Kalendertag { try Kalendertag(jahr: 2026, monat: 3, tag: 1) }

    private func serie(erzeugungAb: Kalendertag) -> WiederholungsSerie {
        WiederholungsSerie(metadaten: .neuAngelegt(heute: erzeugungAb), name: "Miete", erzeugungAb: erzeugungAb)
    }

    private func version(serieID: UUID, wirksamAb: Kalendertag, betragCent: Int64 = 999) throws
        -> WiederholungsRegelVersion
    {
        try WiederholungsRegelVersion(
            metadaten: .neuAngelegt(heute: wirksamAb),
            serieID: serieID,
            wirksamAb: wirksamAb,
            wirksamBis: nil,
            intervall: try Wiederholungsintervall(einheit: .monate, vielfaches: 1),
            anker: try Terminanker(tagImMonat: wirksamAb.tag),
            vorlage: WiederholungsVorlage(betrag: try Geldbetrag(cent: betragCent), kategorieID: UUID())
        )
    }

    @Test("WiederholungsSerieRepository: Revisionsvergabe bei Neuanlage und Aktualisierung")
    func testSerieRevisionsvergabe() async throws {
        let speicher = try neuerSpeicher()
        let repository: any WiederholungsSerieRepository = speicher
        let tag = try heute()
        let neu = try await repository.speichern(serie(erzeugungAb: tag), heute: tag)
        #expect(neu.metadaten.aenderungskennung.revision == 1)

        let aktualisiert = try await repository.speichern(
            WiederholungsSerie(metadaten: neu.metadaten, name: "Miete (geändert)", erzeugungAb: tag),
            heute: tag
        )
        #expect(aktualisiert.metadaten.aenderungskennung.revision == 2)
        #expect(try await repository.finden(id: neu.metadaten.id)?.name == "Miete (geändert)")
        #expect(try await repository.alle().count == 1)
    }

    @Test("WiederholungsRegelVersionRepository: versionen(serieID:) liefert aufsteigend nach wirksamAb sortiert")
    func testVersionenSortiertNachWirksamAb() async throws {
        let speicher = try neuerSpeicher()
        let serieRepo: any WiederholungsSerieRepository = speicher
        let versionRepo: any WiederholungsRegelVersionRepository = speicher
        let tag = try heute()
        let angelegteSerie = try await serieRepo.speichern(serie(erzeugungAb: tag), heute: tag)

        let spaetereVersion = try await versionRepo.speichern(
            try version(serieID: angelegteSerie.metadaten.id, wirksamAb: try Kalendertag(jahr: 2026, monat: 6, tag: 1)),
            heute: tag
        )
        #expect(spaetereVersion.metadaten.aenderungskennung.revision == 2, "Nach der Serie (Revision 1) vergeben.")
        let frueherVersion = try await versionRepo.speichern(
            try version(serieID: angelegteSerie.metadaten.id, wirksamAb: tag),
            heute: tag
        )
        #expect(frueherVersion.metadaten.aenderungskennung.revision == 3)
        let aktualisiert = try await versionRepo.speichern(
            try WiederholungsRegelVersion(
                metadaten: frueherVersion.metadaten,
                serieID: frueherVersion.serieID,
                wirksamAb: frueherVersion.wirksamAb,
                wirksamBis: frueherVersion.wirksamBis,
                intervall: frueherVersion.intervall,
                anker: frueherVersion.anker,
                vorlage: WiederholungsVorlage(betrag: try Geldbetrag(cent: 4242), kategorieID: UUID())
            ),
            heute: tag
        )
        #expect(aktualisiert.metadaten.aenderungskennung.revision == 4, "Aktualisierung erhält eine neue Revision.")

        let alle = try await versionRepo.versionen(serieID: angelegteSerie.metadaten.id)
        #expect(alle.map(\.metadaten.id) == [frueherVersion.metadaten.id, spaetereVersion.metadaten.id])
    }

    @Test(
        "WiederholungsVorkommnisRepository: K1-Eindeutigkeit (serieID, faelligkeitsdatum) über echten SwiftData-Rundlauf"
    )
    func testVorkommnisK1Eindeutigkeit() async throws {
        let speicher = try neuerSpeicher()
        let repository: any WiederholungsVorkommnisRepository = speicher
        let tag = try heute()
        let serieID = UUID()
        let erstes = try WiederholungsVorkommnis(
            metadaten: .neuAngelegt(heute: tag),
            serieID: serieID,
            faelligkeitsdatum: tag,
            status: .uebersprungen,
            erzeugendeVersionID: UUID(),
            ausgabeID: nil
        )
        let gespeichertesErstes = try await repository.speichern(erstes, heute: tag)
        #expect(gespeichertesErstes.metadaten.aenderungskennung.revision == 1)
        let aktualisiert = try await repository.speichern(gespeichertesErstes.alsAusnahmeMarkiert(), heute: tag)
        #expect(aktualisiert.metadaten.aenderungskennung.revision == 2, "Aktualisierung erhält eine neue Revision.")

        let konfliktierendes = try WiederholungsVorkommnis(
            metadaten: .neuAngelegt(heute: tag),
            serieID: serieID,
            faelligkeitsdatum: tag,
            status: .uebersprungen,
            erzeugendeVersionID: UUID(),
            ausgabeID: nil
        )
        await #expect(throws: WiederholungsVorkommnisFehler.terminBereitsVorhanden) {
            _ = try await repository.speichern(konfliktierendes, heute: tag)
        }

        // Dasselbe Datum unter einer anderen Serie ist kein Konflikt.
        let andereSerie = try WiederholungsVorkommnis(
            metadaten: .neuAngelegt(heute: tag),
            serieID: UUID(),
            faelligkeitsdatum: tag,
            status: .uebersprungen,
            erzeugendeVersionID: UUID(),
            ausgabeID: nil
        )
        _ = try await repository.speichern(andereSerie, heute: tag)
        #expect(try await repository.vorkommnisse(serieID: serieID).count == 1)
    }

    @Test(
        "WiederholungsVorkommnisRepository: vorkommnis(ausgabeID:) findet das korrekte Vorkommnis über einen echten SwiftData-Rundlauf (P8-Akzeptanzmatrix Entscheidung 3)"
    )
    func testVorkommnisAusgabeIDRueckwaertssuche() async throws {
        let speicher = try neuerSpeicher()
        let repository: any WiederholungsVorkommnisRepository = speicher
        let tag = try heute()
        let serieID = UUID()
        let erzeugendeVersionID = UUID()
        let ersteAusgabeID = UUID()
        let zweiteAusgabeID = UUID()

        // Dieselbe Serie mit mehreren Vorkommnissen (Opus-Review-Befund N-8): die vorherige Fassung
        // verwendete für jedes Vorkommnis eine eigene serieID und konnte deshalb eine versehentliche
        // Rückgabe über alle Vorkommnisse einer Serie hinweg nicht ausschließen.
        let erstes = try WiederholungsVorkommnis(
            metadaten: .neuAngelegt(heute: tag),
            serieID: serieID,
            faelligkeitsdatum: tag,
            status: .erzeugt,
            erzeugendeVersionID: erzeugendeVersionID,
            ausgabeID: ersteAusgabeID
        )
        let gespeichertesErstes = try await repository.speichern(erstes, heute: tag)

        let zweiteFaelligkeit = try Kalendertag(jahr: 2026, monat: 4, tag: 1)
        let zweites = try WiederholungsVorkommnis(
            metadaten: .neuAngelegt(heute: zweiteFaelligkeit),
            serieID: serieID,
            faelligkeitsdatum: zweiteFaelligkeit,
            status: .erzeugt,
            erzeugendeVersionID: erzeugendeVersionID,
            ausgabeID: zweiteAusgabeID
        )
        let gespeichertesZweites = try await repository.speichern(zweites, heute: zweiteFaelligkeit)

        // Negativkontrolle: ein drittes, übersprungenes Vorkommnis derselben Serie ohne ausgabeID
        // (der validierende Initialisierer erzwingt `ausgabeID == nil` außer bei `.erzeugt`) darf bei
        // keiner der beiden Suchen als Treffer erscheinen.
        let dritteFaelligkeit = try Kalendertag(jahr: 2026, monat: 5, tag: 1)
        let drittesOhneAusgabe = try WiederholungsVorkommnis(
            metadaten: .neuAngelegt(heute: dritteFaelligkeit),
            serieID: serieID,
            faelligkeitsdatum: dritteFaelligkeit,
            status: .uebersprungen,
            erzeugendeVersionID: erzeugendeVersionID,
            ausgabeID: nil
        )
        _ = try await repository.speichern(drittesOhneAusgabe, heute: dritteFaelligkeit)

        let gefundenErstes = try await repository.vorkommnis(ausgabeID: ersteAusgabeID)
        #expect(gefundenErstes?.metadaten.id == gespeichertesErstes.metadaten.id)

        let gefundenZweites = try await repository.vorkommnis(ausgabeID: zweiteAusgabeID)
        #expect(gefundenZweites?.metadaten.id == gespeichertesZweites.metadaten.id)

        let unbekannt = try await repository.vorkommnis(ausgabeID: UUID())
        #expect(unbekannt == nil, "Eine unbekannte oder manuell erfasste ausgabeID liefert nil, keinen Fehler.")
    }

    @Test("Wiederholungspause: Rundtrip inklusive fortgesetzt(ab:)")
    func testPauseRundtrip() async throws {
        let speicher = try neuerSpeicher()
        let repository: any WiederholungspauseRepository = speicher
        let tag = try heute()
        let serieID = UUID()
        let offenePause = try Wiederholungspause(
            metadaten: .neuAngelegt(heute: tag), serieID: serieID, von: tag, bis: nil)
        let gespeichert = try await repository.speichern(offenePause, heute: tag)
        #expect(gespeichert.bis == nil)
        #expect(gespeichert.metadaten.aenderungskennung.revision == 1)

        let fortsetzungsdatum = try Kalendertag(jahr: 2026, monat: 6, tag: 1)
        let fortgesetzt = try await repository.speichern(
            gespeichert.fortgesetzt(ab: fortsetzungsdatum), heute: fortsetzungsdatum)
        #expect(fortgesetzt.bis == (try Kalendertag(jahr: 2026, monat: 5, tag: 31)))
        #expect(fortgesetzt.metadaten.aenderungskennung.revision == 2, "Aktualisierung erhält eine neue Revision.")
        #expect(try await repository.pausen(serieID: serieID).count == 1)
    }
}
