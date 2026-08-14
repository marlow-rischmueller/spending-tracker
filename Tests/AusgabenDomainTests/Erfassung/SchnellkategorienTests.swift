import AusgabenDomain
import Foundation
import Testing

@Suite("Schnellkategorien")
struct SchnellkategorienTests {
    private func kategorie(
        name: String,
        sortierung: Int,
        archiviert: Bool = false,
        istAngeheftet: Bool = false
    ) throws -> Kategorie {
        try Kategorie(
            metadaten: try testMetadaten(),
            name: name,
            sortierung: sortierung,
            archiviert: archiviert,
            istAngeheftet: istAngeheftet
        )
    }

    @Test("Angeheftete Kategorien stehen vor allen übrigen, unabhängig von der Nutzungshäufigkeit")
    func testAngehefteteZuerst() throws {
        let haeufigGenutzt = try kategorie(name: "Lebensmittel", sortierung: 0)
        let angeheftetAberSelten = try kategorie(name: "Freizeit", sortierung: 1, istAngeheftet: true)

        let nutzung = [haeufigGenutzt.metadaten.id: 50, angeheftetAberSelten.metadaten.id: 1]
        let auswahl = Schnellkategorien.auswahl(
            kategorien: [haeufigGenutzt, angeheftetAberSelten],
            nutzungAnzahl: nutzung
        )

        #expect(auswahl.map(\.name) == ["Freizeit", "Lebensmittel"])
    }

    @Test("Übrige Kategorien sortieren absteigend nach Nutzungshäufigkeit")
    func testUebrigeNachNutzungshaeufigkeit() throws {
        let selten = try kategorie(name: "Selten", sortierung: 0)
        let mittel = try kategorie(name: "Mittel", sortierung: 1)
        let haeufig = try kategorie(name: "Haeufig", sortierung: 2)

        let nutzung = [selten.metadaten.id: 1, mittel.metadaten.id: 5, haeufig.metadaten.id: 20]
        let auswahl = Schnellkategorien.auswahl(kategorien: [selten, mittel, haeufig], nutzungAnzahl: nutzung)

        #expect(auswahl.map(\.name) == ["Haeufig", "Mittel", "Selten"])
    }

    @Test("Nicht in der Zählung enthaltene Kategorien gelten als null genutzt")
    func testFehlenderZaehlereintragGiltAlsNull() throws {
        let genutzt = try kategorie(name: "Genutzt", sortierung: 0)
        let ungenutzt = try kategorie(name: "Ungenutzt", sortierung: 1)

        let auswahl = Schnellkategorien.auswahl(
            kategorien: [ungenutzt, genutzt],
            nutzungAnzahl: [genutzt.metadaten.id: 3]
        )

        #expect(auswahl.map(\.name) == ["Genutzt", "Ungenutzt"])
    }

    @Test("Bei Gleichstand in der Nutzung entscheidet aufsteigend die Sortierung")
    func testGleichstandNutzungTieBreakSortierung() throws {
        let zweite = try kategorie(name: "Zweite", sortierung: 1)
        let erste = try kategorie(name: "Erste", sortierung: 0)

        let nutzung = [zweite.metadaten.id: 4, erste.metadaten.id: 4]
        let auswahl = Schnellkategorien.auswahl(kategorien: [zweite, erste], nutzungAnzahl: nutzung)

        #expect(auswahl.map(\.name) == ["Erste", "Zweite"])
    }

    @Test("Bei Gleichstand in Nutzung und Sortierung entscheidet aufsteigend die ID")
    func testGleichstandVollstaendigTieBreakID() throws {
        let a = try kategorie(name: "A", sortierung: 0)
        let b = try kategorie(name: "B", sortierung: 0)
        let erwarteteReihenfolge = [a, b].sorted { $0.metadaten.id.uuidString < $1.metadaten.id.uuidString }

        let auswahl = Schnellkategorien.auswahl(kategorien: [b, a], nutzungAnzahl: [:])

        #expect(auswahl.map(\.metadaten.id) == erwarteteReihenfolge.map(\.metadaten.id))
    }

    @Test("Angeheftete Kategorien sortieren untereinander nach Sortierung, nicht nach Nutzung")
    func testAngehefteteUntereinanderNachSortierung() throws {
        let zweitePinned = try kategorie(name: "ZweitePinned", sortierung: 1, istAngeheftet: true)
        let erstePinned = try kategorie(name: "ErstePinned", sortierung: 0, istAngeheftet: true)

        let nutzung = [zweitePinned.metadaten.id: 99, erstePinned.metadaten.id: 1]
        let auswahl = Schnellkategorien.auswahl(kategorien: [zweitePinned, erstePinned], nutzungAnzahl: nutzung)

        #expect(auswahl.map(\.name) == ["ErstePinned", "ZweitePinned"])
    }

    @Test("Archivierte Kategorien werden nie vorgeschlagen, auch nicht angeheftet oder häufig genutzt")
    func testArchivierteNieVorgeschlagen() throws {
        let archiviertAngeheftet = try kategorie(
            name: "ArchiviertPinned", sortierung: 0, archiviert: true, istAngeheftet: true)
        let archiviertHaeufig = try kategorie(name: "ArchiviertHaeufig", sortierung: 1, archiviert: true)
        let aktive = try kategorie(name: "Aktiv", sortierung: 2)

        let nutzung = [archiviertHaeufig.metadaten.id: 100, aktive.metadaten.id: 1]
        let auswahl = Schnellkategorien.auswahl(
            kategorien: [archiviertAngeheftet, archiviertHaeufig, aktive],
            nutzungAnzahl: nutzung
        )

        #expect(auswahl.map(\.name) == ["Aktiv"])
    }

    @Test("maxAnzahl begrenzt die Gesamtanzahl, angeheftete Kategorien haben dabei weiter Vorrang")
    func testMaxAnzahlBegrenztMitVorrangFuerAngeheftete() throws {
        let angeheftet1 = try kategorie(name: "P1", sortierung: 0, istAngeheftet: true)
        let angeheftet2 = try kategorie(name: "P2", sortierung: 1, istAngeheftet: true)
        let angeheftet3 = try kategorie(name: "P3", sortierung: 2, istAngeheftet: true)
        let haeufigGenutzt = try kategorie(name: "Haeufig", sortierung: 3)

        let nutzung = [haeufigGenutzt.metadaten.id: 1000]
        let auswahl = Schnellkategorien.auswahl(
            kategorien: [angeheftet1, angeheftet2, angeheftet3, haeufigGenutzt],
            nutzungAnzahl: nutzung,
            maxAnzahl: 2
        )

        #expect(
            auswahl.map(\.name) == ["P1", "P2"],
            "Angeheftet hat Vorrang vor Nutzungshäufigkeit, auch wenn dadurch keine ungenutzte Kategorie mehr Platz findet."
        )
    }

    @Test("maxAnzahl 0 oder negativ liefert eine leere Auswahl")
    func testMaxAnzahlNullOderNegativLiefertLeer() throws {
        let kategorie1 = try kategorie(name: "Eins", sortierung: 0)

        #expect(Schnellkategorien.auswahl(kategorien: [kategorie1], nutzungAnzahl: [:], maxAnzahl: 0).isEmpty)
        #expect(Schnellkategorien.auswahl(kategorien: [kategorie1], nutzungAnzahl: [:], maxAnzahl: -1).isEmpty)
    }

    @Test("Eine leere Kategorienliste liefert eine leere Auswahl")
    func testLeereKategorienliste() {
        #expect(Schnellkategorien.auswahl(kategorien: [], nutzungAnzahl: [:]).isEmpty)
    }

    @Test("Die Vorgabe standardMaxAnzahl begrenzt auf acht Einträge (F-04: sechs bis acht Aktionen)")
    func testStandardMaxAnzahlBegrenztAufAcht() throws {
        let kategorien = try (0..<12).map { index in
            try kategorie(name: "K\(index)", sortierung: index)
        }
        let nutzung = Dictionary(uniqueKeysWithValues: kategorien.enumerated().map { ($1.metadaten.id, 12 - $0) })

        let auswahl = Schnellkategorien.auswahl(kategorien: kategorien, nutzungAnzahl: nutzung)

        #expect(auswahl.count == Schnellkategorien.standardMaxAnzahl)
        #expect(auswahl.count == 8)
    }
}
