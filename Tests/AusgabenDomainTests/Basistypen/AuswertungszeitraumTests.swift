import AusgabenDomain
import Testing

/// Tests für `Auswertungszeitraumart`/`Auswertungszeitraum`: die Auflösung der in F-18 genannten
/// Zeitraumarten sowie – als fachlich heikelster Teil – die Vorperiodenregel aus K11. Erwartete
/// Daten sind unabhängig von der Implementierung (per Hand bzw. mit Python-`datetime` als
/// Referenz) hergeleitet.
@Suite("Auswertungszeitraum")
struct AuswertungszeitraumTests {

    // MARK: - Auflösung der Zeitraumarten (F-18)

    @Test("aktuellerMonat löst auf den vollen Kalendermonat von 'heute' auf")
    func testAktuellerMonat() throws {
        let heute = try Kalendertag(jahr: 2026, monat: 3, tag: 15)
        let zeitraum = try Auswertungszeitraum(art: .aktuellerMonat, heute: heute)
        #expect(zeitraum.zeitraum.start == (try Kalendertag(jahr: 2026, monat: 3, tag: 1)))
        #expect(zeitraum.zeitraum.ende == (try Kalendertag(jahr: 2026, monat: 3, tag: 31)))
    }

    @Test("gewaehlterMonat löst einen beliebigen Monat unabhängig von 'heute' auf")
    func testGewaehlterMonat() throws {
        let heute = try Kalendertag(jahr: 2026, monat: 8, tag: 12)
        let zeitraum = try Auswertungszeitraum(art: .gewaehlterMonat(jahr: 2025, monat: 2), heute: heute)
        #expect(zeitraum.zeitraum.start == (try Kalendertag(jahr: 2025, monat: 2, tag: 1)))
        #expect(zeitraum.zeitraum.ende == (try Kalendertag(jahr: 2025, monat: 2, tag: 28)))
    }

    @Test("gewaehlterMonat mit ungültigem Monat wirft einen Fehler")
    func testGewaehlterMonatUngueltig() throws {
        let heute = try Kalendertag(jahr: 2026, monat: 8, tag: 12)
        #expect(throws: AuswertungszeitraumFehler.self) {
            _ = try Auswertungszeitraum(art: .gewaehlterMonat(jahr: 2025, monat: 13), heute: heute)
        }
    }

    @Test("kalenderjahr löst auf das volle Kalenderjahr von 'heute' auf")
    func testKalenderjahr() throws {
        let heute = try Kalendertag(jahr: 2026, monat: 6, tag: 1)
        let zeitraum = try Auswertungszeitraum(art: .kalenderjahr, heute: heute)
        #expect(zeitraum.zeitraum.start == (try Kalendertag(jahr: 2026, monat: 1, tag: 1)))
        #expect(zeitraum.zeitraum.ende == (try Kalendertag(jahr: 2026, monat: 12, tag: 31)))
    }

    @Test("letztesKalenderjahr löst auf das volle Vorjahr auf")
    func testLetztesKalenderjahr() throws {
        let heute = try Kalendertag(jahr: 2026, monat: 6, tag: 1)
        let zeitraum = try Auswertungszeitraum(art: .letztesKalenderjahr, heute: heute)
        #expect(zeitraum.zeitraum.start == (try Kalendertag(jahr: 2025, monat: 1, tag: 1)))
        #expect(zeitraum.zeitraum.ende == (try Kalendertag(jahr: 2025, monat: 12, tag: 31)))
    }

    @Test("yearToDate reicht vom 1. Januar bis einschließlich 'heute'")
    func testYearToDate() throws {
        let heute = try Kalendertag(jahr: 2026, monat: 4, tag: 20)
        let zeitraum = try Auswertungszeitraum(art: .yearToDate, heute: heute)
        #expect(zeitraum.zeitraum.start == (try Kalendertag(jahr: 2026, monat: 1, tag: 1)))
        #expect(zeitraum.zeitraum.ende == heute)
    }

    @Test("letzte365Tage umfasst genau 365 Tage bis einschließlich 'heute'")
    func testLetzte365Tage() throws {
        let heute = try Kalendertag(jahr: 2026, monat: 8, tag: 12)
        let zeitraum = try Auswertungszeitraum(art: .letzte365Tage, heute: heute)
        #expect(zeitraum.zeitraum.start == (try Kalendertag(jahr: 2025, monat: 8, tag: 13)))
        #expect(zeitraum.zeitraum.ende == heute)
        #expect(zeitraum.zeitraum.tageAnzahl() == 365)
    }

    @Test("benutzerdefiniert mit gültigem Zeitraum bis zu einem Jahr wird akzeptiert")
    func testBenutzerdefiniertGueltig() throws {
        let heute = try Kalendertag(jahr: 2026, monat: 8, tag: 12)
        let start = try Kalendertag(jahr: 2025, monat: 12, tag: 1)
        let ende = try Kalendertag(jahr: 2026, monat: 1, tag: 15)
        let zeitraum = try Auswertungszeitraum(art: .benutzerdefiniert(start: start, ende: ende), heute: heute)
        #expect(zeitraum.zeitraum.start == start)
        #expect(zeitraum.zeitraum.ende == ende)
    }

    @Test("benutzerdefiniert mit Ende vor Start wird abgelehnt")
    func testBenutzerdefiniertEndeVorStartAbgelehnt() throws {
        let heute = try Kalendertag(jahr: 2026, monat: 8, tag: 12)
        let start = try Kalendertag(jahr: 2026, monat: 3, tag: 10)
        let ende = try Kalendertag(jahr: 2026, monat: 3, tag: 9)
        #expect(throws: AuswertungszeitraumFehler.self) {
            _ = try Auswertungszeitraum(art: .benutzerdefiniert(start: start, ende: ende), heute: heute)
        }
    }

    @Test("benutzerdefiniert genau ein volles Kalenderjahr (Nichtschaltjahr) wird akzeptiert")
    func testBenutzerdefiniertGenauEinJahrAkzeptiert() throws {
        let heute = try Kalendertag(jahr: 2026, monat: 8, tag: 12)
        let start = try Kalendertag(jahr: 2025, monat: 1, tag: 1)
        let ende = try Kalendertag(jahr: 2025, monat: 12, tag: 31)
        let zeitraum = try Auswertungszeitraum(art: .benutzerdefiniert(start: start, ende: ende), heute: heute)
        #expect(zeitraum.zeitraum.tageAnzahl() == 365)
    }

    @Test("benutzerdefiniert über ein volles Schaltjahr (366 Tage) wird akzeptiert")
    func testBenutzerdefiniertVollesSchaltjahrAkzeptiert() throws {
        let heute = try Kalendertag(jahr: 2026, monat: 8, tag: 12)
        let start = try Kalendertag(jahr: 2024, monat: 1, tag: 1)
        let ende = try Kalendertag(jahr: 2024, monat: 12, tag: 31)
        let zeitraum = try Auswertungszeitraum(art: .benutzerdefiniert(start: start, ende: ende), heute: heute)
        #expect(zeitraum.zeitraum.tageAnzahl() == 366)
    }

    @Test("benutzerdefiniert über einem Jahr (ein Tag mehr als ein Jahr) wird als Fehler abgelehnt")
    func testBenutzerdefiniertUeberEinemJahrAbgelehnt() throws {
        let heute = try Kalendertag(jahr: 2026, monat: 8, tag: 12)
        let start = try Kalendertag(jahr: 2025, monat: 1, tag: 1)
        // Ein Tag mehr als das volle Kalenderjahr 2025 (das bis 2025-12-31 ginge).
        let ende = try Kalendertag(jahr: 2026, monat: 1, tag: 1)
        #expect(throws: AuswertungszeitraumFehler.self) {
            _ = try Auswertungszeitraum(art: .benutzerdefiniert(start: start, ende: ende), heute: heute)
        }
    }

    @Test("benutzerdefiniert mit Start an einem Schalttag: Grenze verwendet die Monatsende-Regel")
    func testBenutzerdefiniertStartAmSchalttagGrenze() throws {
        let heute = try Kalendertag(jahr: 2026, monat: 8, tag: 12)
        let start = try Kalendertag(jahr: 2024, monat: 2, tag: 29)
        // Genau ein Jahr später (28.02.2025, wegen Monatsende-Regel) ist noch gültig …
        let geradeNochGueltig = try Kalendertag(jahr: 2025, monat: 2, tag: 27)
        let zeitraum = try Auswertungszeitraum(
            art: .benutzerdefiniert(start: start, ende: geradeNochGueltig),
            heute: heute
        )
        #expect(zeitraum.zeitraum.ende == geradeNochGueltig)
        // … der 28.02.2025 (die Jahresgrenze selbst) ist bereits mehr als ein Jahr, …
        #expect(throws: AuswertungszeitraumFehler.self) {
            _ = try Auswertungszeitraum(
                art: .benutzerdefiniert(start: start, ende: try Kalendertag(jahr: 2025, monat: 2, tag: 28)),
                heute: heute
            )
        }
        // … und der 1. März 2025 erst recht.
        #expect(throws: AuswertungszeitraumFehler.self) {
            _ = try Auswertungszeitraum(
                art: .benutzerdefiniert(start: start, ende: try Kalendertag(jahr: 2025, monat: 3, tag: 1)),
                heute: heute
            )
        }
    }

    // MARK: - Vorperiodenregel K11: kalenderbasierte Zeiträume

    @Test("Vorperiode von Februar ist Januar, trotz unterschiedlicher Tagesanzahl")
    func testVorperiodeFebruarGegenJanuar() throws {
        let heute = try Kalendertag(jahr: 2026, monat: 2, tag: 15)
        let zeitraum = try Auswertungszeitraum(art: .aktuellerMonat, heute: heute)
        let vorperiode = zeitraum.vorperiode()
        #expect(vorperiode.start == (try Kalendertag(jahr: 2026, monat: 1, tag: 1)))
        #expect(vorperiode.ende == (try Kalendertag(jahr: 2026, monat: 1, tag: 31)))
        #expect(zeitraum.zeitraum.tageAnzahl() == 28)
        #expect(vorperiode.tageAnzahl() == 31)
    }

    @Test("Vorperiode von März ist Februar, trotz unterschiedlicher Tagesanzahl")
    func testVorperiodeMaerzGegenFebruar() throws {
        let heute = try Kalendertag(jahr: 2026, monat: 3, tag: 15)
        let zeitraum = try Auswertungszeitraum(art: .aktuellerMonat, heute: heute)
        let vorperiode = zeitraum.vorperiode()
        #expect(vorperiode.start == (try Kalendertag(jahr: 2026, monat: 2, tag: 1)))
        #expect(vorperiode.ende == (try Kalendertag(jahr: 2026, monat: 2, tag: 28)))
        #expect(zeitraum.zeitraum.tageAnzahl() == 31)
        #expect(vorperiode.tageAnzahl() == 28)
    }

    @Test("Vorperiode von Januar ist Dezember des Vorjahres (Monatswechsel über den Jahreswechsel)")
    func testVorperiodeJanuarGegenDezemberVorjahr() throws {
        let heute = try Kalendertag(jahr: 2026, monat: 1, tag: 15)
        let zeitraum = try Auswertungszeitraum(art: .aktuellerMonat, heute: heute)
        let vorperiode = zeitraum.vorperiode()
        #expect(vorperiode.start == (try Kalendertag(jahr: 2025, monat: 12, tag: 1)))
        #expect(vorperiode.ende == (try Kalendertag(jahr: 2025, monat: 12, tag: 31)))
    }

    @Test("Vorperiode des Kalenderjahres ist das volle Vorjahr")
    func testVorperiodeKalenderjahr() throws {
        let heute = try Kalendertag(jahr: 2026, monat: 6, tag: 1)
        let zeitraum = try Auswertungszeitraum(art: .kalenderjahr, heute: heute)
        let vorperiode = zeitraum.vorperiode()
        #expect(vorperiode.start == (try Kalendertag(jahr: 2025, monat: 1, tag: 1)))
        #expect(vorperiode.ende == (try Kalendertag(jahr: 2025, monat: 12, tag: 31)))
    }

    @Test("Vorperiode von 'letztes Kalenderjahr' ist das Jahr davor")
    func testVorperiodeLetztesKalenderjahr() throws {
        let heute = try Kalendertag(jahr: 2026, monat: 6, tag: 1)
        let zeitraum = try Auswertungszeitraum(art: .letztesKalenderjahr, heute: heute)
        let vorperiode = zeitraum.vorperiode()
        #expect(vorperiode.start == (try Kalendertag(jahr: 2024, monat: 1, tag: 1)))
        #expect(vorperiode.ende == (try Kalendertag(jahr: 2024, monat: 12, tag: 31)))
    }

    // MARK: - Vorperiodenregel K11: Year-to-date

    @Test("Vorperiode von Year-to-date ist derselbe Ausschnitt des Vorjahres")
    func testVorperiodeYearToDate() throws {
        let heute = try Kalendertag(jahr: 2026, monat: 4, tag: 20)
        let zeitraum = try Auswertungszeitraum(art: .yearToDate, heute: heute)
        let vorperiode = zeitraum.vorperiode()
        #expect(vorperiode.start == (try Kalendertag(jahr: 2025, monat: 1, tag: 1)))
        #expect(vorperiode.ende == (try Kalendertag(jahr: 2025, monat: 4, tag: 20)))
    }

    @Test("Vorperiode von Year-to-date mit Stichtag 29.02. eines Schaltjahres fällt im Vorjahr auf den 28.02.")
    func testVorperiodeYearToDateSchalttagStichtag() throws {
        let heute = try Kalendertag(jahr: 2024, monat: 2, tag: 29)
        let zeitraum = try Auswertungszeitraum(art: .yearToDate, heute: heute)
        #expect(zeitraum.zeitraum.ende == heute)
        let vorperiode = zeitraum.vorperiode()
        #expect(vorperiode.start == (try Kalendertag(jahr: 2023, monat: 1, tag: 1)))
        #expect(vorperiode.ende == (try Kalendertag(jahr: 2023, monat: 2, tag: 28)))
    }

    // MARK: - Vorperiodenregel K11: tagesbasierte Zeiträume

    @Test("Vorperiode von 'letzte 365 Tage' ist das unmittelbar davorliegende 365-Tage-Fenster")
    func testVorperiodeLetzte365Tage() throws {
        let heute = try Kalendertag(jahr: 2026, monat: 8, tag: 12)
        let zeitraum = try Auswertungszeitraum(art: .letzte365Tage, heute: heute)
        let vorperiode = zeitraum.vorperiode()
        #expect(vorperiode.start == (try Kalendertag(jahr: 2024, monat: 8, tag: 13)))
        #expect(vorperiode.ende == (try Kalendertag(jahr: 2025, monat: 8, tag: 12)))
        #expect(vorperiode.tageAnzahl() == zeitraum.zeitraum.tageAnzahl())
        // Die beiden Fenster grenzen lückenlos aneinander, ohne sich zu überlappen.
        #expect(vorperiode.ende.plus(tage: 1) == zeitraum.zeitraum.start)
    }

    @Test("Vorperiode von 'letzte 365 Tage' funktioniert auch über einen Jahreswechsel hinweg")
    func testVorperiodeLetzte365TageUeberJahreswechsel() throws {
        let heute = try Kalendertag(jahr: 2026, monat: 1, tag: 10)
        let zeitraum = try Auswertungszeitraum(art: .letzte365Tage, heute: heute)
        let vorperiode = zeitraum.vorperiode()
        #expect(vorperiode.start == (try Kalendertag(jahr: 2024, monat: 1, tag: 12)))
        #expect(vorperiode.ende == (try Kalendertag(jahr: 2025, monat: 1, tag: 10)))
        #expect(vorperiode.tageAnzahl() == 365)
    }

    @Test("Vorperiode eines benutzerdefinierten Zeitraums ist das unmittelbar davorliegende Fenster gleicher Länge")
    func testVorperiodeBenutzerdefiniert() throws {
        let heute = try Kalendertag(jahr: 2026, monat: 8, tag: 12)
        let start = try Kalendertag(jahr: 2025, monat: 12, tag: 1)
        let ende = try Kalendertag(jahr: 2026, monat: 1, tag: 15)
        let zeitraum = try Auswertungszeitraum(art: .benutzerdefiniert(start: start, ende: ende), heute: heute)
        #expect(zeitraum.zeitraum.tageAnzahl() == 46)

        let vorperiode = zeitraum.vorperiode()
        #expect(vorperiode.start == (try Kalendertag(jahr: 2025, monat: 10, tag: 16)))
        #expect(vorperiode.ende == (try Kalendertag(jahr: 2025, monat: 11, tag: 30)))
        #expect(vorperiode.tageAnzahl() == 46)
        #expect(vorperiode.ende.plus(tage: 1) == zeitraum.zeitraum.start)
    }
}
