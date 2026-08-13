import AusgabenDomain
import Testing

/// Tests für den einfachen Baustein `Kalenderzeitraum` (Start/Ende, beide eingeschlossen).
@Suite("Kalenderzeitraum")
struct KalenderzeitraumTests {

    @Test("Ein Zeitraum mit Ende vor Start ist ungültig")
    func testEndeVorStartUngueltig() throws {
        let start = try Kalendertag(jahr: 2026, monat: 3, tag: 10)
        let ende = try Kalendertag(jahr: 2026, monat: 3, tag: 9)
        #expect(throws: KalenderzeitraumFehler.self) {
            _ = try Kalenderzeitraum(start: start, ende: ende)
        }
    }

    @Test("Ein Zeitraum mit identischem Start und Ende ist gültig und hat Länge 1")
    func testEinTagZeitraum() throws {
        let tag = try Kalendertag(jahr: 2026, monat: 3, tag: 10)
        let zeitraum = try Kalenderzeitraum(start: tag, ende: tag)
        #expect(zeitraum.tageAnzahl() == 1)
        #expect(zeitraum.enthaelt(tag))
    }

    @Test("tageAnzahl zählt beide Grenzen mit")
    func testTageAnzahl() throws {
        let start = try Kalendertag(jahr: 2026, monat: 1, tag: 1)
        let ende = try Kalendertag(jahr: 2026, monat: 1, tag: 31)
        let zeitraum = try Kalenderzeitraum(start: start, ende: ende)
        #expect(zeitraum.tageAnzahl() == 31)
    }

    @Test("enthaelt liefert korrekt true innerhalb und false außerhalb des Zeitraums")
    func testEnthaelt() throws {
        let start = try Kalendertag(jahr: 2026, monat: 1, tag: 10)
        let ende = try Kalendertag(jahr: 2026, monat: 1, tag: 20)
        let zeitraum = try Kalenderzeitraum(start: start, ende: ende)

        #expect(zeitraum.enthaelt(try Kalendertag(jahr: 2026, monat: 1, tag: 10)))
        #expect(zeitraum.enthaelt(try Kalendertag(jahr: 2026, monat: 1, tag: 15)))
        #expect(zeitraum.enthaelt(try Kalendertag(jahr: 2026, monat: 1, tag: 20)))
        #expect(!zeitraum.enthaelt(try Kalendertag(jahr: 2026, monat: 1, tag: 9)))
        #expect(!zeitraum.enthaelt(try Kalendertag(jahr: 2026, monat: 1, tag: 21)))
    }
}
