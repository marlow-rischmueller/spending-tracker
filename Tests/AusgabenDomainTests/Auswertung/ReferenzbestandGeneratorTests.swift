import AusgabenDomain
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

    @Test("Zwei Aufrufe mit demselben Seed liefern ein identisches Ergebnis")
    func testDeterminismus() throws {
        let erster = try ReferenzbestandGenerator.erzeugen(seed: 7)
        let zweiter = try ReferenzbestandGenerator.erzeugen(seed: 7)

        #expect(erster.kategorien.map(\.metadaten.id) == zweiter.kategorien.map(\.metadaten.id))
        #expect(erster.unterkategorien.map(\.metadaten.id) == zweiter.unterkategorien.map(\.metadaten.id))
        #expect(erster.haendler.map(\.metadaten.id) == zweiter.haendler.map(\.metadaten.id))
        #expect(erster.ausgaben.map(\.metadaten.id) == zweiter.ausgaben.map(\.metadaten.id))
        #expect(erster.ausgaben.map(\.betrag) == zweiter.ausgaben.map(\.betrag))
        #expect(erster.ausgaben.map(\.datum) == zweiter.ausgaben.map(\.datum))
    }

    @Test("Zwei unterschiedliche Seeds liefern unterschiedliche IDs")
    func testUnterschiedlicherSeedLiefertAnderesErgebnis() throws {
        let erster = try ReferenzbestandGenerator.erzeugen(seed: 1)
        let zweiter = try ReferenzbestandGenerator.erzeugen(seed: 2)

        #expect(erster.ausgaben.map(\.metadaten.id) != zweiter.ausgaben.map(\.metadaten.id))
    }
}
