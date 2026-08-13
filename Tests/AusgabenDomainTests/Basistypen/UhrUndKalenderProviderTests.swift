import AusgabenDomain
import Foundation
import Testing

/// Tests für `Uhr` (`TestUhr`, `SystemUhr`) und `KalenderProvider` (`SystemKalenderProvider`).
@Suite("Uhr und KalenderProvider")
struct UhrUndKalenderProviderTests {

    @Test("TestUhr liefert immer exakt das eingestellte, feste Datum")
    func testTestUhrLiefertFestesDatum() throws {
        let fest = try Kalendertag(jahr: 2024, monat: 2, tag: 29)
        let uhr = TestUhr(fest)
        #expect(uhr.heute() == fest)
        // Mehrfacher Aufruf liefert unverändert denselben Wert – keine versteckte Zustandsänderung.
        #expect(uhr.heute() == fest)
    }

    @Test("SystemKalenderProvider verwendet die injizierte Zeitzone, nicht Calendar.current")
    func testSystemKalenderProviderVerwendetInjizierteZeitzone() throws {
        let zeitzone = try #require(TimeZone(identifier: "Pacific/Kiritimati"))
        let provider = SystemKalenderProvider(zeitzone: zeitzone)
        #expect(provider.kalender.timeZone.identifier == zeitzone.identifier)
        #expect(provider.kalender.identifier == .gregorian)
    }

    @Test("SystemUhr liefert ein plausibles, durch den injizierten KalenderProvider bestimmtes Datum")
    func testSystemUhrLiefertPlausiblesDatum() throws {
        let zeitzone = try #require(TimeZone(identifier: "UTC"))
        let uhr = SystemUhr(kalenderProvider: SystemKalenderProvider(zeitzone: zeitzone))
        let heute = uhr.heute()

        // Kein exakter Tagesvergleich (das wäre wieder von der Ausführungszeit abhängig), aber ein
        // Plausibilitätsnachweis: Das Ergebnis muss innerhalb weniger Sekunden mit einer direkt aus
        // `Date.now` berechneten UTC-Komponente übereinstimmen.
        var kalender = Calendar(identifier: .gregorian)
        kalender.timeZone = zeitzone
        let komponenten = kalender.dateComponents([.year, .month, .day], from: Date.now)
        let erwartet = try Kalendertag(
            jahr: try #require(komponenten.year),
            monat: try #require(komponenten.month),
            tag: try #require(komponenten.day)
        )
        #expect(heute == erwartet)
    }

    @Test("SystemUhr mit unterschiedlichen Zeitzonen kann an Tagesgrenzen unterschiedliche Kalendertage liefern")
    func testSystemUhrUnterschiedlicheZeitzonenKoennenAbweichen() throws {
        // Kein Test eines konkreten Datums (nicht deterministisch), sondern ein struktureller
        // Nachweis: Zwei SystemUhr-Instanzen mit stark unterschiedlichen, aber gültigen Zeitzonen
        // liefern jeweils ein gültiges, in sich konsistentes Datum – ohne Absturz oder Fehler.
        let berlin = try #require(TimeZone(identifier: "Europe/Berlin"))
        let midway = try #require(TimeZone(identifier: "Pacific/Midway"))
        let uhrBerlin = SystemUhr(kalenderProvider: SystemKalenderProvider(zeitzone: berlin))
        let uhrMidway = SystemUhr(kalenderProvider: SystemKalenderProvider(zeitzone: midway))

        let heuteBerlin = uhrBerlin.heute()
        let heuteMidway = uhrMidway.heute()

        // Die beiden Zeitzonen liegen 23 Stunden auseinander; ihre Kalendertage dürfen sich um
        // höchstens einen Tag unterscheiden.
        let differenz = abs(heuteBerlin.differenzInTagen(zu: heuteMidway))
        #expect(differenz <= 1)
    }
}
