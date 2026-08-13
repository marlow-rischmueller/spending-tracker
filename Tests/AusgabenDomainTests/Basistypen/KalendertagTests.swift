import AusgabenDomain
import Foundation
import Testing

/// Grundlegende Tests für `Kalendertag`: Validierung, Vergleich, Schaltjahresregel, Tage-/
/// Wochenarithmetik, Differenzberechnung sowie der Grenzübergang nach/von `Date` (ADR-006).
@Suite("Kalendertag")
struct KalendertagTests {

    // MARK: - Validierung

    @Test("Ein gültiges Datum wird erzeugt")
    func testGueltigesDatum() throws {
        let tag = try Kalendertag(jahr: 2026, monat: 8, tag: 12)
        #expect(tag.jahr == 2026)
        #expect(tag.monat == 8)
        #expect(tag.tag == 12)
    }

    @Test("Monat 13 ist ungültig")
    func testMonat13Ungueltig() {
        #expect(throws: KalendertagFehler.self) {
            _ = try Kalendertag(jahr: 2026, monat: 13, tag: 1)
        }
    }

    @Test("Monat 0 ist ungültig")
    func testMonat0Ungueltig() {
        #expect(throws: KalendertagFehler.self) {
            _ = try Kalendertag(jahr: 2026, monat: 0, tag: 1)
        }
    }

    @Test("Der 31. Februar ist ungültig")
    func test31FebruarUngueltig() {
        #expect(throws: KalendertagFehler.self) {
            _ = try Kalendertag(jahr: 2026, monat: 2, tag: 31)
        }
    }

    @Test("Der 29. Februar ist im Nichtschaltjahr 2026 ungültig")
    func test29FebruarInNichtschaltjahrUngueltig() {
        #expect(throws: KalendertagFehler.self) {
            _ = try Kalendertag(jahr: 2026, monat: 2, tag: 29)
        }
    }

    @Test("Der 29. Februar ist im Schaltjahr 2024 gültig")
    func test29FebruarInSchaltjahrGueltig() throws {
        let tag = try Kalendertag(jahr: 2024, monat: 2, tag: 29)
        #expect(tag.tag == 29)
    }

    @Test("Der Tag 0 ist ungültig")
    func testTag0Ungueltig() {
        #expect(throws: KalendertagFehler.self) {
            _ = try Kalendertag(jahr: 2026, monat: 1, tag: 0)
        }
    }

    // MARK: - Schaltjahresregel

    @Test(
        "Schaltjahresregel: durch 4, nicht durch 100, außer durch 400",
        arguments: [
            (2024, true),  // durch 4 teilbar, nicht durch 100
            (2025, false),  // nicht durch 4 teilbar
            (2000, true),  // durch 400 teilbar
            (1900, false),  // durch 100, aber nicht durch 400 teilbar
            (2100, false),  // durch 100, aber nicht durch 400 teilbar
            (2028, true),
        ]
    )
    func testSchaltjahresregel(jahr: Int, erwartet: Bool) {
        #expect(Kalendertag.istSchaltjahr(jahr) == erwartet)
    }

    @Test("Februar hat 29 Tage im Schaltjahr und 28 Tage im Nichtschaltjahr")
    func testFebruarTageImSchaltjahrUndNichtschaltjahr() {
        #expect(Kalendertag.tageImMonat(jahr: 2024, monat: 2) == 29)
        #expect(Kalendertag.tageImMonat(jahr: 2026, monat: 2) == 28)
    }

    // MARK: - Vergleich

    @Test("Kalendertage werden nach Jahr, dann Monat, dann Tag verglichen")
    func testVergleich() throws {
        let a = try Kalendertag(jahr: 2026, monat: 1, tag: 31)
        let b = try Kalendertag(jahr: 2026, monat: 2, tag: 1)
        let c = try Kalendertag(jahr: 2027, monat: 1, tag: 1)
        #expect(a < b)
        #expect(b < c)
        #expect(a < c)
        #expect(!(b < a))
    }

    @Test("Gleiche Kalendertage sind gleich und nicht kleiner als sich selbst")
    func testGleichheit() throws {
        let a = try Kalendertag(jahr: 2026, monat: 8, tag: 12)
        let b = try Kalendertag(jahr: 2026, monat: 8, tag: 12)
        #expect(a == b)
        #expect(!(a < b))
    }

    // MARK: - Letzter Tag des Monats

    @Test(
        "letzterTagDesMonats liefert den korrekten letzten Tag",
        arguments: [
            (2026, 1, 31), (2026, 2, 28), (2024, 2, 29), (2026, 4, 30), (2026, 12, 31),
        ]
    )
    func testLetzterTagDesMonats(jahr: Int, monat: Int, erwarteterTag: Int) throws {
        let tag = try Kalendertag(jahr: jahr, monat: monat, tag: 1)
        let letzter = tag.letzterTagDesMonats()
        #expect(letzter.tag == erwarteterTag)
        #expect(letzter.monat == monat)
        #expect(letzter.jahr == jahr)
    }

    // MARK: - Tage-/Wochenarithmetik

    @Test("Ein Tag wird über eine Monatsgrenze hinweg korrekt addiert")
    func testTagAddierenUeberMonatsgrenze() throws {
        let tag = try Kalendertag(jahr: 2026, monat: 1, tag: 31)
        #expect(tag.plus(tage: 1) == (try Kalendertag(jahr: 2026, monat: 2, tag: 1)))
    }

    @Test("Ein Tag wird über eine Jahresgrenze hinweg korrekt addiert")
    func testTagAddierenUeberJahresgrenze() throws {
        let tag = try Kalendertag(jahr: 2026, monat: 12, tag: 31)
        #expect(tag.plus(tage: 1) == (try Kalendertag(jahr: 2027, monat: 1, tag: 1)))
    }

    @Test("Ein Tag wird über den Schalttag 29. Februar hinweg korrekt addiert")
    func testTagAddierenUeberSchalttag() throws {
        let tag = try Kalendertag(jahr: 2024, monat: 2, tag: 28)
        #expect(tag.plus(tage: 1) == (try Kalendertag(jahr: 2024, monat: 2, tag: 29)))
        #expect(tag.plus(tage: 2) == (try Kalendertag(jahr: 2024, monat: 3, tag: 1)))
    }

    @Test("Negative Tagesaddition subtrahiert korrekt über eine Monatsgrenze hinweg")
    func testNegativeTagesadditionUeberMonatsgrenze() throws {
        let tag = try Kalendertag(jahr: 2026, monat: 3, tag: 1)
        #expect(tag.plus(tage: -1) == (try Kalendertag(jahr: 2026, monat: 2, tag: 28)))
    }

    @Test("Wochenaddition entspricht 7 Tagen pro Woche")
    func testWochenaddition() throws {
        let tag = try Kalendertag(jahr: 2026, monat: 1, tag: 1)
        #expect(tag.plus(wochen: 2) == (try Kalendertag(jahr: 2026, monat: 1, tag: 15)))
    }

    // MARK: - Wochentag (ISO 8601: 1 = Montag ... 7 = Sonntag)

    /// Erwartungswerte unabhängig vom Produktivcode mit `date -j -f "%Y-%m-%d" <datum> +%u` auf der
    /// Kommandozeile ermittelt (macOS `date`, `%u` liefert den ISO-8601-Wochentag).
    @Test(
        "wochentag() liefert den unabhängig verifizierten ISO-8601-Wochentag",
        arguments: [
            (1970, 1, 1, 4),  // Donnerstag – Rata-Die-Tag 0, die Bezugsgröße der Umrechnung selbst
            (2000, 1, 1, 6),  // Samstag – zweites, von 1970-01-01 unabhängiges Referenzdatum
            (2024, 2, 29, 4),  // Donnerstag – Schalttag
            (2026, 1, 1, 4),  // Donnerstag
            (2026, 8, 10, 1),  // Montag
            (2026, 8, 13, 4),  // Donnerstag
        ]
    )
    func testWochentagReferenzdaten(jahr: Int, monat: Int, tag: Int, erwarteterWochentag: Int) throws {
        let kalendertag = try Kalendertag(jahr: jahr, monat: monat, tag: tag)
        #expect(kalendertag.wochentag() == erwarteterWochentag)
    }

    @Test("wochentag() durchläuft über sieben aufeinanderfolgende Tage zyklisch genau 1 bis 7")
    func testWochentagZyklischUeberEineWoche() throws {
        // 2026-08-10 ist unabhängig als Montag verifiziert (siehe testWochentagReferenzdaten).
        let montag = try Kalendertag(jahr: 2026, monat: 8, tag: 10)
        for (index, erwarteterWochentag) in (1...7).enumerated() {
            #expect(montag.plus(tage: index).wochentag() == erwarteterWochentag)
        }
        // Der achte Tag ist wieder ein Montag – der Zyklus schließt sich.
        #expect(montag.plus(tage: 7).wochentag() == 1)
    }

    // MARK: - Differenz in Tagen

    @Test(
        "differenzInTagen liefert die korrekte, vorzeichenbehaftete Tagesdifferenz",
        arguments: [
            (2026, 1, 1, 2026, 1, 2, 1),
            (2026, 1, 2, 2026, 1, 1, -1),
            (2026, 1, 1, 2026, 1, 1, 0),
            (2024, 2, 28, 2024, 3, 1, 2),  // über den Schalttag hinweg
            (2026, 2, 28, 2026, 3, 1, 1),  // Nichtschaltjahr: kein Schalttag dazwischen
            (2026, 1, 1, 2027, 1, 1, 365),
            (2024, 1, 1, 2025, 1, 1, 366),  // Schaltjahr hat 366 Tage
        ]
    )
    func testDifferenzInTagen(
        jahr1: Int,
        monat1: Int,
        tag1: Int,
        jahr2: Int,
        monat2: Int,
        tag2: Int,
        erwartet: Int
    ) throws {
        let a = try Kalendertag(jahr: jahr1, monat: monat1, tag: tag1)
        let b = try Kalendertag(jahr: jahr2, monat: monat2, tag: tag2)
        #expect(a.differenzInTagen(zu: b) == erwartet)
    }

    // MARK: - Grenzübergang: `Date` auf UTC-Mitternacht

    @Test("Der Rundlauf Kalendertag -> Date -> Kalendertag liefert denselben Tag")
    func testRundlaufUeberDatum() throws {
        let tag = try Kalendertag(jahr: 2026, monat: 8, tag: 12)
        let datum = tag.alsUTCDatum()
        let zurueck = try Kalendertag(ausUTCDatum: datum)
        #expect(zurueck == tag)
    }

    @Test("alsUTCDatum liegt exakt auf UTC-Mitternacht (0 Sekunden seit Tagesbeginn UTC)")
    func testAlsUTCDatumIstMitternacht() throws {
        let tag = try Kalendertag(jahr: 2026, monat: 8, tag: 12)
        let datum = tag.alsUTCDatum()
        let sekundenSeitEpoche = datum.timeIntervalSince1970
        #expect(sekundenSeitEpoche.truncatingRemainder(dividingBy: 86_400) == 0)
    }

    @Test("Ein Tag Differenz zwischen zwei alsUTCDatum-Werten entspricht genau 86.400 Sekunden")
    func testUTCDatenAufeinanderfolgenderTageSind86400SekundenAuseinander() throws {
        let heute = try Kalendertag(jahr: 2026, monat: 8, tag: 12)
        let morgen = heute.plus(tage: 1)
        let differenz = morgen.alsUTCDatum().timeIntervalSince(heute.alsUTCDatum())
        #expect(differenz == 86_400)
    }

    // MARK: - Zeitzonenunabhängigkeit

    /// Der Rundlauf `Kalendertag -> alsUTCDatum() -> init(ausUTCDatum:)` verwendet intern immer
    /// einen fest auf UTC verdrahteten Kalender (nie `Calendar.current`/`TimeZone.current`). Dieser
    /// Test stellt sicher, dass sich am Ergebnis nichts ändert, wenn die **Ambient**-Zeitzone des
    /// Prozesses (`NSTimeZone.default`) auf drei stark unterschiedliche Zeitzonen gesetzt wird –
    /// Europe/Berlin, Pacific/Kiritimati (UTC+14) und Pacific/Midway (UTC−11). Läuft serialisiert,
    /// weil `NSTimeZone.default` globaler, veränderlicher Zustand ist.
    @Suite("Zeitzonenunabhängigkeit", .serialized)
    struct ZeitzonenTests {

        @Test(
            "Der Rundlauf über Date verschiebt den Kalendertag unter keiner der drei Zeitzonen",
            arguments: ["Europe/Berlin", "Pacific/Kiritimati", "Pacific/Midway"]
        )
        func testRundlaufUnterVerschiedenenAmbientZeitzonen(zeitzonenKennung: String) throws {
            let urspruenglicheZeitzone = NSTimeZone.default
            defer { NSTimeZone.default = urspruenglicheZeitzone }

            guard let zeitzone = TimeZone(identifier: zeitzonenKennung) else {
                Issue.record("Zeitzone \(zeitzonenKennung) nicht verfügbar auf diesem System.")
                return
            }
            NSTimeZone.default = zeitzone

            // Testfälle bewusst nahe an einer UTC-Mitternacht, um den „Rundlauf über
            // UTC-Mitternacht" ausdrücklich zu prüfen.
            let testtage = [
                try Kalendertag(jahr: 2026, monat: 1, tag: 1),
                try Kalendertag(jahr: 2026, monat: 3, tag: 29),
                try Kalendertag(jahr: 2026, monat: 12, tag: 31),
                try Kalendertag(jahr: 2024, monat: 2, tag: 29),
            ]

            for tag in testtage {
                let datum = tag.alsUTCDatum()
                let zurueck = try Kalendertag(ausUTCDatum: datum)
                #expect(zurueck == tag, "Kalendertag \(tag) hat sich unter Zeitzone \(zeitzonenKennung) verschoben.")
            }
        }
    }

    // MARK: - Sommerzeitgrenzen Europe/Berlin 2026

    /// Reine Kalendertag-Arithmetik (`plus(tage:)`) verwendet keine Zeitzone und darf durch die
    /// Sommerzeitumstellung nicht beeinflusst werden. Frühjahrsumstellung 2026: 29.03. (Uhren eine
    /// Stunde vor). Herbstumstellung 2026: 25.10. (Uhren eine Stunde zurück). Eine Addition von
    /// einem Tag über diese Tage hinweg darf keinen Kalendertag überspringen oder doppeln.
    @Test(
        "Eine Tagesaddition über die Sommerzeitgrenzen in Europe/Berlin 2026 überspringt oder verdoppelt keinen Tag",
        arguments: [
            (2026, 3, 28, 2026, 3, 29),  // Vortag der Frühjahrsumstellung -> Umstellungstag
            (2026, 3, 29, 2026, 3, 30),  // Umstellungstag -> Folgetag
            (2026, 10, 24, 2026, 10, 25),  // Vortag der Herbstumstellung -> Umstellungstag
            (2026, 10, 25, 2026, 10, 26),  // Umstellungstag -> Folgetag
        ]
    )
    func testTagesadditionUeberSommerzeitgrenzen(
        vonJahr: Int,
        vonMonat: Int,
        vonTag: Int,
        erwarteterJahr: Int,
        erwarteterMonat: Int,
        erwarteterTag: Int
    ) throws {
        let von = try Kalendertag(jahr: vonJahr, monat: vonMonat, tag: vonTag)
        let erwartet = try Kalendertag(jahr: erwarteterJahr, monat: erwarteterMonat, tag: erwarteterTag)
        #expect(von.plus(tage: 1) == erwartet)
        #expect(von.differenzInTagen(zu: erwartet) == 1)
    }
}
