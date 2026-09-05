import AusgabenDomain
import Foundation
import Testing

@Suite("Schnellhaendler")
struct SchnellhaendlerTests {
    private func kategorie(archiviert: Bool = false) throws -> Kategorie {
        try Kategorie(metadaten: try testMetadaten(), name: "Lebensmittel", sortierung: 0, archiviert: archiviert)
    }

    private func haendler(
        anzeigename: String,
        standardKategorieID: UUID? = nil,
        archiviert: Bool = false
    ) throws -> Haendler {
        let angelegt = try Haendler(
            metadaten: try testMetadaten(), anzeigename: anzeigename, standardKategorieID: standardKategorieID
        )
        return archiviert ? angelegt.archivieren() : angelegt
    }

    private func nachID(_ kategorien: [Kategorie]) -> [UUID: Kategorie] {
        Dictionary(uniqueKeysWithValues: kategorien.map { ($0.metadaten.id, $0) })
    }

    // MARK: - T-01: leere Menge, ein Kandidat, mehr Kandidaten als Plätze

    @Test("Eine leere Händlermenge liefert eine leere Auswahl")
    func testLeereMenge() {
        #expect(Schnellhaendler.auswahl(haendler: [], kategorienNachID: [:], nutzungAnzahl: [:]).isEmpty)
    }

    @Test("Genau ein Kandidat wird als einziger Eintrag geliefert")
    func testEinKandidat() throws {
        let kategorie = try kategorie()
        let edeka = try haendler(anzeigename: "Edeka", standardKategorieID: kategorie.metadaten.id)

        let auswahl = Schnellhaendler.auswahl(
            haendler: [edeka],
            kategorienNachID: nachID([kategorie]),
            nutzungAnzahl: [:]
        )

        #expect(auswahl.map(\.anzeigename) == ["Edeka"])
    }

    @Test("Mehr Kandidaten als Plätze werden auf maxAnzahl begrenzt, absteigend nach Nutzung")
    func testMehrKandidatenAlsPlaetze() throws {
        let kategorie = try kategorie()
        let kategorienNachID = nachID([kategorie])
        let haendlerListe = try (0..<6).map { index in
            try haendler(anzeigename: "H\(index)", standardKategorieID: kategorie.metadaten.id)
        }
        let nutzung = Dictionary(
            uniqueKeysWithValues: haendlerListe.enumerated().map { ($1.metadaten.id, 6 - $0) }
        )

        let auswahl = Schnellhaendler.auswahl(
            haendler: haendlerListe, kategorienNachID: kategorienNachID, nutzungAnzahl: nutzung, maxAnzahl: 4
        )

        #expect(auswahl.count == 4)
        #expect(auswahl.map(\.anzeigename) == ["H0", "H1", "H2", "H3"])
    }

    @Test("Die Vorgabe standardMaxAnzahl begrenzt auf vier Einträge (E-12: eigene Zeile, bis zu vier Plätze)")
    func testStandardMaxAnzahlBegrenztAufVier() throws {
        let kategorie = try kategorie()
        let kategorienNachID = nachID([kategorie])
        let haendlerListe = try (0..<6).map { index in
            try haendler(anzeigename: "H\(index)", standardKategorieID: kategorie.metadaten.id)
        }

        let auswahl = Schnellhaendler.auswahl(
            haendler: haendlerListe, kategorienNachID: kategorienNachID, nutzungAnzahl: [:]
        )

        #expect(auswahl.count == Schnellhaendler.standardMaxAnzahl)
        #expect(auswahl.count == 4)
    }

    // MARK: - T-02: Händler ohne Standardkategorie ist nie Kandidat

    @Test("Ein Händler ohne Standardkategorie ist nie Kandidat")
    func testOhneStandardkategorieNieKandidat() throws {
        let ohneStandard = try haendler(anzeigename: "Ohne Standard")

        let auswahl = Schnellhaendler.auswahl(
            haendler: [ohneStandard], kategorienNachID: [:], nutzungAnzahl: [:]
        )

        #expect(auswahl.isEmpty)
    }

    // MARK: - T-03: Händler mit archivierter Standardkategorie ist nie Kandidat

    @Test("Ein Händler mit archivierter Standardkategorie ist nie Kandidat")
    func testArchivierteStandardkategorieNieKandidat() throws {
        let archivierteKategorie = try kategorie(archiviert: true)
        let betroffen = try haendler(anzeigename: "Betroffen", standardKategorieID: archivierteKategorie.metadaten.id)

        let auswahl = Schnellhaendler.auswahl(
            haendler: [betroffen], kategorienNachID: nachID([archivierteKategorie]), nutzungAnzahl: [:]
        )

        #expect(auswahl.isEmpty)
    }

    @Test("Eine nicht mehr vorhandene Standardkategorie (fehlt in kategorienNachID) macht ebenfalls keinen Kandidaten")
    func testFehlendeKategorieNieKandidat() throws {
        let betroffen = try haendler(anzeigename: "Betroffen", standardKategorieID: UUID())

        let auswahl = Schnellhaendler.auswahl(haendler: [betroffen], kategorienNachID: [:], nutzungAnzahl: [:])

        #expect(auswahl.isEmpty)
    }

    // MARK: - T-04: archivierter Händler ist nie Kandidat

    @Test("Ein archivierter Händler ist nie Kandidat, auch mit gültiger Standardkategorie")
    func testArchivierterHaendlerNieKandidat() throws {
        let kategorie = try kategorie()
        let archiviert = try haendler(
            anzeigename: "Archiviert", standardKategorieID: kategorie.metadaten.id, archiviert: true
        )

        let auswahl = Schnellhaendler.auswahl(
            haendler: [archiviert], kategorienNachID: nachID([kategorie]), nutzungAnzahl: [:]
        )

        #expect(auswahl.isEmpty)
    }

    // MARK: - T-05: deterministischer Tie-Break, inklusive UUID-Gleichstandsstufe

    @Test("Bei Gleichstand in der Nutzung entscheidet aufsteigend der normalisierte Anzeigename")
    func testGleichstandNutzungTieBreakName() throws {
        let kategorie = try kategorie()
        let zweite = try haendler(anzeigename: "Zebra", standardKategorieID: kategorie.metadaten.id)
        let erste = try haendler(anzeigename: "Alpha", standardKategorieID: kategorie.metadaten.id)

        let nutzung = [zweite.metadaten.id: 4, erste.metadaten.id: 4]
        let auswahl = Schnellhaendler.auswahl(
            haendler: [zweite, erste], kategorienNachID: nachID([kategorie]), nutzungAnzahl: nutzung
        )

        #expect(auswahl.map(\.anzeigename) == ["Alpha", "Zebra"])
    }

    @Test("Der Namens-Tie-Break normalisiert Groß-/Kleinschreibung und Diakritika")
    func testNamensTieBreakNormalisiert() throws {
        let kategorie = try kategorie()
        // "Édeka" normalisiert zu "edeka", "cafe" bleibt "cafe" – "cafe" < "edeka".
        let edeka = try haendler(anzeigename: "Édeka", standardKategorieID: kategorie.metadaten.id)
        let cafe = try haendler(anzeigename: "CAFE", standardKategorieID: kategorie.metadaten.id)

        let nutzung = [edeka.metadaten.id: 1, cafe.metadaten.id: 1]
        let auswahl = Schnellhaendler.auswahl(
            haendler: [edeka, cafe], kategorienNachID: nachID([kategorie]), nutzungAnzahl: nutzung
        )

        #expect(auswahl.map(\.anzeigename) == ["CAFE", "Édeka"])
    }

    @Test("Bei Gleichstand in Nutzung und normalisiertem Namen entscheidet aufsteigend die ID")
    func testGleichstandVollstaendigTieBreakID() throws {
        let kategorie = try kategorie()
        let a = try haendler(anzeigename: "Gleich", standardKategorieID: kategorie.metadaten.id)
        let b = try haendler(anzeigename: "Gleich", standardKategorieID: kategorie.metadaten.id)
        let erwarteteReihenfolge = [a, b].sorted { $0.metadaten.id.uuidString < $1.metadaten.id.uuidString }

        let auswahl = Schnellhaendler.auswahl(
            haendler: [b, a], kategorienNachID: nachID([kategorie]), nutzungAnzahl: [:]
        )

        #expect(auswahl.map(\.metadaten.id) == erwarteteReihenfolge.map(\.metadaten.id))
    }

    @Test(
        "Der Tie-Break ist über mehrere Prozessläufe deterministisch (wiederholte Auswertung, keine Zufallsreihenfolge)"
    )
    func testTieBreakDeterministischUeberMehrereAuswertungen() throws {
        let kategorie = try kategorie()
        let a = try haendler(anzeigename: "Gleich", standardKategorieID: kategorie.metadaten.id)
        let b = try haendler(anzeigename: "Gleich", standardKategorieID: kategorie.metadaten.id)
        let kategorienNachID = nachID([kategorie])

        let ergebnisse = (0..<20).map { _ in
            Schnellhaendler.auswahl(haendler: [b, a], kategorienNachID: kategorienNachID, nutzungAnzahl: [:])
                .map(\.metadaten.id)
        }

        #expect(Set(ergebnisse).count == 1, "Wiederholte Auswertungen derselben Eingabe müssen identisch sortieren.")
    }

    // MARK: - Weitere Absicherung

    @Test("maxAnzahl 0 oder negativ liefert eine leere Auswahl")
    func testMaxAnzahlNullOderNegativLiefertLeer() throws {
        let kategorie = try kategorie()
        let edeka = try haendler(anzeigename: "Edeka", standardKategorieID: kategorie.metadaten.id)
        let kategorienNachID = nachID([kategorie])

        #expect(
            Schnellhaendler.auswahl(
                haendler: [edeka], kategorienNachID: kategorienNachID, nutzungAnzahl: [:], maxAnzahl: 0
            )
            .isEmpty
        )
        #expect(
            Schnellhaendler.auswahl(
                haendler: [edeka], kategorienNachID: kategorienNachID, nutzungAnzahl: [:], maxAnzahl: -1
            ).isEmpty
        )
    }

    @Test("Nicht in der Zählung enthaltene Händler gelten als null genutzt")
    func testFehlenderZaehlereintragGiltAlsNull() throws {
        let kategorie = try kategorie()
        let kategorienNachID = nachID([kategorie])
        let genutzt = try haendler(anzeigename: "Genutzt", standardKategorieID: kategorie.metadaten.id)
        let ungenutzt = try haendler(anzeigename: "Ungenutzt", standardKategorieID: kategorie.metadaten.id)

        let auswahl = Schnellhaendler.auswahl(
            haendler: [ungenutzt, genutzt], kategorienNachID: kategorienNachID, nutzungAnzahl: [genutzt.metadaten.id: 3]
        )

        #expect(auswahl.map(\.anzeigename) == ["Genutzt", "Ungenutzt"])
    }
}
