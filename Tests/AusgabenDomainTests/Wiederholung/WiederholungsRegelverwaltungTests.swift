import AusgabenDomain
import Foundation
import Testing

@Suite("WiederholungsRegelverwaltung")
struct WiederholungsRegelverwaltungTests {
    private func vorlage(betragCent: Int64 = 999) throws -> WiederholungsVorlage {
        WiederholungsVorlage(betrag: try Geldbetrag(cent: betragCent), kategorieID: UUID())
    }

    private func verwaltung(fake: WiederholungsSpeicherFake) -> WiederholungsRegelverwaltung {
        WiederholungsRegelverwaltung(anlage: fake, aenderung: fake, lauf: WiederholungsErzeugungsLauf(erzeugung: fake))
    }

    @Test("serieAnlegen legt Serie+Version an und liefert exakt die neu erzeugten Ausgaben dieser Serie")
    func testSerieAnlegenLiefertEigeneAusgaben() async throws {
        let fake = WiederholungsSpeicherFake()
        let heute = try tag(2026, 3, 1)
        let verwaltung = verwaltung(fake: fake)

        // Eine bereits existierende, unabhängige zweite Serie mit eigenen fälligen Terminen.
        let anlage: any WiederholungsRegelAnlage = fake
        _ = try await anlage.anlegen(
            name: "Andere Serie",
            startdatum: try tag(2026, 1, 1),
            intervall: try monatlich(),
            anker: nil,
            vorlage: try vorlage(betragCent: 111),
            nacherzeugungsWahl: .vergangeneTermineNacherzeugen,
            heute: heute
        )

        let ergebnis = try await verwaltung.serieAnlegen(
            name: "Neue Serie",
            startdatum: heute,
            intervall: try monatlich(),
            anker: nil,
            vorlage: try vorlage(betragCent: 500),
            nacherzeugungsWahl: nil,
            heute: heute
        )
        #expect(ergebnis.neueAusgaben.count == 1)
        #expect(ergebnis.neueAusgaben.first?.betrag.cent == 500)
        #expect(
            ergebnis.neueAusgaben.allSatisfy { $0.betrag.cent != 111 },
            "Ausgaben der zeitgleich existierenden anderen Serie dürfen nicht mit zurückgeliefert werden."
        )
    }

    @Test("regelAendern liefert exakt die neu erzeugten Ausgaben der geänderten Serie")
    func testRegelAendernLiefertEigeneAusgaben() async throws {
        let fake = WiederholungsSpeicherFake()
        let heute = try tag(2026, 3, 1)
        let verwaltung = verwaltung(fake: fake)

        let angelegt = try await verwaltung.serieAnlegen(
            name: nil,
            startdatum: heute,
            intervall: try monatlich(),
            anker: nil,
            vorlage: try vorlage(betragCent: 100),
            nacherzeugungsWahl: nil,
            heute: heute
        )
        #expect(angelegt.neueAusgaben.count == 1)

        let spaeterHeute = try tag(2026, 4, 1)
        let geaendert = try await verwaltung.regelAendern(
            serieID: angelegt.serie.metadaten.id,
            stichtag: spaeterHeute,
            neueVorlage: try vorlage(betragCent: 200),
            neuerZeitplan: nil,
            heute: spaeterHeute
        )
        #expect(geaendert.neueAusgaben.count == 1)
        #expect(geaendert.neueAusgaben.first?.betrag.cent == 200)
    }
}
