import AusgabenDomain
import Foundation
import Testing

/// P9.1 Schritt 7: die Qualitätskaskade für das Logo-JPEG (E-5).
///
/// Geprüft wird nicht nur das Ergebnis, sondern die **Anzahl und Reihenfolge der Kodierversuche**:
/// Die Matrix verlangt „bei mehr als 256 KB genau ein zweiter Versuch mit Qualität 0,6". Ein Test,
/// der nur die Ausgabegröße prüft, würde eine Schleife über beliebig viele Qualitätsstufen nicht
/// bemerken.
@Suite("LogoKompression")
struct LogoKompressionTests {

    /// Sammelt die Qualitätswerte, mit denen kodiert wurde, und liefert Daten der gewünschten Größe.
    private final class Kodierprotokoll: @unchecked Sendable {
        private(set) var qualitaeten: [Double] = []
        private let groessen: [Double: Int?]

        init(groessen: [Double: Int?]) {
            self.groessen = groessen
        }

        func kodieren(_ qualitaet: Double) -> Data? {
            qualitaeten.append(qualitaet)
            guard let eintrag = groessen[qualitaet], let anzahl = eintrag else { return nil }
            return Data(repeating: 0x42, count: anzahl)
        }
    }

    private let grenze = HaendlerLogo.maximaleByteGroesse

    @Test("Reicht Qualität 0,8, wird genau einmal kodiert")
    func testErsteStufeReicht() throws {
        let protokoll = Kodierprotokoll(groessen: [0.8: 40_000, 0.6: 20_000])
        let daten = try LogoKompression.kodierenMitGrenze(protokoll.kodieren)

        #expect(daten.count == 40_000)
        #expect(protokoll.qualitaeten == [LogoKompression.ersteQualitaet])
    }

    @Test("Genau die Grenze von 256 KB ist zulässig und löst keinen zweiten Versuch aus")
    func testGrenzwertGenauErreicht() throws {
        let protokoll = Kodierprotokoll(groessen: [0.8: grenze, 0.6: 1_000])
        let daten = try LogoKompression.kodierenMitGrenze(protokoll.kodieren)

        #expect(daten.count == grenze)
        #expect(protokoll.qualitaeten == [LogoKompression.ersteQualitaet])
    }

    @Test("Ein einziges Byte über der Grenze löst genau einen zweiten Versuch mit 0,6 aus")
    func testEinByteUeberDerGrenze() throws {
        let protokoll = Kodierprotokoll(groessen: [0.8: grenze + 1, 0.6: grenze])
        let daten = try LogoKompression.kodierenMitGrenze(protokoll.kodieren)

        #expect(daten.count == grenze)
        #expect(protokoll.qualitaeten == [LogoKompression.ersteQualitaet, LogoKompression.zweiteQualitaet])
    }

    @Test("Bleibt auch 0,6 zu groß, wird abgelehnt – ohne dritten Versuch")
    func testBeideStufenZuGross() {
        let protokoll = Kodierprotokoll(groessen: [0.8: grenze * 3, 0.6: grenze + 5])

        #expect(throws: LogoAufbereitungsFehler.zuGross(byteGroesse: grenze + 5)) {
            _ = try LogoKompression.kodierenMitGrenze(protokoll.kodieren)
        }
        #expect(protokoll.qualitaeten == [LogoKompression.ersteQualitaet, LogoKompression.zweiteQualitaet])
    }

    @Test("Schlägt das Kodieren der ersten Stufe fehl, gibt es keinen zweiten Versuch")
    func testErsteStufeSchlaegtFehl() {
        let protokoll = Kodierprotokoll(groessen: [0.8: nil, 0.6: 1_000])

        #expect(throws: LogoAufbereitungsFehler.kodierungFehlgeschlagen) {
            _ = try LogoKompression.kodierenMitGrenze(protokoll.kodieren)
        }
        #expect(protokoll.qualitaeten == [LogoKompression.ersteQualitaet])
    }

    @Test("Schlägt das Kodieren der zweiten Stufe fehl, wird das als Kodierfehler gemeldet")
    func testZweiteStufeSchlaegtFehl() {
        let protokoll = Kodierprotokoll(groessen: [0.8: grenze + 1, 0.6: nil])

        #expect(throws: LogoAufbereitungsFehler.kodierungFehlgeschlagen) {
            _ = try LogoKompression.kodierenMitGrenze(protokoll.kodieren)
        }
        #expect(protokoll.qualitaeten == [LogoKompression.ersteQualitaet, LogoKompression.zweiteQualitaet])
    }

    @Test("Die Fehlermeldung bei Überschreitung ist deutsch und benennt die Grenze")
    func testDeutscheFehlermeldung() throws {
        let fehler = LogoAufbereitungsFehler.zuGross(byteGroesse: 300 * 1024)
        let meldung = try #require(fehler.errorDescription)
        #expect(meldung.contains("256 KB"))
        #expect(meldung.contains("300 KB"))
    }
}
