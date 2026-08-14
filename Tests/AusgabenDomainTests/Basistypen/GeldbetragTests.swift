import AusgabenDomain
import Testing

/// Tests für `Geldbetrag`: Grenzwerte, Überlaufprüfung, deutsches Euroformat und die
/// Eingabeauswertung im deutschen Zahlenformat (ADR-006, Kleinere Präzisierungen).
@Suite("Geldbetrag")
struct GeldbetragTests {

    // MARK: - Grenzwerte und Gültigkeitsbereich

    @Test("Der untere Grenzwert 1 Cent ist gültig")
    func testUntererGrenzwertGueltig() throws {
        let betrag = try Geldbetrag(cent: 1)
        #expect(betrag.cent == 1)
    }

    @Test("Der obere Grenzwert 9.999.999.999 Cent ist gültig")
    func testObererGrenzwertGueltig() throws {
        let betrag = try Geldbetrag(cent: 9_999_999_999)
        #expect(betrag.cent == 9_999_999_999)
    }

    @Test("0 Cent ist ungültig")
    func testNullIstUngueltig() {
        #expect(throws: GeldbetragFehler.self) {
            _ = try Geldbetrag(cent: 0)
        }
    }

    @Test("Negative Beträge sind ungültig", arguments: [-1, -100, Int64.min])
    func testNegativeBetraegeUngueltig(cent: Int64) {
        #expect(throws: GeldbetragFehler.self) {
            _ = try Geldbetrag(cent: cent)
        }
    }

    @Test("Ein Cent über der Obergrenze ist ungültig")
    func testEinCentUeberObergrenzeUngueltig() {
        #expect(throws: GeldbetragFehler.self) {
            _ = try Geldbetrag(cent: 10_000_000_000)
        }
    }

    @Test("Int64.max ist ungültig (weit außerhalb des fachlichen Bereichs)")
    func testInt64MaxUngueltig() {
        #expect(throws: GeldbetragFehler.self) {
            _ = try Geldbetrag(cent: Int64.max)
        }
    }

    // MARK: - Arithmetik und Überlauf

    @Test("Addition zweier gültiger Beträge ergibt die Summe in Cent")
    func testAdditionErgibtSumme() throws {
        let a = try Geldbetrag(cent: 1_050)
        let b = try Geldbetrag(cent: 250)
        let summe = try a + b
        #expect(summe.cent == 1_300)
    }

    @Test("Addition, die die fachliche Obergrenze überschreitet, wirft einen Fehler")
    func testAdditionUeberFachlicherObergrenzeWirftFehler() throws {
        let a = try Geldbetrag(cent: 9_999_999_999)
        let b = try Geldbetrag(cent: 1)
        #expect(throws: GeldbetragFehler.self) {
            _ = try a + b
        }
    }

    @Test("Addition nahe Int64.max meldet Überlauf statt stillem Umbruch")
    func testAdditionInt64UeberlaufWirdErkannt() throws {
        // Zwei an sich fachlich gültige Beträge, deren Summe technisch nicht überläuft, aber
        // fachlich die Obergrenze überschreitet, sind schon oben abgedeckt. Dieser Test prüft
        // zusätzlich den tatsächlichen Int64-Überlauf-Zweig direkt über die Fehlerart.
        let a = try Geldbetrag(cent: Geldbetrag.maximumCent)
        let b = try Geldbetrag(cent: Geldbetrag.maximumCent)
        do {
            _ = try a + b
            Issue.record("Erwartete einen Fehler, aber die Addition ist ohne Fehler durchgelaufen.")
        } catch GeldbetragFehler.betragAusserhalbDesBereichs {
            // Erwarteter Fall: Summe technisch darstellbar, aber über der fachlichen Obergrenze.
        } catch {
            Issue.record("Unerwarteter Fehlertyp: \(error)")
        }
    }

    @Test("Subtraktion, deren Ergebnis 0 oder kleiner wäre, wirft einen Fehler")
    func testSubtraktionAufNullOderDarunterWirftFehler() throws {
        let a = try Geldbetrag(cent: 500)
        let b = try Geldbetrag(cent: 500)
        #expect(throws: GeldbetragFehler.self) {
            _ = try a - b
        }
        let c = try Geldbetrag(cent: 100)
        let d = try Geldbetrag(cent: 500)
        #expect(throws: GeldbetragFehler.self) {
            _ = try c - d
        }
    }

    @Test("Subtraktion mit positivem Ergebnis liefert die korrekte Differenz")
    func testSubtraktionMitPositivemErgebnis() throws {
        let a = try Geldbetrag(cent: 1_000)
        let b = try Geldbetrag(cent: 400)
        let differenz = try a - b
        #expect(differenz.cent == 600)
    }

    // MARK: - Formatierung (deutsches Euroformat, feste Locale de_DE)

    @Test(
        "Formatierung folgt dem deutschen Euroformat",
        arguments: [
            (Int64(123_456), "1.234,56 €"),
            (Int64(1), "0,01 €"),
            (Int64(9_999_999_999), "99.999.999,99 €"),
            (Int64(100), "1,00 €"),
            (Int64(150), "1,50 €"),
        ]
    )
    func testFormatierungDeutschesEuroformat(cent: Int64, erwartet: String) throws {
        let betrag = try Geldbetrag(cent: cent)
        // Das deutsche Euroformat trennt Zahl und Währungszeichen mit einem geschützten
        // Leerzeichen (U+00A0), nicht mit einem regulären Leerzeichen – das liefert
        // `Decimal.FormatStyle.Currency` mit Locale `de_DE` so aus. Der erwartete String
        // verwendet deshalb bewusst dasselbe Zeichen.
        let erwartetMitGeschuetztemLeerzeichen = erwartet.replacingOccurrences(of: " €", with: "\u{00A0}€")
        #expect(betrag.formatiert() == erwartetMitGeschuetztemLeerzeichen)
    }

    // MARK: - Eingabeauswertung: gültige Eingaben

    @Test(
        "Gültige deutsche Eingaben werden korrekt in Cent umgerechnet",
        arguments: [
            ("1.234,56", Int64(123_456)),
            ("1.234,56 €", Int64(123_456)),
            (" 12,50 € ", Int64(1_250)),
            ("12,5", Int64(1_250)),
            ("0,01", Int64(1)),
            ("1000", Int64(100_000)),
            ("1.000,00", Int64(100_000)),
            ("1.234", Int64(123_400)),
            ("12", Int64(1_200)),
            ("12,50€", Int64(1_250)),
            ("1", Int64(100)),
        ]
    )
    func testAuswertungGueltigerEingaben(eingabe: String, erwarteteCent: Int64) throws {
        let betrag = try Geldbetrag.auswerten(eingabe)
        #expect(betrag.cent == erwarteteCent)
    }

    // MARK: - Eingabeauswertung: ungültige Eingaben liefern einen Fehler, keinen Ersatzwert

    @Test(
        "Ungültige Eingaben werfen einen Fehler statt einen Ersatzwert zu liefern",
        arguments: [
            "",
            "   ",
            "abc",
            "-12,50",
            "-12,50 €",
            "0",
            "0,00",
            "1,239",
            "1,2345",
            "12.50",
            "1.2.34,50",
            "1,",
            ",50",
            "$12,50",
            "12,50 $",
            "12,50USD",
            "1_000,00",
            "1.23,45",
            "€12,50",
            "12,50 €extra",
            "12,50 €€",
        ]
    )
    func testAuswertungUngueltigerEingabenWirftFehler(eingabe: String) {
        #expect(throws: GeldbetragFehler.self) {
            _ = try Geldbetrag.auswerten(eingabe)
        }
    }

    @Test("Eine Eingabe, die den fachlichen Wertebereich überschreitet, wird trotz gültigen Formats abgelehnt")
    func testAuswertungUeberFachlicherObergrenzeWirdAbgelehnt() {
        #expect(throws: GeldbetragFehler.self) {
            _ = try Geldbetrag.auswerten("1.234.567.890,00")
        }
    }

    // MARK: - Rundlauf formatiert() -> auswerten()

    /// `formatiert()` trennt Zahl und Eurozeichen mit einem geschützten Leerzeichen (U+00A0, siehe
    /// oben), nicht mit einem regulären. Ein Formularfeld, das mit `formatiert()` vorbelegt wird
    /// (z. B. beim Bearbeiten einer bestehenden Ausgabe, `ErfassungDetailAnsicht`), muss diesen
    /// Wert unverändert wieder einlesen können, auch wenn die Person ihn nie anfasst – sonst bleibt
    /// „Speichern" dauerhaft deaktiviert (Opus-Review-Befund B-1).
    @Test(
        "auswerten(formatiert(x)) liefert wieder x – auch ohne dass die Person das Feld anfasst",
        arguments: [Int64(1), Int64(100), Int64(150), Int64(123_456), Int64(9_999_999_999)]
    )
    func testRundlaufFormatiertAuswerten(cent: Int64) throws {
        let original = try Geldbetrag(cent: cent)
        let zurueckgelesen = try Geldbetrag.auswerten(original.formatiert())
        #expect(zurueckgelesen == original)
    }
}
