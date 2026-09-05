import AusgabenDomain
import Foundation
import Testing

/// P9.1 Schritt 8: die Eingangsprüfung der Logo-Einträge einer Sicherungsdatei (E-9 Phase 1).
///
/// Jeder Fall prüft zwei Dinge zugleich: dass der fehlerhafte Eintrag **nicht** bereitgestellt wird
/// **und** dass er mit der richtigen Ursache gemeldet wird. Ein Test, der nur die Fehleranzahl
/// prüft, würde nicht bemerken, wenn ein fehlerhafter Eintrag trotzdem in die Bereitstellungsliste
/// gerät.
@Suite("HaendlerLogoImportPruefung")
struct HaendlerLogoImportPruefungTests {

    private func gueltigeFassung(haendlerID: UUID, fuellwert: UInt8 = 0x11, anzahl: Int = 1_024) -> HaendlerLogoFassung
    {
        let daten = Data(repeating: fuellwert, count: anzahl)
        return HaendlerLogoFassung(haendlerID: haendlerID, deskriptor: HaendlerLogo.fuer(daten: daten), daten: daten)
    }

    @Test("Eine leere Logoliste ist gültig und erzeugt weder Bereitstellungen noch Fehler")
    func testLeereListe() {
        let ergebnis = HaendlerLogoImportPruefung.pruefen(logos: [], bekannteHaendlerIDs: [UUID()])
        #expect(ergebnis.bereitzustellen.isEmpty)
        #expect(ergebnis.fehler.isEmpty)
    }

    @Test("Ein stimmiger Eintrag wird mit Bytes und Deskriptor bereitgestellt")
    func testGueltigerEintrag() throws {
        let haendlerID = UUID()
        let fassung = gueltigeFassung(haendlerID: haendlerID)

        let ergebnis = HaendlerLogoImportPruefung.pruefen(logos: [fassung], bekannteHaendlerIDs: [haendlerID])

        #expect(ergebnis.fehler.isEmpty)
        let bereit = try #require(ergebnis.bereitzustellen.first)
        #expect(bereit.haendlerID == haendlerID)
        #expect(bereit.daten == Data(repeating: 0x11, count: 1_024))
        #expect(bereit.deskriptor.pruefsumme == fassung.pruefsumme)
    }

    @Test("Zwei Einträge für denselben Händler werden beide verworfen und einmal gemeldet")
    func testDoppelterEintrag() {
        let haendlerID = UUID()
        let ergebnis = HaendlerLogoImportPruefung.pruefen(
            logos: [
                gueltigeFassung(haendlerID: haendlerID, fuellwert: 0x01),
                gueltigeFassung(haendlerID: haendlerID, fuellwert: 0x02),
            ],
            bekannteHaendlerIDs: [haendlerID]
        )

        // Welcher der beiden gälte, wäre reine Reihenfolgenfrage – deshalb keiner.
        #expect(ergebnis.bereitzustellen.isEmpty)
        #expect(ergebnis.fehler == [LogoDateiFehler(haendlerID: haendlerID, art: .doppelterEintrag)])
    }

    @Test("Ein Logo zu einem der Datei unbekannten Händler wird abgelehnt")
    func testUnbekannterHaendler() {
        let fremdeID = UUID()
        let ergebnis = HaendlerLogoImportPruefung.pruefen(
            logos: [gueltigeFassung(haendlerID: fremdeID)],
            bekannteHaendlerIDs: [UUID()]
        )

        #expect(ergebnis.bereitzustellen.isEmpty)
        #expect(ergebnis.fehler == [LogoDateiFehler(haendlerID: fremdeID, art: .unbekannterHaendler)])
    }

    @Test("Ungültiges Base64 wird als beschädigte Daten gemeldet")
    func testUngueltigesBase64() {
        let haendlerID = UUID()
        let fassung = HaendlerLogoFassung(
            haendlerID: haendlerID, format: "jpeg", kantenlaenge: 512, pruefsumme: "irgendwas",
            datenBase64: "!!!kein base64!!!")

        let ergebnis = HaendlerLogoImportPruefung.pruefen(logos: [fassung], bekannteHaendlerIDs: [haendlerID])

        #expect(ergebnis.bereitzustellen.isEmpty)
        #expect(ergebnis.fehler == [LogoDateiFehler(haendlerID: haendlerID, art: .ungueltigeDaten)])
    }

    @Test("Ein falsches Format wird abgelehnt")
    func testFalschesFormat() {
        let haendlerID = UUID()
        let daten = Data(repeating: 0x22, count: 256)
        let fassung = HaendlerLogoFassung(
            haendlerID: haendlerID, format: "png", kantenlaenge: 512,
            pruefsumme: HaendlerLogo.pruefsumme(fuer: daten), datenBase64: daten.base64EncodedString())

        let ergebnis = HaendlerLogoImportPruefung.pruefen(logos: [fassung], bekannteHaendlerIDs: [haendlerID])

        #expect(ergebnis.bereitzustellen.isEmpty)
        #expect(ergebnis.fehler == [LogoDateiFehler(haendlerID: haendlerID, art: .formatUngueltig(format: "png"))])
    }

    @Test("Eine falsche Kantenlänge wird abgelehnt")
    func testFalscheKantenlaenge() {
        let haendlerID = UUID()
        let daten = Data(repeating: 0x33, count: 256)
        let fassung = HaendlerLogoFassung(
            haendlerID: haendlerID, format: "jpeg", kantenlaenge: 256,
            pruefsumme: HaendlerLogo.pruefsumme(fuer: daten), datenBase64: daten.base64EncodedString())

        let ergebnis = HaendlerLogoImportPruefung.pruefen(logos: [fassung], bekannteHaendlerIDs: [haendlerID])

        #expect(ergebnis.bereitzustellen.isEmpty)
        #expect(
            ergebnis.fehler == [LogoDateiFehler(haendlerID: haendlerID, art: .kantenlaengeUngueltig(kantenlaenge: 256))]
        )
    }

    @Test("Ein Eintrag über der Dateigrenze wird abgelehnt, exakt an der Grenze angenommen")
    func testDateigrenze() {
        let zuGrossID = UUID()
        let genauID = UUID()
        let zuGrosseDaten = Data(repeating: 0x44, count: HaendlerLogo.maximaleByteGroesse + 1)
        let genaueDaten = Data(repeating: 0x45, count: HaendlerLogo.maximaleByteGroesse)

        let ergebnis = HaendlerLogoImportPruefung.pruefen(
            logos: [
                HaendlerLogoFassung(
                    haendlerID: zuGrossID, deskriptor: HaendlerLogo.fuer(daten: zuGrosseDaten), daten: zuGrosseDaten),
                HaendlerLogoFassung(
                    haendlerID: genauID, deskriptor: HaendlerLogo.fuer(daten: genaueDaten), daten: genaueDaten),
            ],
            bekannteHaendlerIDs: [zuGrossID, genauID]
        )

        #expect(ergebnis.bereitzustellen.map(\.haendlerID) == [genauID])
        #expect(
            ergebnis.fehler
                == [
                    LogoDateiFehler(
                        haendlerID: zuGrossID, art: .zuGross(byteGroesse: HaendlerLogo.maximaleByteGroesse + 1))
                ]
        )
    }

    @Test("Eine falsche SHA-256-Angabe wird erkannt – auch bei passender Länge")
    func testFalschePruefsumme() {
        let haendlerID = UUID()
        let daten = Data(repeating: 0x55, count: 512)
        let fremdeDaten = Data(repeating: 0x56, count: 512)
        let fassung = HaendlerLogoFassung(
            haendlerID: haendlerID, format: "jpeg", kantenlaenge: 512,
            pruefsumme: HaendlerLogo.pruefsumme(fuer: fremdeDaten), datenBase64: daten.base64EncodedString())

        let ergebnis = HaendlerLogoImportPruefung.pruefen(logos: [fassung], bekannteHaendlerIDs: [haendlerID])

        #expect(ergebnis.bereitzustellen.isEmpty)
        #expect(ergebnis.fehler == [LogoDateiFehler(haendlerID: haendlerID, art: .pruefsummeAbweichend)])
    }

    @Test("Mehrere fehlerhafte Einträge werden alle gemeldet und blockieren die gültigen nicht")
    func testAlleFehlerGesammelt() {
        let gut = UUID()
        let unbekannt = UUID()
        let kaputt = UUID()
        let falschesFormat = UUID()
        let daten = Data(repeating: 0x66, count: 128)

        let ergebnis = HaendlerLogoImportPruefung.pruefen(
            logos: [
                gueltigeFassung(haendlerID: gut),
                gueltigeFassung(haendlerID: unbekannt),
                HaendlerLogoFassung(
                    haendlerID: kaputt, format: "jpeg", kantenlaenge: 512, pruefsumme: "x", datenBase64: "###"),
                HaendlerLogoFassung(
                    haendlerID: falschesFormat, format: "heic", kantenlaenge: 512,
                    pruefsumme: HaendlerLogo.pruefsumme(fuer: daten), datenBase64: daten.base64EncodedString()),
            ],
            bekannteHaendlerIDs: [gut, kaputt, falschesFormat]
        )

        #expect(ergebnis.bereitzustellen.map(\.haendlerID) == [gut])
        #expect(ergebnis.fehler.count == 3)
        #expect(ergebnis.fehler.contains(LogoDateiFehler(haendlerID: unbekannt, art: .unbekannterHaendler)))
        #expect(ergebnis.fehler.contains(LogoDateiFehler(haendlerID: kaputt, art: .ungueltigeDaten)))
        #expect(
            ergebnis.fehler.contains(LogoDateiFehler(haendlerID: falschesFormat, art: .formatUngueltig(format: "heic")))
        )
    }
}
