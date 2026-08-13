import AusgabenDomain
import Testing

/// Tests für `Wiederholungsintervall` und `Terminanker`: Schrittweiten für alle vier Einheiten mit
/// mehreren Vielfachen sowie die „erster Termin auf oder nach einem Stichtag“-Regel aus
/// ADR-005 §4.3.1.
@Suite("Wiederholungsintervall")
struct WiederholungsintervallTests {

    // MARK: - Erzeugung

    @Test("Ein Vielfaches von 0 oder negativ ist ungültig", arguments: [0, -1, -5])
    func testVielfachesNichtPositivUngueltig(vielfaches: Int) {
        #expect(throws: WiederholungsintervallFehler.self) {
            _ = try Wiederholungsintervall(einheit: .monate, vielfaches: vielfaches)
        }
    }

    // MARK: - Terminanker: Validierung je Einheit (ADR-005, „Umfang des Terminankers je Einheit")

    @Test("Ein Wochentag-Anker außerhalb von 1...7 ist ungültig", arguments: [0, 8, -1])
    func testWochentagAnkerUngueltig(wochentag: Int) {
        #expect(throws: TerminankerFehler.self) {
            _ = try Terminanker(wochentag: wochentag)
        }
    }

    @Test("Ein Tag-im-Monat-Anker außerhalb von 1...31 ist ungültig", arguments: [0, 32, -1])
    func testTagImMonatAnkerUngueltig(tag: Int) {
        #expect(throws: TerminankerFehler.self) {
            _ = try Terminanker(tagImMonat: tag)
        }
    }

    @Test("Ein Monat-und-Tag-Anker mit ungültigem Monat außerhalb von 1...12 ist ungültig", arguments: [0, 13, -1])
    func testMonatUndTagAnkerUngueltigerMonat(monat: Int) {
        #expect(throws: TerminankerFehler.self) {
            _ = try Terminanker(monat: monat, tag: 15)
        }
    }

    @Test("Ein Monat-und-Tag-Anker mit ungültigem Tag außerhalb von 1...31 ist ungültig", arguments: [0, 32, -1])
    func testMonatUndTagAnkerUngueltigerTag(tag: Int) {
        #expect(throws: TerminankerFehler.self) {
            _ = try Terminanker(monat: 6, tag: tag)
        }
    }

    // MARK: - naechsterTermin: Schrittweiten für alle Einheiten, Vielfache 1/2/3/12

    @Test(
        "naechsterTermin für Tage mit den Vielfachen 1, 2, 3, 12",
        arguments: [
            (1, (2026, 1, 16)), (2, (2026, 1, 17)), (3, (2026, 1, 18)), (12, (2026, 1, 27)),
        ]
    )
    func testNaechsterTerminTage(vielfaches: Int, erwartet: (Int, Int, Int)) throws {
        let referenz = try Kalendertag(jahr: 2026, monat: 1, tag: 15)
        let intervall = try Wiederholungsintervall(einheit: .tage, vielfaches: vielfaches)
        let ergebnis = intervall.naechsterTermin(nach: referenz)
        #expect(ergebnis == (try Kalendertag(jahr: erwartet.0, monat: erwartet.1, tag: erwartet.2)))
    }

    @Test(
        "naechsterTermin für Wochen mit den Vielfachen 1, 2, 3, 12",
        arguments: [
            (1, (2026, 1, 22)), (2, (2026, 1, 29)), (3, (2026, 2, 5)), (12, (2026, 4, 9)),
        ]
    )
    func testNaechsterTerminWochen(vielfaches: Int, erwartet: (Int, Int, Int)) throws {
        let referenz = try Kalendertag(jahr: 2026, monat: 1, tag: 15)
        let intervall = try Wiederholungsintervall(einheit: .wochen, vielfaches: vielfaches)
        let ergebnis = intervall.naechsterTermin(nach: referenz)
        #expect(ergebnis == (try Kalendertag(jahr: erwartet.0, monat: erwartet.1, tag: erwartet.2)))
    }

    @Test(
        "naechsterTermin für Monate mit den Vielfachen 1, 2, 3, 12",
        arguments: [
            (1, (2026, 2, 15)), (2, (2026, 3, 15)), (3, (2026, 4, 15)), (12, (2027, 1, 15)),
        ]
    )
    func testNaechsterTerminMonate(vielfaches: Int, erwartet: (Int, Int, Int)) throws {
        let referenz = try Kalendertag(jahr: 2026, monat: 1, tag: 15)
        let intervall = try Wiederholungsintervall(einheit: .monate, vielfaches: vielfaches)
        let ergebnis = intervall.naechsterTermin(nach: referenz)
        #expect(ergebnis == (try Kalendertag(jahr: erwartet.0, monat: erwartet.1, tag: erwartet.2)))
    }

    @Test(
        "naechsterTermin für Jahre mit den Vielfachen 1, 2, 3, 12",
        arguments: [
            (1, (2027, 1, 15)), (2, (2028, 1, 15)), (3, (2029, 1, 15)), (12, (2038, 1, 15)),
        ]
    )
    func testNaechsterTerminJahre(vielfaches: Int, erwartet: (Int, Int, Int)) throws {
        let referenz = try Kalendertag(jahr: 2026, monat: 1, tag: 15)
        let intervall = try Wiederholungsintervall(einheit: .jahre, vielfaches: vielfaches)
        let ergebnis = intervall.naechsterTermin(nach: referenz)
        #expect(ergebnis == (try Kalendertag(jahr: erwartet.0, monat: erwartet.1, tag: erwartet.2)))
    }

    @Test("naechsterTermin für Jahre mit explizitem Monat-und-Tag-Anker bleibt beim Ankermonat")
    func testNaechsterTerminJahreMitExplizitemAnker() throws {
        // Die Referenz liegt bereits im Ankermonat (Januar) – naechsterTermin schreibt lediglich um
        // `vielfaches` Jahre fort und behält dabei den Monat der Referenz bei (siehe Doku der
        // Methode). Der Tag des Ankers wird für die Monatsende-Regel gebraucht.
        let referenz = try Kalendertag(jahr: 2026, monat: 1, tag: 15)
        let anker = try Terminanker(monat: 1, tag: 15)
        let intervall = try Wiederholungsintervall(einheit: .jahre, vielfaches: 1)
        let ergebnis = intervall.naechsterTermin(nach: referenz, anker: anker)
        #expect(ergebnis == (try Kalendertag(jahr: 2027, monat: 1, tag: 15)))
    }

    @Test("„Vierteljährlich“ ist alle drei Monate, keine eigene Einheit")
    func testVierteljaehrlichIstDreiMonate() throws {
        let referenz = try Kalendertag(jahr: 2026, monat: 1, tag: 31)
        let vierteljaehrlich = try Wiederholungsintervall(einheit: .monate, vielfaches: 3)
        let ergebnis = vierteljaehrlich.naechsterTermin(nach: referenz, anker: try Terminanker(tagImMonat: 31))
        #expect(ergebnis == (try Kalendertag(jahr: 2026, monat: 4, tag: 30)))
    }

    // MARK: - Erster Termin auf oder nach einem Stichtag (ADR-005, §4.3.1)

    @Test("Fällt der Anker mit dem Stichtag zusammen, ist der Stichtag selbst die erste Fälligkeit")
    func testErsterTerminStichtagIstSelbstTermin() throws {
        let stichtag = try Kalendertag(jahr: 2026, monat: 5, tag: 15)
        let intervall = try Wiederholungsintervall(einheit: .monate, vielfaches: 1)
        let ergebnis = intervall.ersterTermin(aufOderNach: stichtag, anker: try Terminanker(tagImMonat: 15))
        #expect(ergebnis == stichtag)
    }

    @Test(
        "Intervallwechsel auf vierteljährlich ab 15. März mit Anker aus dem Stichtag: erste Fälligkeit 15. März, danach 15. Juni"
    )
    func testErsterTerminVierteljaehrlichAbStichtag() throws {
        let stichtag = try Kalendertag(jahr: 2026, monat: 3, tag: 15)
        let vierteljaehrlich = try Wiederholungsintervall(einheit: .monate, vielfaches: 3)
        let anker = try Terminanker(tagImMonat: 15)

        let ersteFaelligkeit = vierteljaehrlich.ersterTermin(aufOderNach: stichtag, anker: anker)
        #expect(ersteFaelligkeit == stichtag)

        let zweiteFaelligkeit = vierteljaehrlich.naechsterTermin(nach: ersteFaelligkeit, anker: anker)
        #expect(zweiteFaelligkeit == (try Kalendertag(jahr: 2026, monat: 6, tag: 15)))
    }

    @Test("Ankerwechsel vom 1. auf den 15. mit Stichtag 20. März: erste Fälligkeit 15. April")
    func testErsterTerminAnkerwechselStichtagNachAnker() throws {
        let stichtag = try Kalendertag(jahr: 2026, monat: 3, tag: 20)
        let monatlich = try Wiederholungsintervall(einheit: .monate, vielfaches: 1)
        let ergebnis = monatlich.ersterTermin(aufOderNach: stichtag, anker: try Terminanker(tagImMonat: 15))
        #expect(ergebnis == (try Kalendertag(jahr: 2026, monat: 4, tag: 15)))
    }

    @Test("Ankerwechsel auf 31 mit Stichtag im Februar: Monatsende-Regel greift unverändert")
    func testErsterTerminAnkerwechselAufMonatsende() throws {
        let stichtag = try Kalendertag(jahr: 2026, monat: 2, tag: 10)
        let monatlich = try Wiederholungsintervall(einheit: .monate, vielfaches: 1)
        let ergebnis = monatlich.ersterTermin(aufOderNach: stichtag, anker: try Terminanker(tagImMonat: 31))
        #expect(ergebnis == (try Kalendertag(jahr: 2026, monat: 2, tag: 28)))
    }

    @Test(
        """
        Erster Termin für Jahre: liegt der Ankertag im Ankermonat bereits in der Vergangenheit, \
        springt das Ergebnis ins nächste Jahr
        """
    )
    func testErsterTerminJahreSpringtInsNaechsteJahr() throws {
        let stichtag = try Kalendertag(jahr: 2026, monat: 4, tag: 20)
        let jaehrlich = try Wiederholungsintervall(einheit: .jahre, vielfaches: 1)
        let ergebnis = jaehrlich.ersterTermin(aufOderNach: stichtag, anker: try Terminanker(monat: 4, tag: 15))
        #expect(ergebnis == (try Kalendertag(jahr: 2027, monat: 4, tag: 15)))
    }

    @Test(
        """
        Erster Termin für Jahre: Der Ankermonat kommt jetzt aus dem Anker selbst, nicht mehr aus dem \
        Monat des Stichtags – „jedes Jahr am 15. Januar“ bleibt unabhängig vom Aufrufmonat stabil
        """
    )
    func testErsterTerminJahreBehaeltAnkermonatUnabhaengigVomStichtagsmonat() throws {
        // Vor dem Fix hätte der Kandidatenmonat immer aus dem Stichtag (hier: Juni) stammen müssen,
        // ein Anker „15. Januar“ wäre für einen Jahresanker gar nicht ausdrückbar gewesen. Der
        // 15. Januar 2026 liegt bereits vor dem Stichtag, also springt das Ergebnis auf 2027 – bei
        // gleichbleibendem Ankermonat Januar.
        let stichtag = try Kalendertag(jahr: 2026, monat: 6, tag: 1)
        let jaehrlich = try Wiederholungsintervall(einheit: .jahre, vielfaches: 1)
        let ergebnis = jaehrlich.ersterTermin(aufOderNach: stichtag, anker: try Terminanker(monat: 1, tag: 15))
        #expect(ergebnis == (try Kalendertag(jahr: 2027, monat: 1, tag: 15)))
    }

    @Test(
        """
        Erster Termin für Jahre: Liegt der Ankermonat noch vor dem Stichtag im selben Jahr, aber der \
        Ankertag in diesem Monat noch in der Zukunft, ist der Ankertermin desselben Jahres das Ergebnis
        """
    )
    func testErsterTerminJahreAnkermonatSpaeterAlsStichtagsmonat() throws {
        // Stichtag im März, Anker „15. Dezember“: Der Kandidat 15.12.2026 liegt nach dem Stichtag und
        // ist damit sofort die erste Fälligkeit – ohne Jahressprung.
        let stichtag = try Kalendertag(jahr: 2026, monat: 3, tag: 1)
        let jaehrlich = try Wiederholungsintervall(einheit: .jahre, vielfaches: 1)
        let ergebnis = jaehrlich.ersterTermin(aufOderNach: stichtag, anker: try Terminanker(monat: 12, tag: 15))
        #expect(ergebnis == (try Kalendertag(jahr: 2026, monat: 12, tag: 15)))
    }

    @Test("Ohne Terminanker wird für Tage/Wochen der Stichtag selbst zur ersten Fälligkeit")
    func testErsterTerminOhneAnkerFuerTageUndWochen() throws {
        let stichtag = try Kalendertag(jahr: 2026, monat: 6, tag: 10)
        let taeglich = try Wiederholungsintervall(einheit: .tage, vielfaches: 3)
        let woechentlich = try Wiederholungsintervall(einheit: .wochen, vielfaches: 2)
        #expect(taeglich.ersterTermin(aufOderNach: stichtag) == stichtag)
        #expect(woechentlich.ersterTermin(aufOderNach: stichtag) == stichtag)
    }

    // MARK: - Erster Termin für Wochen mit Wochentag-Anker

    @Test("Stimmt der Wochentag-Anker bereits mit dem Stichtag überein, ist der Stichtag die erste Fälligkeit")
    func testErsterTerminWochenAnkerStimmtMitStichtagUeberein() throws {
        // 2026-08-13 ist ein Donnerstag (ISO-Wochentag 4), unabhängig geprüft mit `date +%u`.
        let stichtag = try Kalendertag(jahr: 2026, monat: 8, tag: 13)
        let woechentlich = try Wiederholungsintervall(einheit: .wochen, vielfaches: 1)
        let ergebnis = woechentlich.ersterTermin(aufOderNach: stichtag, anker: try Terminanker(wochentag: 4))
        #expect(ergebnis == stichtag)
    }

    @Test("Ein vom Stichtag abweichender Wochentag-Anker springt auf den nächsten passenden Wochentag")
    func testErsterTerminWochenAnkerWeichtVonStichtagAb() throws {
        // Stichtag 2026-08-13 ist ein Donnerstag (ISO 4); Anker Montag (ISO 1). Der früheste Montag
        // auf oder nach dem 13.08. ist der 17.08.2026 – unabhängig mit `date +%u` geprüft (ISO 1).
        let stichtag = try Kalendertag(jahr: 2026, monat: 8, tag: 13)
        let woechentlich = try Wiederholungsintervall(einheit: .wochen, vielfaches: 2)
        let ergebnis = woechentlich.ersterTermin(aufOderNach: stichtag, anker: try Terminanker(wochentag: 1))
        #expect(ergebnis == (try Kalendertag(jahr: 2026, monat: 8, tag: 17)))
    }

    @Test("Ohne Wochentag-Anker wird der Wochentag des Stichtags selbst verwendet")
    func testErsterTerminWochenOhneAnkerVerwendetStichtagsWochentag() throws {
        let stichtag = try Kalendertag(jahr: 2026, monat: 8, tag: 13)
        let woechentlich = try Wiederholungsintervall(einheit: .wochen, vielfaches: 1)
        #expect(woechentlich.ersterTermin(aufOderNach: stichtag) == stichtag)
    }
}
