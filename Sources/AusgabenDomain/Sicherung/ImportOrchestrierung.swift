import Foundation

/// Der für einen Import relevante lokale Bestand – alle sechs Entitäts-/Grabsteinlisten, wie sie der
/// Aufrufer (UI-Schicht) vor dem Import aus den Repositories gelesen hat.
public struct LokalerBestand: Sendable {
    public let kategorien: [Kategorie]
    public let unterkategorien: [Unterkategorie]
    public let haendler: [Haendler]
    public let zahlungsquellen: [Zahlungsquelle]
    public let ausgaben: [Ausgabe]
    public let grabsteine: [Grabstein]

    public init(
        kategorien: [Kategorie],
        unterkategorien: [Unterkategorie],
        haendler: [Haendler],
        zahlungsquellen: [Zahlungsquelle],
        ausgaben: [Ausgabe],
        grabsteine: [Grabstein]
    ) {
        self.kategorien = kategorien
        self.unterkategorien = unterkategorien
        self.haendler = haendler
        self.zahlungsquellen = zahlungsquellen
        self.ausgaben = ausgaben
        self.grabsteine = grabsteine
    }
}

/// Je Konflikt-`id` getroffene Entscheidungen für den Modus „zusammenführen" (ADR-009 §4.6). Fünf
/// getrennte Wörterbücher statt eines gemeinsamen, weil UUIDs verschiedener Entitätstypen kollidieren
/// könnten – ein Konflikt bei einer `Kategorie` und ein unabhängiger Konflikt bei einer `Ausgabe`
/// dürfen nicht dieselbe Wörterbuch-Zeile teilen.
public struct KonfliktEntscheidungen: Sendable {
    public var kategorien: [UUID: KonfliktEntscheidung]
    public var unterkategorien: [UUID: KonfliktEntscheidung]
    public var haendler: [UUID: KonfliktEntscheidung]
    public var zahlungsquellen: [UUID: KonfliktEntscheidung]
    /// Geschlüsselt nach `Konflikt.lokal.id` (= `AusgabeFassung.id`).
    public var ausgaben: [UUID: KonfliktEntscheidung]

    public init(
        kategorien: [UUID: KonfliktEntscheidung] = [:],
        unterkategorien: [UUID: KonfliktEntscheidung] = [:],
        haendler: [UUID: KonfliktEntscheidung] = [:],
        zahlungsquellen: [UUID: KonfliktEntscheidung] = [:],
        ausgaben: [UUID: KonfliktEntscheidung] = [:]
    ) {
        self.kategorien = kategorien
        self.unterkategorien = unterkategorien
        self.haendler = haendler
        self.zahlungsquellen = zahlungsquellen
        self.ausgaben = ausgaben
    }
}

/// Domain-Service, der aus lokalem Bestand + `SicherungsDatei` die `ImportWirkungsUebersicht`
/// berechnet und – nach Übergabe aller Konfliktentscheidungen – den finalen
/// `ZusammenfuehrungsSchreibplan` baut (P6).
///
/// Erzwingt die feste Ablaufreihenfolge (Invariante 2/3): `init` prüft `formatVersion` vor jeder
/// anderen Verarbeitung (Invariante 10). `wirkungsUebersicht(modus:)` ist danach jederzeit erreichbar
/// und liefert nie einen Schreibplan. Ein Schreibplan ist ausschließlich über
/// `schreibplanFuerZusammenfuehren(entscheidungen:heute:)` erreichbar, und nur, wenn für **jeden**
/// zuvor berechneten Konflikt eine Entscheidung vorliegt und die anschließende
/// `ReferentielleValidierung` über dem finalen Bestand erfolgreich ist – beides vor jeder Sicherung
/// und jedem Schreibvorgang.
public struct ImportOrchestrierung: Sendable {
    public enum Modus: Equatable, Sendable {
        case vollstaendigWiederherstellen
        case zusammenfuehren
    }

    private let bestand: LokalerBestand
    private let datei: SicherungsDatei

    /// Prüft `formatVersion` (Invariante 10) und die ID-Eindeutigkeit der Datei (`EindeutigkeitsValidierung`,
    /// Opus-Review-Befund B-1) – beides vor jeder anderen Verarbeitung. Diese Prüfungen sind unabhängig
    /// von der (bereits beim JSON-Decode von `SicherungsDatei` erfolgten) Ablehnung: Sie gelten als
    /// eigenständige, domänenseitige Zusicherungen dieses Typs, unabhängig davon, wie die übergebene
    /// `SicherungsDatei` entstanden ist.
    public init(bestand: LokalerBestand, datei: SicherungsDatei) throws(ImportFehler) {
        guard datei.formatVersion <= SicherungsDatei.aktuelleFormatVersion else {
            throw ImportFehler.formatVersionUnbekannt(
                gefunden: datei.formatVersion,
                unterstuetzt: SicherungsDatei.aktuelleFormatVersion
            )
        }
        try EindeutigkeitsValidierung.pruefen(
            kategorien: datei.kategorien,
            unterkategorien: datei.unterkategorien,
            haendler: datei.haendler,
            zahlungsquellen: datei.zahlungsquellen,
            ausgaben: datei.ausgaben,
            ausgabenGrabsteine: datei.ausgabenGrabsteine
        )
        self.bestand = bestand
        self.datei = datei
    }

    // MARK: - Vollständig wiederherstellen

    /// Referentielle Prüfung des reinen Dateiinhalts (Modus „vollständig wiederherstellen",
    /// Invariante 11: „Prüfrahmen ist ausschließlich der Dateiinhalt selbst"). Läuft unmittelbar nach
    /// dem Einlesen der Datei, vor der Wirkungsübersicht und vor jeder Sicherung.
    public func pruefeDateiReferenziell() throws(ImportFehler) {
        try ReferentielleValidierung.pruefen(
            kategorien: datei.kategorien,
            unterkategorien: datei.unterkategorien,
            haendler: datei.haendler,
            zahlungsquellen: datei.zahlungsquellen,
            ausgaben: datei.ausgaben
        )
    }

    // MARK: - Wirkungsübersicht

    /// Berechnet die modusabhängige Wirkungsübersicht. Wirft nie – die Zählung selbst ist eine reine,
    /// nicht validierende Operation; `vollstaendig wiederherstellen` erzeugt laut Invariante 9
    /// **keine** Konfliktvorlage.
    public func wirkungsUebersicht(modus: Modus) -> ImportWirkungsUebersicht {
        switch modus {
        case .vollstaendigWiederherstellen:
            return .vollstaendigWiederherstellen(
                VollstaendigWiederherstellenUebersicht(
                    anzahlAktuellJeTyp: AnzahlJeTyp(
                        kategorien: bestand.kategorien.count,
                        unterkategorien: bestand.unterkategorien.count,
                        haendler: bestand.haendler.count,
                        zahlungsquellen: bestand.zahlungsquellen.count,
                        ausgaben: bestand.ausgaben.count,
                        ausgabenGrabsteine: bestand.grabsteine.count
                    ),
                    anzahlInDateiJeTyp: AnzahlJeTyp(
                        kategorien: datei.kategorien.count,
                        unterkategorien: datei.unterkategorien.count,
                        haendler: datei.haendler.count,
                        zahlungsquellen: datei.zahlungsquellen.count,
                        ausgaben: datei.ausgaben.count,
                        ausgabenGrabsteine: datei.ausgabenGrabsteine.count
                    ),
                    erstelltAmDerDatei: datei.erstelltAm,
                    formatVersionDerDatei: datei.formatVersion
                )
            )
        case .zusammenfuehren:
            let kategorienErgebnis = Zusammenfuehrung.zusammenfuehren(
                lokal: bestand.kategorien, eingehend: datei.kategorien)
            let unterkategorienErgebnis = Zusammenfuehrung.zusammenfuehren(
                lokal: bestand.unterkategorien,
                eingehend: datei.unterkategorien
            )
            let haendlerErgebnis = Zusammenfuehrung.zusammenfuehren(lokal: bestand.haendler, eingehend: datei.haendler)
            let zahlungsquellenErgebnis = Zusammenfuehrung.zusammenfuehren(
                lokal: bestand.zahlungsquellen,
                eingehend: datei.zahlungsquellen
            )
            let ausgabenErgebnis = Zusammenfuehrung.zusammenfuehren(
                lokal: lokaleAusgabeFassungen(),
                eingehend: eingehendeAusgabeFassungen()
            )
            return .zusammenfuehren(
                ZusammenfuehrenUebersicht(
                    kategorien: uebersicht(kategorienErgebnis),
                    unterkategorien: uebersicht(unterkategorienErgebnis),
                    haendler: uebersicht(haendlerErgebnis),
                    zahlungsquellen: uebersicht(zahlungsquellenErgebnis),
                    ausgaben: uebersicht(ausgabenErgebnis)
                )
            )
        }
    }

    private func uebersicht<F: Aenderungsfassung>(_ ergebnis: ZusammenfuehrungsErgebnis<F>) -> TypUebersicht<F> {
        TypUebersicht(
            neu: ergebnis.neu.count,
            aktualisiert: ergebnis.aktualisiert.count,
            unveraendert: ergebnis.unveraendert.count,
            konflikte: ergebnis.konflikte
        )
    }

    private func lokaleAusgabeFassungen() -> [AusgabeFassung] {
        bestand.ausgaben.map { .ausgabe($0) } + bestand.grabsteine.map { .grabstein($0) }
    }

    private func eingehendeAusgabeFassungen() -> [AusgabeFassung] {
        datei.ausgaben.map { .ausgabe($0) } + datei.ausgabenGrabsteine.map { .grabstein($0) }
    }

    // MARK: - Zusammenführen: Schreibplan

    /// Baut den finalen `ZusammenfuehrungsSchreibplan` (Modus „zusammenführen").
    ///
    /// - Throws: `ImportFehler.entscheidungenUnvollstaendig`, wenn nicht für jeden Konflikt eine
    ///   Entscheidung übergeben wurde, oder ein `ImportFehler` aus `ReferentielleValidierung`, geprüft
    ///   über den kompletten finalen Bestand (lokal vereinigt mit allen gewinnenden/neuen Fassungen,
    ///   Invariante 11) – **vor** jeder Sicherung und jedem Schreibvorgang.
    public func schreibplanFuerZusammenfuehren(
        entscheidungen: KonfliktEntscheidungen,
        heute: Kalendertag
    ) throws -> ZusammenfuehrungsSchreibplan {
        let kategorienErgebnis = Zusammenfuehrung.zusammenfuehren(
            lokal: bestand.kategorien, eingehend: datei.kategorien)
        let kategorienAufgeloest = try aufloesen(
            lokal: bestand.kategorien,
            ergebnis: kategorienErgebnis,
            entscheidungen: entscheidungen.kategorien
        ) { eingehend in try ImportKonfliktAnwendung.beideBehalten(kategorie: eingehend, heute: heute) }

        let unterkategorienErgebnis = Zusammenfuehrung.zusammenfuehren(
            lokal: bestand.unterkategorien,
            eingehend: datei.unterkategorien
        )
        let unterkategorienAufgeloest = try aufloesen(
            lokal: bestand.unterkategorien,
            ergebnis: unterkategorienErgebnis,
            entscheidungen: entscheidungen.unterkategorien
        ) { eingehend in try ImportKonfliktAnwendung.beideBehalten(unterkategorie: eingehend, heute: heute) }

        let haendlerErgebnis = Zusammenfuehrung.zusammenfuehren(lokal: bestand.haendler, eingehend: datei.haendler)
        let haendlerAufgeloest = try aufloesen(
            lokal: bestand.haendler,
            ergebnis: haendlerErgebnis,
            entscheidungen: entscheidungen.haendler
        ) { eingehend in try ImportKonfliktAnwendung.beideBehalten(haendler: eingehend, heute: heute) }

        let zahlungsquellenAufgeloest = try zahlungsquellenAufloesen(entscheidungen: entscheidungen, heute: heute)

        let lokaleAusgaben = lokaleAusgabeFassungen()
        let ausgabenErgebnis = Zusammenfuehrung.zusammenfuehren(
            lokal: lokaleAusgaben, eingehend: eingehendeAusgabeFassungen())
        let ausgabenAufgeloest = try aufloesen(
            lokal: lokaleAusgaben,
            ergebnis: ausgabenErgebnis,
            entscheidungen: entscheidungen.ausgaben
        ) { eingehend -> AusgabeFassung? in
            switch eingehend {
            case .ausgabe(let ausgabe):
                return .ausgabe(try ImportKonfliktAnwendung.beideBehalten(ausgabe: ausgabe, heute: heute))
            case .grabstein:
                // Ein bloßer Grabstein trägt keinen fachlichen Inhalt (kein Betrag, kein Datum) – es
                // gibt nichts, das als neue, eigenständige Ausgabe dupliziert werden könnte. „Beide
                // behalten" verhält sich für diesen Fall daher wie „lokale behalten": Die lokale
                // Fassung bleibt unangetastet, es entsteht kein bedeutungsloses Duplikat. Kein
                // Datenverlust, weil die lokale Seite bereits das einzige tatsächlich vorhandene
                // Fachdaten trägt (siehe Dokumentation `ImportKonfliktAnwendung`).
                return nil
            }
        }

        let finaleAusgaben: [Ausgabe] = ausgabenAufgeloest.alle.compactMap {
            if case .ausgabe(let ausgabe) = $0 { return ausgabe }
            return nil
        }

        try ReferentielleValidierung.pruefen(
            kategorien: kategorienAufgeloest.alle,
            unterkategorien: unterkategorienAufgeloest.alle,
            haendler: haendlerAufgeloest.alle,
            zahlungsquellen: zahlungsquellenAufgeloest.alle,
            ausgaben: finaleAusgaben
        )

        // `uniquingKeysWith:` statt `uniqueKeysWithValues:` (Opus-Review-Befund B-1) – siehe
        // `Zusammenfuehrung.zusammenfuehren(...)` für dieselbe Begründung.
        let lokaleAusgabeFassungenNachID = Dictionary(
            lokaleAusgaben.map { ($0.id, $0) },
            uniquingKeysWith: { erste, _ in erste }
        )
        var ausgabenUpserts: [Ausgabe] = []
        var ausgabenLoeschen: [UUID] = []
        var grabsteinUpserts: [Grabstein] = []
        var grabsteineLoeschen: [UUID] = []

        for fassung in ausgabenAufgeloest.zuSchreiben {
            switch fassung {
            case .ausgabe(let ausgabe):
                ausgabenUpserts.append(ausgabe)
                if case .grabstein = lokaleAusgabeFassungenNachID[ausgabe.metadaten.id] {
                    grabsteineLoeschen.append(ausgabe.metadaten.id)
                }
            case .grabstein(let grabstein):
                grabsteinUpserts.append(grabstein)
                if case .ausgabe = lokaleAusgabeFassungenNachID[grabstein.id] {
                    ausgabenLoeschen.append(grabstein.id)
                }
            }
        }

        // „Beide behalten"-Duplikate tragen laut Konstruktion stets eine brandneue UUID (nie zuvor
        // lokal vorhanden) – kein Lösch-Abgleich gegen `lokaleAusgabeFassungenNachID` nötig. Sie sind
        // ausschließlich `.ausgabe(...)` (siehe `AusgabeFassung.grabstein`-Fall oben).
        let ausgabenDuplikate: [Ausgabe] = ausgabenAufgeloest.duplikate.compactMap {
            if case .ausgabe(let ausgabe) = $0 { return ausgabe }
            return nil
        }

        return ZusammenfuehrungsSchreibplan(
            kategorien: kategorienAufgeloest.zuSchreiben,
            unterkategorien: unterkategorienAufgeloest.zuSchreiben,
            haendler: haendlerAufgeloest.zuSchreiben,
            zahlungsquellen: zahlungsquellenAufgeloest.zuSchreiben,
            ausgaben: ausgabenUpserts,
            kategorienDuplikate: kategorienAufgeloest.duplikate,
            unterkategorienDuplikate: unterkategorienAufgeloest.duplikate,
            haendlerDuplikate: haendlerAufgeloest.duplikate,
            zahlungsquellenDuplikate: zahlungsquellenAufgeloest.duplikate,
            ausgabenDuplikate: ausgabenDuplikate,
            ausgabenLoeschen: ausgabenLoeschen,
            grabsteine: grabsteinUpserts,
            grabsteineLoeschen: grabsteineLoeschen,
            hoechsteGesehenRevision: datei.hoechsteRevision()
        )
    }

    // MARK: - Standard-Zahlungsquelle (E-10)

    /// Was dieser Import mit den Standardmarkierungen tut – Grundlage der Wirkungsübersicht, damit
    /// eine verworfene Markierung nicht still geschieht (E-10).
    ///
    /// Wendet dieselben reinen Regeln auf denselben maßgeblichen Endbestand an, den der
    /// Schreibvorgang anschließend erzeugt:
    ///
    /// - „vollständig wiederherstellen": Der Endbestand **ist** der Dateiinhalt, weil dieser Modus den
    ///   lokalen Bestand 1:1 ersetzt.
    /// - „zusammenführen": Der Endbestand ist der aufgelöste Bestand aus lokalen, gewinnenden und neu
    ///   entstehenden Fassungen – genau die Menge, die nach dem Schreibvorgang in der Datenbank steht.
    ///
    /// - Throws: `ImportFehler.entscheidungenUnvollstaendig`, solange im Modus „zusammenführen" nicht
    ///   für jeden Zahlungsquellen-Konflikt eine Entscheidung vorliegt. Die Wirkung auf die
    ///   Standardquelle hängt von diesen Entscheidungen ab und lässt sich vorher nicht wahrheitsgemäß
    ///   angeben – eine Vorschau „auf Verdacht" wäre schlechter als keine.
    public func standardquellenWirkung(
        modus: Modus,
        entscheidungen: KonfliktEntscheidungen,
        heute: Kalendertag
    ) throws -> StandardquellenWirkung {
        let endbestand: [Zahlungsquelle]
        var verworfenDurchDuplikat: [Zahlungsquelle] = []
        switch modus {
        case .vollstaendigWiederherstellen:
            endbestand = datei.zahlungsquellen
        case .zusammenfuehren:
            endbestand = try zahlungsquellenAufloesen(entscheidungen: entscheidungen, heute: heute).alle
            let ergebnis = Zusammenfuehrung.zusammenfuehren(
                lokal: bestand.zahlungsquellen,
                eingehend: datei.zahlungsquellen
            )
            verworfenDurchDuplikat =
                ergebnis.konflikte
                .filter { entscheidungen.zahlungsquellen[$0.lokal.id] == .beideBehalten && $0.eingehend.istStandard }
                .map(\.eingehend)
                .sorted { $0.metadaten.id.uuidString < $1.metadaten.id.uuidString }
        }
        // `ermitteln(_:)` liefert auf dem noch nicht normalisierten Endbestand dasselbe Ergebnis wie
        // auf dem normalisierten: Beide wählen unter mehreren markierten aktiven Quellen denselben
        // Vorrang (E-10 Regel 4), und eine archivierte Markierung ignoriert `ermitteln(_:)` ohnehin.
        return StandardquellenWirkung(
            verworfenDurchNormalisierung: StandardZahlungsquelle.normalisieren(endbestand).markierungenLoeschen,
            verworfenDurchDuplikat: verworfenDurchDuplikat,
            wirksameStandardquelleDanach: StandardZahlungsquelle.ermitteln(endbestand)
        )
    }

    /// Der aufgelöste Zahlungsquellen-Endbestand – gemeinsam genutzt von `standardquellenWirkung(...)`
    /// und `schreibplanFuerZusammenfuehren(...)`, damit beide dieselbe Auflösungs**logik** verwenden
    /// statt zweier getrennter, auseinanderdriftender Kopien.
    ///
    /// **Geteilt ist die Funktion, nicht das Ergebnisobjekt.** Beide Aufrufer rufen sie je einmal
    /// eigenständig auf, und ein „beide behalten"-Duplikat entsteht dabei über
    /// `.neuAngelegt(heute:)` – also **je Aufruf mit einer neuen UUID**. Fachlich ist der Endbestand
    /// identisch (gleiche Anzahl, gleiche Namen, Duplikate stets unmarkiert), die Identität eines
    /// Duplikats ist es nicht. Für die Standardquellen-Regeln ist das folgenlos, weil ein Duplikat nie
    /// markiert ist und der Vorrang nach E-10 Regel 4 nur unter **markierten** Quellen entscheidet;
    /// die endgültigen Duplikat-IDs vergibt ohnehin erst der Schreibvorgang. Ein Fall bleibt sichtbar:
    /// Ist ein Duplikat nach dem Merge die einzige aktive Quelle, benennt die Vorschau es über
    /// Regel 2 als künftige Standardquelle – mit demselben Namen, aber einer anderen UUID als die
    /// später geschriebene Zeile (geprüft in
    /// `testDuplikatAlsKuenftigeStandardquelleTraegtInDerVorschauEineAndereIdentitaet`).
    private func zahlungsquellenAufloesen(
        entscheidungen: KonfliktEntscheidungen,
        heute: Kalendertag
    ) throws -> AufgeloesteZusammenfuehrung<Zahlungsquelle> {
        let ergebnis = Zusammenfuehrung.zusammenfuehren(
            lokal: bestand.zahlungsquellen,
            eingehend: datei.zahlungsquellen
        )
        return try aufloesen(
            lokal: bestand.zahlungsquellen,
            ergebnis: ergebnis,
            entscheidungen: entscheidungen.zahlungsquellen
        ) { eingehend in try ImportKonfliktAnwendung.beideBehalten(zahlungsquelle: eingehend, heute: heute) }
    }

    /// Ergebnis der Auflösung eines Merge-Vergleichs für einen Typ: `alle` ist der vollständige
    /// finale Bestand (für `ReferentielleValidierung`), `zuSchreiben` die zu schreibenden Fassungen
    /// mit **unveränderter** (fremder) Änderungskennung, `duplikate` die aus „beide behalten"
    /// entstandenen, neu lokal entstehenden Fassungen (Opus-Review-Befund B-4 – siehe
    /// `ZusammenfuehrungsSchreibplan`-Dokumentation, warum diese getrennt geführt werden müssen).
    private struct AufgeloesteZusammenfuehrung<F: Aenderungsfassung> {
        let alle: [F]
        let zuSchreiben: [F]
        let duplikate: [F]
    }

    /// Generischer Auflösungsschritt, gemeinsam für alle fünf Vergleichsläufe (vier Stammdatentypen +
    /// `AusgabeFassung`): wendet `entscheidungen` auf `ergebnis.konflikte` an und baut daraus sowohl
    /// den vollständigen finalen Bestand als auch die Liste der tatsächlich zu schreibenden Fassungen.
    ///
    /// - Parameter duplikat: Baut bei `.beideBehalten` die Kopie der eingehenden Fassung
    ///   (`ImportKonfliktAnwendung`). `nil`, wenn für diese eingehende Fassung kein sinnvolles
    ///   Duplikat existiert (siehe `AusgabeFassung.grabstein`-Fall oben) – dann bleibt nur die lokale
    ///   Fassung unangetastet.
    private func aufloesen<F: Aenderungsfassung>(
        lokal: [F],
        ergebnis: ZusammenfuehrungsErgebnis<F>,
        entscheidungen: [UUID: KonfliktEntscheidung],
        duplikat: (F) throws -> F?
    ) throws -> AufgeloesteZusammenfuehrung<F> {
        // `uniquingKeysWith:` statt `uniqueKeysWithValues:` (Opus-Review-Befund B-1) – siehe
        // `Zusammenfuehrung.zusammenfuehren(...)` für dieselbe Begründung.
        var nachID = Dictionary(lokal.map { ($0.id, $0) }, uniquingKeysWith: { erste, _ in erste })
        var zuSchreiben: [F] = ergebnis.aktualisiert + ergebnis.neu
        var duplikate: [F] = []
        for fassung in ergebnis.aktualisiert { nachID[fassung.id] = fassung }
        for fassung in ergebnis.neu { nachID[fassung.id] = fassung }

        for konflikt in ergebnis.konflikte {
            guard let entscheidung = entscheidungen[konflikt.lokal.id] else {
                throw ImportFehler.entscheidungenUnvollstaendig
            }
            switch entscheidung {
            case .lokaleBehalten:
                break
            case .eingehendeUebernehmen:
                nachID[konflikt.eingehend.id] = konflikt.eingehend
                zuSchreiben.append(konflikt.eingehend)
            case .beideBehalten:
                if let neueFassung = try duplikat(konflikt.eingehend) {
                    nachID[neueFassung.id] = neueFassung
                    duplikate.append(neueFassung)
                }
            }
        }
        return AufgeloesteZusammenfuehrung(alle: Array(nachID.values), zuSchreiben: zuSchreiben, duplikate: duplikate)
    }
}
