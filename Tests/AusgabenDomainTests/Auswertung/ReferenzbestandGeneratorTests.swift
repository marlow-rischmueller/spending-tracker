import AusgabenDomain
import AusgabenTestunterstuetzung
import Foundation
import Testing

@Suite("ReferenzbestandGenerator")
struct ReferenzbestandGeneratorTests {
    @Test("Erzeugt exakt die spezifizierte Anzahl Kategorien, Händler und Ausgaben")
    func testAnzahl() throws {
        let bestand = try ReferenzbestandGenerator.erzeugen()

        #expect(bestand.kategorien.count == ReferenzbestandGenerator.anzahlKategorien)
        #expect(bestand.haendler.count == ReferenzbestandGenerator.anzahlHaendler)
        #expect(bestand.ausgaben.count == ReferenzbestandGenerator.anzahlAusgaben)
        #expect(!bestand.unterkategorien.isEmpty)
    }

    @Test("Alle Ausgaben liegen innerhalb des 5-Jahres-Fensters und nie in der Zukunft")
    func testWertebereichsgrenzen() throws {
        let bestand = try ReferenzbestandGenerator.erzeugen()
        let heute = ReferenzbestandGenerator.heute
        let fensterStart = heute.plus(jahre: -ReferenzbestandGenerator.jahreZeitraum, anker: heute.tag).plus(tage: 1)

        for ausgabe in bestand.ausgaben {
            #expect(ausgabe.datum <= heute)
            #expect(ausgabe.datum >= fensterStart)
            #expect(ausgabe.betrag.cent >= Geldbetrag.minimumCent)
            #expect(ausgabe.betrag.cent <= Geldbetrag.maximumCent)
        }
    }

    @Test("Jede Unterkategorie-Referenz einer Ausgabe gehört zur referenzierten Hauptkategorie")
    func testUnterkategorieGehoertZurHauptkategorie() throws {
        let bestand = try ReferenzbestandGenerator.erzeugen()
        let elternKategorieNachUnterkategorie = Dictionary(
            uniqueKeysWithValues: bestand.unterkategorien.map { ($0.metadaten.id, $0.elternKategorieID) }
        )

        for ausgabe in bestand.ausgaben {
            guard let unterkategorieID = ausgabe.unterkategorieID else { continue }
            #expect(elternKategorieNachUnterkategorie[unterkategorieID] == ausgabe.kategorieID)
        }
    }

    /// T-9 (Opus-Review-Befund, P9): Vor dieser Nachbesserung prüfte dieser Test nur `id`/`betrag`/
    /// `datum` – eine Verschiebung nur der Kategorie-, Unterkategorie-, Händler- oder
    /// Herkunft-Zuordnung zwischen zwei Aufrufen desselben Seeds wäre unentdeckt geblieben und hätte
    /// den eingecheckten Fixture-Store (der nur einmalig erzeugt und danach gegen einen erneuten Aufruf
    /// verglichen wird, siehe T-1) still von `ReferenzbestandGenerator.erzeugen()` entkoppelt.
    @Test("Zwei Aufrufe mit demselben Seed liefern ein identisches Ergebnis")
    func testDeterminismus() throws {
        let erster = try ReferenzbestandGenerator.erzeugen(seed: 7)
        let zweiter = try ReferenzbestandGenerator.erzeugen(seed: 7)

        #expect(erster.kategorien.map(\.metadaten.id) == zweiter.kategorien.map(\.metadaten.id))
        #expect(erster.unterkategorien.map(\.metadaten.id) == zweiter.unterkategorien.map(\.metadaten.id))
        #expect(erster.unterkategorien.map(\.elternKategorieID) == zweiter.unterkategorien.map(\.elternKategorieID))
        #expect(erster.haendler.map(\.metadaten.id) == zweiter.haendler.map(\.metadaten.id))
        #expect(erster.ausgaben.map(\.metadaten.id) == zweiter.ausgaben.map(\.metadaten.id))
        #expect(erster.ausgaben.map(\.betrag) == zweiter.ausgaben.map(\.betrag))
        #expect(erster.ausgaben.map(\.datum) == zweiter.ausgaben.map(\.datum))
        #expect(erster.ausgaben.map(\.kategorieID) == zweiter.ausgaben.map(\.kategorieID))
        #expect(erster.ausgaben.map(\.unterkategorieID) == zweiter.ausgaben.map(\.unterkategorieID))
        #expect(erster.ausgaben.map(\.haendlerID) == zweiter.ausgaben.map(\.haendlerID))
        #expect(erster.ausgaben.map(\.herkunft) == zweiter.ausgaben.map(\.herkunft))
        #expect(erster.ausgaben.map(\.notiz) == zweiter.ausgaben.map(\.notiz))
    }

    @Test("Zwei unterschiedliche Seeds liefern unterschiedliche IDs")
    func testUnterschiedlicherSeedLiefertAnderesErgebnis() throws {
        let erster = try ReferenzbestandGenerator.erzeugen(seed: 1)
        let zweiter = try ReferenzbestandGenerator.erzeugen(seed: 2)

        #expect(erster.ausgaben.map(\.metadaten.id) != zweiter.ausgaben.map(\.metadaten.id))
    }
}
