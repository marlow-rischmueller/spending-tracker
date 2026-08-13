import AusgabenDomain
import Testing

/// Pflichttestfälle zur Monatsende-Regel aus ADR-006: Ein Anker am 29., 30. oder 31. fällt in
/// kürzeren Monaten auf den letzten Kalendertag, ohne dass der ursprüngliche Anker verloren geht.
/// Die Erwartungswerte sind unabhängig von der Implementierung anhand der bekannten Monatslängen
/// von 2024 (Schaltjahr) und 2025 (Nichtschaltjahr) von Hand/mit einem unabhängigen Skript
/// hergeleitet, nicht aus dem Produktivcode abgeleitet.
@Suite("Kalendertag – Monats- und Jahresanker")
struct KalendertagAnkerTests {

    /// 24 aufeinanderfolgende Monate ab Januar 2024 für Anker 29, jeweils als (Jahr, Monat, Tag).
    /// 2024 ist ein Schaltjahr (Feb = 29 Tage), 2025 keines (Feb = 28 Tage).
    private static let anker29ErwarteteFolge: [(Int, Int, Int)] = [
        (2024, 1, 29), (2024, 2, 29), (2024, 3, 29), (2024, 4, 29), (2024, 5, 29), (2024, 6, 29),
        (2024, 7, 29), (2024, 8, 29), (2024, 9, 29), (2024, 10, 29), (2024, 11, 29), (2024, 12, 29),
        (2025, 1, 29), (2025, 2, 28), (2025, 3, 29), (2025, 4, 29), (2025, 5, 29), (2025, 6, 29),
        (2025, 7, 29), (2025, 8, 29), (2025, 9, 29), (2025, 10, 29), (2025, 11, 29), (2025, 12, 29),
    ]

    /// Dieselbe Folge für Anker 30.
    private static let anker30ErwarteteFolge: [(Int, Int, Int)] = [
        (2024, 1, 30), (2024, 2, 29), (2024, 3, 30), (2024, 4, 30), (2024, 5, 30), (2024, 6, 30),
        (2024, 7, 30), (2024, 8, 30), (2024, 9, 30), (2024, 10, 30), (2024, 11, 30), (2024, 12, 30),
        (2025, 1, 30), (2025, 2, 28), (2025, 3, 30), (2025, 4, 30), (2025, 5, 30), (2025, 6, 30),
        (2025, 7, 30), (2025, 8, 30), (2025, 9, 30), (2025, 10, 30), (2025, 11, 30), (2025, 12, 30),
    ]

    /// Dieselbe Folge für Anker 31.
    private static let anker31ErwarteteFolge: [(Int, Int, Int)] = [
        (2024, 1, 31), (2024, 2, 29), (2024, 3, 31), (2024, 4, 30), (2024, 5, 31), (2024, 6, 30),
        (2024, 7, 31), (2024, 8, 31), (2024, 9, 30), (2024, 10, 31), (2024, 11, 30), (2024, 12, 31),
        (2025, 1, 31), (2025, 2, 28), (2025, 3, 31), (2025, 4, 30), (2025, 5, 31), (2025, 6, 30),
        (2025, 7, 31), (2025, 8, 31), (2025, 9, 30), (2025, 10, 31), (2025, 11, 30), (2025, 12, 31),
    ]

    @Test("Monatsanker 29 über 24 Folgemonate ab Januar 2024")
    func testMonatsanker29Ueber24Folgemonate() throws {
        try pruefeFolge(anker: 29, erwartet: Self.anker29ErwarteteFolge)
    }

    @Test("Monatsanker 30 über 24 Folgemonate ab Januar 2024")
    func testMonatsanker30Ueber24Folgemonate() throws {
        try pruefeFolge(anker: 30, erwartet: Self.anker30ErwarteteFolge)
    }

    @Test("Monatsanker 31 über 24 Folgemonate ab Januar 2024")
    func testMonatsanker31Ueber24Folgemonate() throws {
        try pruefeFolge(anker: 31, erwartet: Self.anker31ErwarteteFolge)
    }

    /// Prüft die vorgegebene Folge sowohl über wiederholtes `plus(monate: 1, anker:)` ab dem ersten
    /// Eintrag (die realistische Nutzung: derselbe Anker wird bei jedem Schritt erneut mitgegeben)
    /// als auch über direktes `plus(monate: n, anker:)` vom Startpunkt aus (muss zum selben
    /// Ergebnis führen).
    private func pruefeFolge(anker: Int, erwartet: [(Int, Int, Int)]) throws {
        let start = try Kalendertag(jahr: erwartet[0].0, monat: erwartet[0].1, tag: erwartet[0].2)

        var laufend = start
        for (index, erwarteterEintrag) in erwartet.enumerated() where index > 0 {
            laufend = laufend.plus(monate: 1, anker: anker)
            let erwarteterTag = try Kalendertag(
                jahr: erwarteterEintrag.0,
                monat: erwarteterEintrag.1,
                tag: erwarteterEintrag.2
            )
            #expect(laufend == erwarteterTag, "Schritt \(index) für Anker \(anker) weicht ab.")
        }

        for (index, erwarteterEintrag) in erwartet.enumerated() {
            let direkt = start.plus(monate: index, anker: anker)
            let erwarteterTag = try Kalendertag(
                jahr: erwarteterEintrag.0,
                monat: erwarteterEintrag.1,
                tag: erwarteterEintrag.2
            )
            #expect(direkt == erwarteterTag, "Direkte Addition um \(index) Monate für Anker \(anker) weicht ab.")
        }
    }

    /// Der explizit im Auftrag genannte Nachweis: 31.01. → 28.02. → 31.03. – der Anker 31 geht nach
    /// dem kurzen Februar nicht verloren, sondern greift im März wieder.
    @Test("Anker 31 greift nach einem kurzen Monat wieder: 31.01. → 28.02. → 31.03.")
    func testAnker31GreiftNachKurzemMonatWieder() throws {
        let start = try Kalendertag(jahr: 2025, monat: 1, tag: 31)
        let februar = start.plus(monate: 1, anker: 31)
        #expect(februar == (try Kalendertag(jahr: 2025, monat: 2, tag: 28)))
        let maerz = februar.plus(monate: 1, anker: 31)
        #expect(maerz == (try Kalendertag(jahr: 2025, monat: 3, tag: 31)))
    }

    // MARK: - Jahresanker 29.02. über mehrere Jahre

    /// 2024 ist ein Schaltjahr, 2025–2027 nicht, 2028 wieder. Der Jahresanker 29 muss über die drei
    /// Nichtschaltjahre hinweg auf 28.02. klemmen und im nächsten Schaltjahr wieder auf den 29.
    /// zurückspringen.
    @Test("Jahresanker 29.02. bleibt über mehrere Jahre erhalten und greift im nächsten Schaltjahr wieder")
    func testJahresanker29FebruarUeberMehrereJahre() throws {
        let erwartet: [(Int, Int, Int)] = [
            (2024, 2, 29),
            (2025, 2, 28),
            (2026, 2, 28),
            (2027, 2, 28),
            (2028, 2, 29),
            (2029, 2, 28),
        ]
        var laufend = try Kalendertag(jahr: erwartet[0].0, monat: erwartet[0].1, tag: erwartet[0].2)
        for (index, eintrag) in erwartet.enumerated() where index > 0 {
            laufend = laufend.plus(jahre: 1, anker: 29)
            let erwarteterTag = try Kalendertag(jahr: eintrag.0, monat: eintrag.1, tag: eintrag.2)
            #expect(laufend == erwarteterTag, "Schritt \(index) weicht ab.")
        }
    }

    @Test("Februar in Schaltjahr und Nichtschaltjahr: tageImMonat und letzterTagDesMonats stimmen überein")
    func testFebruarSchaltjahrUndNichtschaltjahr() throws {
        let schaltjahrFebruar = try Kalendertag(jahr: 2024, monat: 2, tag: 1)
        let nichtschaltjahrFebruar = try Kalendertag(jahr: 2026, monat: 2, tag: 1)
        #expect(schaltjahrFebruar.letzterTagDesMonats().tag == 29)
        #expect(nichtschaltjahrFebruar.letzterTagDesMonats().tag == 28)
    }
}
