import Foundation

/// Ein Geldbetrag in Euro, centgenau als ganze Zahl gespeichert.
///
/// Warum ganze Cent statt `Double`: Fließkommazahlen können 0,1 nicht exakt darstellen; Fehler
/// summieren sich über viele Ausgaben hinweg unbemerkt auf. `Decimal` wäre korrekt, lädt aber dazu
/// ein, Zwischenwerte mit Nachkommastellen zu erzeugen. Ganze Cent machen jede Rundung zu einer
/// bewussten Codezeile (ADR-006).
///
/// Ein `Geldbetrag` ist immer positiv (F-03): 0 € und negative Beträge sind fachlich ungültig und
/// werden bereits bei der Erzeugung abgelehnt.
public struct Geldbetrag: Equatable, Hashable, Sendable {
    /// Kleinster gültiger Betrag: 1 Cent.
    public static let minimumCent: Int64 = 1
    /// Größter gültiger Betrag: 9.999.999.999 Cent (99.999.999,99 Euro).
    public static let maximumCent: Int64 = 9_999_999_999

    /// Die einzige im MVP unterstützte Währung. Bewusst als Konstante statt als freies Feld, damit
    /// Mehrwährungsfähigkeit eine spätere, eigene Entscheidung bleibt (ADR-006, Abschnitt 7).
    public static let waehrung = "EUR"

    /// Der Betrag in ganzen Cent.
    public let cent: Int64

    /// Erzeugt einen Geldbetrag aus ganzen Cent. Schlägt fehl, wenn der Wert außerhalb des gültigen
    /// Bereichs liegt (0, negativ oder über der Obergrenze).
    public init(cent: Int64) throws(GeldbetragFehler) {
        guard (Self.minimumCent...Self.maximumCent).contains(cent) else {
            throw GeldbetragFehler.betragAusserhalbDesBereichs(cent: cent)
        }
        self.cent = cent
    }

    // MARK: - Arithmetik

    /// Addiert zwei Geldbeträge. Prüft explizit auf Überlauf, statt wie eine reine `Int64`-Addition
    /// bei Über- oder Unterschreitung stillschweigend umzubrechen – und lehnt Ergebnisse außerhalb
    /// des gültigen Wertebereichs ab, auch wenn die reine `Int64`-Arithmetik selbst nicht überläuft.
    public static func + (lhs: Geldbetrag, rhs: Geldbetrag) throws(GeldbetragFehler) -> Geldbetrag {
        let (summe, uebergelaufen) = lhs.cent.addingReportingOverflow(rhs.cent)
        guard !uebergelaufen else {
            throw GeldbetragFehler.ueberlaufBeiAddition
        }
        return try Geldbetrag(cent: summe)
    }

    /// Subtrahiert `rhs` von `lhs`. Ein Ergebnis von 0 oder darunter ist kein gültiger Geldbetrag
    /// (F-03) und wird als Fehler gemeldet statt als negativer oder Null-Betrag zurückgegeben.
    public static func - (lhs: Geldbetrag, rhs: Geldbetrag) throws(GeldbetragFehler) -> Geldbetrag {
        let (differenz, uebergelaufen) = lhs.cent.subtractingReportingOverflow(rhs.cent)
        guard !uebergelaufen else {
            throw GeldbetragFehler.ueberlaufBeiAddition
        }
        return try Geldbetrag(cent: differenz)
    }

    // MARK: - Formatierung (Ausgabe)

    /// Feste deutsche Locale für Formatierung und Eingabeauswertung – ausdrücklich **nicht** die
    /// Locale des Geräts, damit die Darstellung unabhängig von den Systemeinstellungen immer dem
    /// deutschen Euroformat entspricht (ADR-006).
    private static let deutscheLocale = Locale(identifier: "de_DE")

    private static let waehrungsFormat = Decimal.FormatStyle.Currency(code: Geldbetrag.waehrung, locale: deutscheLocale)

    /// Formatiert den Betrag im deutschen Euroformat, z. B. `1.234,56 €`.
    ///
    /// Verwendet `Decimal.FormatStyle` mit fest gesetzter Locale `de_DE` (ADR-006). Die Umrechnung
    /// von ganzen Cent in `Decimal` (Division durch 100) ist exakt, weil `Decimal` im Gegensatz zu
    /// `Double` Basis-10-Brüche verlustfrei darstellt.
    public func formatiert() -> String {
        Self.formatiert(cent: cent)
    }

    /// Formatiert einen beliebigen Cent-Betrag im deutschen Euroformat, unabhängig von den
    /// `Geldbetrag`-Gültigkeitsgrenzen (1...`maximumCent`).
    ///
    /// Für P9-Auswertungssummen (`Auswertung.swift`): Eine Summe über mehrere Ausgaben ist bei einem
    /// leeren Zeitraum/Filter legitim `0` – ein Wert, den `Geldbetrag` selbst nicht darstellen darf
    /// (F-03: 0 € ist als **einzelne Ausgabe** ungültig, eine **Summe** von null Ausgaben ist es
    /// nicht). Diese statische Funktion trennt die reine Formatierung von der Geldbetrag-Gültigkeit,
    /// ohne die Formatierungslogik ein zweites Mal zu implementieren.
    public static func formatiert(cent: Int64) -> String {
        let betragAlsDecimal = Decimal(sign: .plus, exponent: -2, significand: Decimal(cent))
        return betragAlsDecimal.formatted(Self.waehrungsFormat)
    }

    // MARK: - Eingabeauswertung

    /// Wertet eine Benutzereingabe im deutschen Zahlenformat aus (Komma als Dezimaltrenner, Punkt
    /// als Tausendertrenner, optionales nachgestelltes „€“, führende/folgende Leerzeichen erlaubt).
    ///
    /// Warum keine reine `Decimal(string:format:)`-Auswertung: Der Foundation-Parser für
    /// `Decimal.FormatStyle.Currency` ist beim Einlesen überraschend nachsichtig – er interpretiert
    /// z. B. `"1.2.34,50"` stillschweigend nur als `1` und ignoriert den Rest der Eingabe, statt einen
    /// Fehler zu liefern; ebenso werden ein falsches Währungszeichen oder mehr als zwei
    /// Nachkommastellen klaglos akzeptiert. Das verletzt die Anforderung „ungültige Eingaben liefern
    /// einen Fehler, keinen Ersatzwert“. Deshalb wird die Eingabe zunächst über ein reguläres
    /// Ausdrucksmuster streng gegen das deutsche Zahlenformat geprüft und danach mit exakter
    /// Ganzzahlarithmetik (nicht `Decimal`) in Cent umgerechnet. Die Ausgabeformatierung oben nutzt
    /// weiterhin `FormatStyle`, wie von ADR-006 vorgesehen – nur die Eingaberichtung braucht diese
    /// zusätzliche Absicherung.
    public static func auswerten(_ eingabe: String) throws(GeldbetragFehler) -> Geldbetrag {
        // `formatiert()` setzt über `Decimal.FormatStyle.Currency` (Locale de_DE) ein geschütztes
        // Leerzeichen (U+00A0, teils auch das schmale U+202F) vor das Eurozeichen statt eines
        // gewöhnlichen ASCII-Leerzeichens. Ohne diese Normalisierung würde `auswerten(formatiert(x))`
        // nicht zu `x` zurückführen – ein Formular, das ein Feld mit `formatiert()` vorbelegt (z. B.
        // beim Bearbeiten einer Ausgabe) könnte den unveränderten Vorgabewert dann nie wieder
        // einlesen (Opus-Review-Befund B-1). Die äußere `trimmingCharacters(in: .whitespaces)`-Prüfung
        // reicht dafür nicht: Sie entfernt nur Leerraum an den Rändern, das geschützte Leerzeichen
        // steht aber mitten in der Zeichenkette, direkt vor dem Eurozeichen.
        let ohneGeschuetzenLeerraum =
            eingabe
            .replacingOccurrences(of: "\u{00A0}", with: " ")
            .replacingOccurrences(of: "\u{202F}", with: " ")
        let getrimmt = ohneGeschuetzenLeerraum.trimmingCharacters(in: .whitespaces)

        // Reguläres Ausdrucksmuster für das deutsche Zahlenformat: optionales Minus, Ganzzahlteil
        // (entweder ohne Gruppierung oder korrekt in Dreiergruppen mit „.“ gruppiert), optionaler
        // Nachkommateil mit „,“ und 1–2 Stellen, optionales nachgestelltes Eurozeichen mit höchstens
        // einem Leerzeichen davor. Als lokale Konstante statt gecachter `static let`: Das
        // Regex-Literal wird zur Kompilierzeit geprüft, aber bei jedem Aufruf neu aus dem Literal
        // gebaut – dadurch ist keine globale veränderliche Zustandshaltung nötig, die im strikten
        // Swift-6-Modus `nonisolated(unsafe)` oder `@unchecked Sendable` erfordert hätte.
        let eingabeMuster =
            #/(?<vorzeichen>-)?(?<ganzzahlTeil>[1-9]\d{0,2}(?:\.\d{3})+|0|[1-9]\d*)(?:,(?<nachkommaTeil>\d{1,2}))?(?: ?€)?/#

        // `try?` auf eine Optional-liefernde werfende Funktion glättet das Ergebnis (SE-0230) auf
        // ein einfaches Optional: nil bedeutet hier sowohl "kein Treffer" als auch "Regex-Fehler".
        guard let treffer = try? eingabeMuster.wholeMatch(in: getrimmt) else {
            throw GeldbetragFehler.ungueltigesFormat
        }

        let istNegativ = treffer.output.vorzeichen != nil
        let ganzzahlTeil = String(treffer.output.ganzzahlTeil).replacingOccurrences(of: ".", with: "")
        let nachkommaRoh = treffer.output.nachkommaTeil.map(String.init) ?? ""
        let nachkommaZweistellig: String
        if nachkommaRoh.isEmpty {
            nachkommaZweistellig = "00"
        } else if nachkommaRoh.count == 1 {
            nachkommaZweistellig = nachkommaRoh + "0"
        } else {
            nachkommaZweistellig = nachkommaRoh
        }

        guard let ganzzahlWert = Int64(ganzzahlTeil), let nachkommaWert = Int64(nachkommaZweistellig) else {
            throw GeldbetragFehler.ungueltigesFormat
        }

        let (euroAlsCent, ueberlauf1) = ganzzahlWert.multipliedReportingOverflow(by: 100)
        guard !ueberlauf1 else { throw GeldbetragFehler.ueberlaufBeiAddition }
        let (gesamtCentBetrag, ueberlauf2) = euroAlsCent.addingReportingOverflow(nachkommaWert)
        guard !ueberlauf2 else { throw GeldbetragFehler.ueberlaufBeiAddition }

        let gesamtCent = istNegativ ? -gesamtCentBetrag : gesamtCentBetrag
        return try Geldbetrag(cent: gesamtCent)
    }
}

extension Geldbetrag: Comparable {
    public static func < (lhs: Geldbetrag, rhs: Geldbetrag) -> Bool {
        lhs.cent < rhs.cent
    }
}

extension Geldbetrag: Codable {
    private enum CodingKeys: String, CodingKey {
        case cent, waehrung
    }

    /// Validiert beim Dekodieren sowohl den Wertebereich als auch die Währung: Ein importierter
    /// Datensatz mit einer anderen Währung als EUR oder einem Betrag außerhalb des Bereichs ist
    /// fachlich ungültig und wird abgelehnt, statt stillschweigend übernommen zu werden.
    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let waehrung = try container.decode(String.self, forKey: .waehrung)
        guard waehrung == Self.waehrung else {
            throw DecodingError.dataCorruptedError(
                forKey: .waehrung,
                in: container,
                debugDescription: "Nur die Währung EUR wird unterstützt."
            )
        }
        let cent = try container.decode(Int64.self, forKey: .cent)
        do {
            try self.init(cent: cent)
        } catch {
            throw DecodingError.dataCorruptedError(
                forKey: .cent,
                in: container,
                debugDescription: "Geldbetrag liegt außerhalb des gültigen Bereichs."
            )
        }
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(cent, forKey: .cent)
        try container.encode(Self.waehrung, forKey: .waehrung)
    }
}

/// Fehler rund um die Erzeugung, Arithmetik und Eingabeauswertung von `Geldbetrag`.
public enum GeldbetragFehler: Error, Equatable, Sendable {
    case betragAusserhalbDesBereichs(cent: Int64)
    case ueberlaufBeiAddition
    case ungueltigesFormat
}

extension GeldbetragFehler: LocalizedError {
    public var errorDescription: String? {
        switch self {
        case .betragAusserhalbDesBereichs:
            return "Der Betrag muss zwischen 0,01 € und 99.999.999,99 € liegen."
        case .ueberlaufBeiAddition:
            return "Das Ergebnis der Berechnung liegt außerhalb des zulässigen Wertebereichs."
        case .ungueltigesFormat:
            return "Der Betrag konnte nicht gelesen werden. Bitte im Format „12,50 €“ eingeben."
        }
    }
}
