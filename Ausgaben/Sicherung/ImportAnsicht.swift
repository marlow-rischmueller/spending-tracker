import AusgabenDomain
import SwiftUI
import UniformTypeIdentifiers

/// Der JSON-Import-Ablauf in fester Reihenfolge (F-21, ADR-007 §4.6, ADR-009, Invariante 2/3):
///
/// Datei wählen und einlesen → Datei-Validierung (Formatversion, Struktur, fachliche Gültigkeit,
/// sofortige dateiinterne referentielle Vollständigkeit) → Modus wählen → Wirkungsübersicht anzeigen
/// → je Konflikt eine Entscheidung (nie vorbelegt) → finale Bestätigung → zwingende, angeheftete
/// Vorab-Sicherung → genau ein Schreibvorgang → Ergebnisanzeige.
///
/// Ein Abbruch vor der finalen Bestätigung verändert weder Datenbestand noch Sicherungsstände: Die
/// Vorab-Sicherung entsteht ausschließlich innerhalb von `importDurchfuehren()`, nach erfolgreicher
/// finaler Validierung.
struct ImportAnsicht: View {
    let repositories: AppRepositories
    let onAbschluss: () async -> Void

    @Environment(\.dismiss) private var dismiss
    private let uhr: any Uhr = SystemUhr()

    private enum Schritt {
        case dateiWaehlen
        case modusUndUebersicht
        case ergebnis
    }

    @State private var schritt: Schritt = .dateiWaehlen
    @State private var zeigtDateiImporter = false
    @State private var datei: SicherungsDatei?
    @State private var orchestrierung: ImportOrchestrierung?
    @State private var modus: ImportOrchestrierung.Modus = .zusammenfuehren
    @State private var uebersicht: ImportWirkungsUebersicht?
    @State private var entscheidungen = KonfliktEntscheidungen()
    @State private var fehlermeldung: String?
    @State private var wirdImportiert = false
    /// Das Ergebnis des Vier-Phasen-Ablaufs für die Logodateien (E-9 Phase 4). `nil`, solange kein
    /// Import gelaufen ist.
    @State private var logoBericht: HaendlerLogoImportAblauf.Bericht?
    /// Logos, die schon die Vorab-Sicherung nicht mitsichern konnte – sie fehlen damit auch auf dem
    /// Rückweg und werden deshalb getrennt ausgewiesen.
    @State private var vorabSicherungFehler: [LogoDateiFehler] = []
    /// Händlerbestand **vor** dem Import, ausschließlich zum Auflösen der Namen im Bericht über die
    /// Vorab-Sicherung.
    ///
    /// Bewusst der Vorbestand (Opus-Review-Befund B-7): Nach einer vollständigen Wiederherstellung
    /// existieren die betroffenen IDs im Nachbestand in der Regel nicht mehr, und der Bericht zeigte
    /// dann rohe UUIDs – ausgerechnet in dem Fall, in dem er zählt, weil er einen lückenhaften
    /// Rückweg benennt.
    @State private var haendlerVorImport: [Haendler] = []

    var body: some View {
        NavigationStack {
            Group {
                switch schritt {
                case .dateiWaehlen:
                    dateiWaehlenAnsicht
                case .modusUndUebersicht:
                    modusUndUebersichtAnsicht
                case .ergebnis:
                    ergebnisAnsicht
                }
            }
            .navigationTitle("import.titel")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("allgemein.abbrechen") { dismiss() }
                        .accessibilityIdentifier("import.abbrechen.schaltflaeche")
                }
            }
            .fileImporter(isPresented: $zeigtDateiImporter, allowedContentTypes: [.json]) { ergebnis in
                Task { await dateiAusgewaehlt(ergebnis) }
            }
            .alert(
                "fehler.stammdaten.titel",
                isPresented: Binding(
                    get: { fehlermeldung != nil },
                    set: { istPraesentiert in
                        if !istPraesentiert { fehlermeldung = nil }
                    }
                )
            ) {
                Button("allgemein.ok", role: .cancel) {}
            } message: {
                Text(fehlermeldung ?? "")
            }
        }
        .accessibilityIdentifier("import.ansicht")
    }

    // MARK: - Schritt 1: Datei wählen

    private var dateiWaehlenAnsicht: some View {
        VStack(spacing: 16) {
            Text("import.datei_waehlen.hinweis")
                .multilineTextAlignment(.center)
                .padding(.horizontal)
            Button("import.datei_waehlen") {
                dateiWaehlenGetappt()
            }
            .buttonStyle(.borderedProminent)
            .accessibilityIdentifier("import.datei_waehlen.schaltflaeche")
        }
        .padding()
    }

    /// UI-Tests setzen diese Launch-Umgebungsvariable (`AusgabenUITests`) mit dem Pfad einer
    /// vorbereiteten Testdatei, statt den nicht zuverlässig automatisierbaren System-Dateidialog
    /// (`UIDocumentPickerViewController`) zu bedienen – analog zu `UI_TESTS_IN_MEMORY_SPEICHER`
    /// (`AusgabenApp.initialisieren()`).
    private func dateiWaehlenGetappt() {
        if let testDateiPfad = ProcessInfo.processInfo.environment["UI_TESTS_IMPORT_DATEI_PFAD"] {
            Task { await dateiAusgewaehlt(.success(URL(fileURLWithPath: testDateiPfad))) }
        } else {
            zeigtDateiImporter = true
        }
    }

    private func dateiAusgewaehlt(_ ergebnis: Result<URL, any Error>) async {
        do {
            let url = try ergebnis.get()
            let zugriffErlaubt = url.startAccessingSecurityScopedResource()
            defer { if zugriffErlaubt { url.stopAccessingSecurityScopedResource() } }
            let rohdaten = try Data(contentsOf: url)

            // Formatversion zuerst und eigenständig prüfen (Invariante 10) – bevor überhaupt versucht
            // wird, die vollständige, potenziell strukturell abweichende Datei zu dekodieren.
            if let kopf = try? JSONDecoder().decode(FormatVersionKopf.self, from: rohdaten),
                kopf.formatVersion > SicherungsDatei.aktuelleFormatVersion
            {
                throw ImportFehler.formatVersionUnbekannt(
                    gefunden: kopf.formatVersion, unterstuetzt: SicherungsDatei.aktuelleFormatVersion
                )
            }

            let gelesendeDatei: SicherungsDatei
            do {
                gelesendeDatei = try JSONDecoder().decode(SicherungsDatei.self, from: rohdaten)
            } catch {
                throw ImportLeseFehler.dateiUngueltig
            }

            let bestand = try await aktuellerBestand()
            let neueOrchestrierung = try ImportOrchestrierung(bestand: bestand, datei: gelesendeDatei)

            // Sofortige dateiinterne referentielle Vollständigkeit (Invariante 11) – vor jeder
            // Moduswahl, vor jeder Wirkungsübersicht, vor jeder Sicherung.
            try neueOrchestrierung.pruefeDateiReferenziell()

            datei = gelesendeDatei
            orchestrierung = neueOrchestrierung
            entscheidungen = KonfliktEntscheidungen()
            uebersicht = neueOrchestrierung.wirkungsUebersicht(modus: modus)
            schritt = .modusUndUebersicht
        } catch {
            fehlermeldung = error.localizedDescription
        }
    }

    private func aktuellerBestand() async throws -> LokalerBestand {
        async let kategorien = repositories.kategorien.alle(einschliesslichArchivierter: true)
        async let haendler = repositories.haendler.alle(einschliesslichArchivierter: true)
        async let zahlungsquellen = repositories.zahlungsquellen.alle(einschliesslichArchivierter: true)
        async let ausgaben = repositories.ausgaben.suchen(AusgabenFilter(nurPapierkorb: false))
        async let papierkorb = repositories.ausgaben.suchen(AusgabenFilter(nurPapierkorb: true))
        async let grabsteine = repositories.grabsteine.alle()

        let geladeneKategorien = try await kategorien
        var unterkategorien: [Unterkategorie] = []
        for kategorie in geladeneKategorien {
            unterkategorien +=
                try await repositories.unterkategorien.fuerKategorie(
                    kategorie.metadaten.id, einschliesslichArchivierter: true
                )
        }

        return try await LokalerBestand(
            kategorien: geladeneKategorien,
            unterkategorien: unterkategorien,
            haendler: haendler,
            zahlungsquellen: zahlungsquellen,
            ausgaben: ausgaben + papierkorb,
            grabsteine: grabsteine
        )
    }

    // MARK: - Schritt 2: Modus wählen, Wirkungsübersicht, Konfliktentscheidungen

    private var modusUndUebersichtAnsicht: some View {
        Form {
            Section {
                Picker("import.modus", selection: $modus) {
                    Text("import.modus.zusammenfuehren").tag(ImportOrchestrierung.Modus.zusammenfuehren)
                    Text("import.modus.vollstaendig_wiederherstellen").tag(
                        ImportOrchestrierung.Modus.vollstaendigWiederherstellen)
                }
                .pickerStyle(.segmented)
                .accessibilityIdentifier("import.modus.auswahl")
                .onChange(of: modus) {
                    entscheidungen = KonfliktEntscheidungen()
                    uebersicht = orchestrierung?.wirkungsUebersicht(modus: modus)
                }
            }

            if modus == .vollstaendigWiederherstellen {
                Section("import.wirkungsuebersicht.titel") {
                    Text("import.vollstaendig_wiederherstellen.warnung")
                        .foregroundStyle(.red)
                    if case .vollstaendigWiederherstellen(let details) = uebersicht {
                        // Opus-Review-Befund B-3: Vor dem einzigen irreversiblen, den gesamten
                        // Bestand ersetzenden Vorgang des Pakets müssen „aktuell" (was verloren
                        // geht) und „in Datei" je Typ sichtbar sein, nicht nur die Ausgaben-Zeile.
                        vollstaendigWiederherstellenZeile("import.typ.kategorien", details, \.kategorien)
                        vollstaendigWiederherstellenZeile("import.typ.unterkategorien", details, \.unterkategorien)
                        vollstaendigWiederherstellenZeile("import.typ.haendler", details, \.haendler)
                        vollstaendigWiederherstellenZeile("import.typ.zahlungsquellen", details, \.zahlungsquellen)
                        vollstaendigWiederherstellenZeile("import.typ.ausgaben", details, \.ausgaben)
                        vollstaendigWiederherstellenZeile(
                            "import.typ.ausgaben_grabsteine", details, \.ausgabenGrabsteine
                        )
                        LabeledContent("import.uebersicht.erstellt_am", value: details.erstelltAmDerDatei.formatiertFuerAnzeige())
                        LabeledContent("import.uebersicht.formatversion", value: "\(details.formatVersionDerDatei)")
                    }
                }
                .accessibilityIdentifier("import.wirkungsuebersicht")
            } else if case .zusammenfuehren(let details) = uebersicht {
                Section("import.wirkungsuebersicht.titel") {
                    typZeile("import.typ.kategorien", details.kategorien)
                    typZeile("import.typ.unterkategorien", details.unterkategorien)
                    typZeile("import.typ.haendler", details.haendler)
                    typZeile("import.typ.zahlungsquellen", details.zahlungsquellen)
                    typZeile("import.typ.ausgaben", details.ausgaben)
                }
                .accessibilityIdentifier("import.wirkungsuebersicht")

                if details.anzahlKonflikteGesamt > 0 {
                    konfliktSektionen(details)
                }
            }

            standardquellenAbschnitt

            Section {
                Button("import.fortfahren") {
                    Task { await importDurchfuehren() }
                }
                .disabled(wirdImportiert || !alleKonflikteEntschieden)
                .accessibilityIdentifier("import.fortfahren.schaltflaeche")
            }
        }
    }

    /// Die Wirkung des Imports auf die Standard-Zahlungsquelle (E-10) – unmittelbar über „Fortfahren",
    /// also als letztes vor der finalen Bestätigung. Erscheint nur, wenn tatsächlich eine Markierung
    /// verworfen wird; im Regelfall bleibt der Ablauf unverändert.
    @ViewBuilder
    private var standardquellenAbschnitt: some View {
        if let wirkung = standardquellenWirkung, !wirkung.ohneVerworfeneMarkierung {
            Section("import.standardquelle.titel") {
                ForEach(wirkung.verworfenDurchNormalisierung, id: \.metadaten.id) { quelle in
                    LabeledContent("import.standardquelle.verworfen", value: quelle.name)
                }
                ForEach(wirkung.verworfenDurchDuplikat, id: \.metadaten.id) { quelle in
                    LabeledContent("import.standardquelle.verworfen_duplikat", value: quelle.name)
                }
                LabeledContent(
                    "import.standardquelle.danach",
                    value: wirkung.wirksameStandardquelleDanach?.name
                        ?? String(localized: "import.standardquelle.keine")
                )
            }
            .accessibilityIdentifier("import.standardquelle")
        }
    }

    /// Berechnet als abgeleiteter Wert statt als `@State`: Die Wirkung hängt von Modus **und** allen
    /// Konfliktentscheidungen ab, die sich bis zuletzt ändern können. Ein zwischengespeicherter Wert
    /// müsste an jeder dieser Stellen nachgezogen werden und könnte veralten – genau das darf hier
    /// nicht passieren, weil die Anzeige die tatsächliche Wirkung des folgenden Schreibvorgangs
    /// zusichert. Der Vergleich betrifft nur die Zahlungsquellen-Listen und ist entsprechend klein.
    ///
    /// `nil`, solange nicht jeder Konflikt entschieden ist: Vorher lässt sich die Wirkung nicht
    /// wahrheitsgemäß angeben, und „Fortfahren" ist ohnehin gesperrt.
    private var standardquellenWirkung: StandardquellenWirkung? {
        guard let orchestrierung, alleKonflikteEntschieden else { return nil }
        do {
            return try orchestrierung.standardquellenWirkung(
                modus: modus,
                entscheidungen: entscheidungen,
                heute: uhr.heute()
            )
        } catch ImportFehler.entscheidungenUnvollstaendig {
            // Erwarteter Fall, solange nicht jeder Konflikt entschieden ist. `alleKonflikteEntschieden`
            // oben deckt das bereits ab; dieser Zweig ist die Absicherung dagegen, dass beide
            // Bedingungen einmal auseinanderlaufen.
            return nil
        } catch {
            // Jeder andere Fehler (etwa eine fachlich ungültige eingehende Fassung beim Bau eines
            // „beide behalten"-Duplikats) bleibt hier bewusst stumm: Eine berechnete Eigenschaft kann
            // während des Render-Durchlaufs keine Meldung einblenden, ohne Zustand zu ändern. Er geht
            // nicht verloren – `importDurchfuehren()` löst denselben Fehler beim Fortfahren erneut aus
            // und zeigt ihn dort über die reguläre Fehlermeldung an, **bevor** irgendetwas geschrieben
            // wird.
            return nil
        }
    }

    private func typZeile<F: Aenderungsfassung>(_ titel: LocalizedStringKey, _ uebersicht: TypUebersicht<F>) -> some View {
        LabeledContent {
            Text("\(uebersicht.neu) / \(uebersicht.aktualisiert) / \(uebersicht.unveraendert) / \(uebersicht.konflikte.count)")
        } label: {
            Text(titel)
        }
    }

    private func vollstaendigWiederherstellenZeile(
        _ titel: LocalizedStringKey,
        _ details: VollstaendigWiederherstellenUebersicht,
        _ pfad: KeyPath<AnzahlJeTyp, Int>
    ) -> some View {
        LabeledContent {
            Text(
                "\(details.anzahlAktuellJeTyp[keyPath: pfad]) → \(details.anzahlInDateiJeTyp[keyPath: pfad])"
            )
        } label: {
            Text(titel)
        }
    }

    private var alleKonflikteEntschieden: Bool {
        guard case .zusammenfuehren(let details) = uebersicht else { return true }
        let entschiedeneKategorien = details.kategorien.konflikte.allSatisfy { entscheidungen.kategorien[$0.lokal.id] != nil }
        let entschiedeneUnterkategorien = details.unterkategorien.konflikte.allSatisfy {
            entscheidungen.unterkategorien[$0.lokal.id] != nil
        }
        let entschiedeneHaendler = details.haendler.konflikte.allSatisfy { entscheidungen.haendler[$0.lokal.id] != nil }
        let entschiedeneZahlungsquellen = details.zahlungsquellen.konflikte.allSatisfy {
            entscheidungen.zahlungsquellen[$0.lokal.id] != nil
        }
        let entschiedeneAusgaben = details.ausgaben.konflikte.allSatisfy { entscheidungen.ausgaben[$0.lokal.id] != nil }
        return entschiedeneKategorien && entschiedeneUnterkategorien && entschiedeneHaendler && entschiedeneZahlungsquellen
            && entschiedeneAusgaben
    }

    @ViewBuilder
    private func konfliktSektionen(_ details: ZusammenfuehrenUebersicht) -> some View {
        konfliktSektion("import.typ.kategorien", details.kategorien.konflikte, entscheidungen: $entscheidungen.kategorien) {
            beschreibung($0)
        }
        konfliktSektion(
            "import.typ.unterkategorien", details.unterkategorien.konflikte, entscheidungen: $entscheidungen.unterkategorien
        ) { beschreibung($0) }
        konfliktSektion("import.typ.haendler", details.haendler.konflikte, entscheidungen: $entscheidungen.haendler) {
            beschreibung($0)
        }
        konfliktSektion(
            "import.typ.zahlungsquellen", details.zahlungsquellen.konflikte, entscheidungen: $entscheidungen.zahlungsquellen
        ) { beschreibung($0) }
        konfliktSektion("import.typ.ausgaben", details.ausgaben.konflikte, entscheidungen: $entscheidungen.ausgaben) {
            beschreibung($0)
        }
    }

    private func konfliktSektion<F: Aenderungsfassung>(
        _ titel: LocalizedStringKey,
        _ konflikte: [Konflikt<F>],
        entscheidungen: Binding<[UUID: KonfliktEntscheidung]>,
        beschreibung: @escaping (F) -> String
    ) -> some View {
        Group {
            if !konflikte.isEmpty {
                Section {
                    ForEach(Array(konflikte.enumerated()), id: \.offset) { _, konflikt in
                        VStack(alignment: .leading, spacing: 8) {
                            HStack {
                                Text("import.konflikt.lokal")
                                Text(beschreibung(konflikt.lokal))
                            }
                            HStack {
                                Text("import.konflikt.eingehend")
                                Text(beschreibung(konflikt.eingehend))
                            }
                            Picker(
                                "import.konflikt.entscheidung",
                                selection: Binding(
                                    get: { entscheidungen.wrappedValue[konflikt.lokal.id] },
                                    set: { entscheidungen.wrappedValue[konflikt.lokal.id] = $0 }
                                )
                            ) {
                                Text("import.konflikt.keine_auswahl").tag(KonfliktEntscheidung?.none)
                                Text("import.konflikt.lokale_behalten").tag(KonfliktEntscheidung?.some(.lokaleBehalten))
                                Text("import.konflikt.eingehende_uebernehmen").tag(
                                    KonfliktEntscheidung?.some(.eingehendeUebernehmen))
                                Text("import.konflikt.beide_behalten").tag(KonfliktEntscheidung?.some(.beideBehalten))
                            }
                            .pickerStyle(.menu)
                            .accessibilityIdentifier("import.konflikt.entscheidung")
                        }
                    }
                    HStack {
                        Button("import.konflikt.alle_lokale_behalten") {
                            fuerAlle(konflikte, entscheidungen: entscheidungen, wert: .lokaleBehalten)
                        }
                        .accessibilityIdentifier("import.konflikt.alle_lokale_behalten.schaltflaeche")
                        Button("import.konflikt.alle_eingehende_uebernehmen") {
                            fuerAlle(konflikte, entscheidungen: entscheidungen, wert: .eingehendeUebernehmen)
                        }
                        .accessibilityIdentifier("import.konflikt.alle_eingehende_uebernehmen.schaltflaeche")
                    }
                } header: {
                    Text(titel)
                }
            }
        }
    }

    private func fuerAlle<F: Aenderungsfassung>(
        _ konflikte: [Konflikt<F>],
        entscheidungen: Binding<[UUID: KonfliktEntscheidung]>,
        wert: KonfliktEntscheidung
    ) {
        for konflikt in konflikte {
            entscheidungen.wrappedValue[konflikt.lokal.id] = wert
        }
    }

    private func beschreibung(_ kategorie: Kategorie) -> String { kategorie.name }
    private func beschreibung(_ unterkategorie: Unterkategorie) -> String { unterkategorie.name }
    private func beschreibung(_ haendler: Haendler) -> String { haendler.anzeigename }
    private func beschreibung(_ zahlungsquelle: Zahlungsquelle) -> String { zahlungsquelle.name }
    private func beschreibung(_ fassung: AusgabeFassung) -> String {
        switch fassung {
        case .ausgabe(let ausgabe):
            return "\(ausgabe.betrag.formatiert()) – \(ausgabe.datum.formatiertFuerAnzeige())"
        case .grabstein:
            return String(localized: "import.konflikt.grabstein")
        }
    }

    // MARK: - Finale Bestätigung, Vorab-Sicherung, Schreibvorgang

    /// Reihenfolge verbindlich (Invariante 2/3): Schreibplan (inkl. finaler `ReferentielleValidierung`
    /// bei „zusammenführen") → Vorab-Sicherung (angeheftet) → genau ein Schreibvorgang. Schlägt
    /// irgendein Schritt fehl, werden die nachfolgenden Schritte nicht ausgeführt.
    ///
    /// **Seit Formatversion 2 legt sich der Vier-Phasen-Ablauf für die Logodateien (E-9) um genau
    /// diesen Schreibvorgang.** Der Datenbankimport bleibt dabei unverändert: Er ist weiterhin genau
    /// ein `sichernMitRollback()` und wird `HaendlerLogoImportAblauf` als Closure übergeben, damit die
    /// Reihenfolge „Dateien bereitstellen → Datenbank → Dateien übernehmen → abgleichen" strukturell
    /// gilt und nicht nur durch die Anordnung hier. Ein Abbruch vor dem Commit lässt Datenbank,
    /// Live-Dateien und Deskriptoren unverändert; ein Dateifehler nach dem Commit rollt den
    /// Finanzbestand nicht zurück, sondern erscheint im Bericht.
    private func importDurchfuehren() async {
        guard let orchestrierung, let datei else { return }
        wirdImportiert = true
        defer { wirdImportiert = false }
        do {
            let heute = uhr.heute()
            let schreibplan: ZusammenfuehrungsSchreibplan?
            if modus == .zusammenfuehren {
                schreibplan = try orchestrierung.schreibplanFuerZusammenfuehren(entscheidungen: entscheidungen, heute: heute)
            } else {
                schreibplan = nil
            }

            let sicherungVorImport = try await ExportErzeugung().erzeugen(
                kategorieRepository: repositories.kategorien,
                unterkategorieRepository: repositories.unterkategorien,
                haendlerRepository: repositories.haendler,
                zahlungsquelleRepository: repositories.zahlungsquellen,
                ausgabeRepository: repositories.ausgaben,
                grabsteinRepository: repositories.grabsteine,
                installationszustandSpeicher: repositories.installationszustand,
                haendlerLogoSpeicher: repositories.haendlerLogos,
                appVersion: Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0",
                heute: heute
            )
            let sicherungsDaten = try JSONEncoder().encode(sicherungVorImport.datei)
            _ = try await repositories.sicherungsVerwaltung.anlegen(
                daten: sicherungsDaten,
                grund: .vorImport,
                formatVersion: sicherungVorImport.datei.formatVersion,
                heute: heute
            )
            // Konnte die Vorab-Sicherung ein Logo nicht mitsichern, fehlt es auch auf dem Rückweg –
            // das gehört in den Bericht, nicht in ein Protokoll.
            vorabSicherungFehler = sicherungVorImport.logoFehler
            haendlerVorImport = sicherungVorImport.datei.haendler

            let logoBericht = try await HaendlerLogoImportAblauf().ausfuehren(
                modus: modus == .zusammenfuehren ? .zusammenfuehren : .vollstaendigWiederherstellen,
                logos: datei.haendlerLogos,
                bekannteHaendlerIDs: Set(datei.haendler.map(\.metadaten.id)),
                logoSpeicher: repositories.haendlerLogos,
                datenbankSchreiben: {
                    if let schreibplan {
                        try await repositories.importSchreiber.zusammenfuehrenSchreiben(schreibplan, heute: heute)
                    } else {
                        try await repositories.importSchreiber.vollstaendigWiederherstellen(datei, heute: heute)
                    }
                },
                endbestandHaendler: {
                    try await repositories.haendler.alle(einschliesslichArchivierter: true)
                }
            )

            // Der Endbestand kommt aus dem Ablauf selbst – ein zweiter Lesevorgang hier könnte nach
            // dem bereits erfolgten, nicht mehr rücknehmbaren Commit scheitern und den Import
            // fälschlich als gescheitert darstellen (Opus-Review-Befund B-2).
            self.logoBericht = logoBericht
            schritt = .ergebnis
            await onAbschluss()
        } catch {
            fehlermeldung = error.localizedDescription
        }
    }

    // MARK: - Schritt 3: Ergebnis

    /// Der Datenbestand ist an dieser Stelle **immer** vollständig importiert – die Anzeige
    /// unterscheidet nur, ob auch jede Logodatei angekommen ist (E-9 Phase 4). Ein Logo-Teilfehler
    /// wird als eigener, benannter Zustand gezeigt, nicht als gescheiterter Import: Er ist durch einen
    /// erneuten Import derselben Sicherung vollständig behebbar (I-10).
    @ViewBuilder
    private var ergebnisAnsicht: some View {
        if let logoBericht, berichtIstZuZeigen(logoBericht) {
            List {
                Section {
                    Label("import.ergebnis.erfolg", systemImage: "checkmark.circle.fill")
                        .foregroundStyle(.green)
                } footer: {
                    Text("import.ergebnis.logos.reparaturhinweis")
                }
                if logoBericht.abgleichNichtMoeglich {
                    Section {
                        Text("import.ergebnis.logos.abgleich_nicht_moeglich")
                            .accessibilityIdentifier("import.ergebnis.logos.abgleich_nicht_moeglich")
                    }
                }
                if logoBericht.zurueckstellenFehlgeschlagen {
                    Section {
                        Text("import.ergebnis.logos.zurueckstellen_fehlgeschlagen")
                            .accessibilityIdentifier("import.ergebnis.logos.zurueckstellen_fehlgeschlagen")
                    }
                }
                LogoFehlerBericht(
                    titel: "import.ergebnis.logos.nicht_wiederhergestellt",
                    fehler: logoBericht.alleFehler,
                    haendler: logoBericht.beteiligteHaendler
                )
                LogoFehlerBericht(
                    titel: "import.ergebnis.logos.vorab_sicherung",
                    fehler: vorabSicherungFehler,
                    haendler: haendlerVorImport
                )
                if logoBericht.rueckstellbestandErhalten {
                    Section {
                        Text("import.ergebnis.logos.vorheriger_bestand")
                            .accessibilityIdentifier("import.ergebnis.logos.vorheriger_bestand")
                    }
                }
                Section {
                    Button("allgemein.ok") { dismiss() }
                        .accessibilityIdentifier("import.ergebnis.ok.schaltflaeche")
                }
            }
            .accessibilityIdentifier("import.ergebnis")
        } else {
            erfolgsAnsicht
        }
    }

    /// Der ausführliche Bericht erscheint auch dann, wenn ein zurückgestellter Bestand liegen blieb,
    /// obwohl sonst alles gelang (Opus-Review-Befund B-11): Ein fehlgeschlagenes Aufräumen von
    /// `Haendlerlogos.vorherig/` legt sonst still die Verwaisten-Bereinigung lahm.
    private func berichtIstZuZeigen(_ bericht: HaendlerLogoImportAblauf.Bericht) -> Bool {
        !bericht.istVollstaendig || !vorabSicherungFehler.isEmpty || bericht.rueckstellbestandErhalten
    }

    private var erfolgsAnsicht: some View {
        VStack(spacing: 16) {
            Image(systemName: "checkmark.circle.fill")
                .font(.largeTitle)
                .foregroundStyle(.green)
            Text("import.ergebnis.erfolg")
            Button("allgemein.ok") { dismiss() }
                .buttonStyle(.borderedProminent)
                .accessibilityIdentifier("import.ergebnis.ok.schaltflaeche")
        }
        .padding()
        // `.accessibilityElement(children: .contain)` verhindert, dass SwiftUI diesen Container wegen
        // des einzigen enthaltenen `Button` automatisch zu einem einzelnen Accessibility-Element mit
        // dessen Rolle/Label verschmilzt (bereits dokumentierter Fallstrick, siehe
        // `docs/architecture/projektstruktur.md`, „Bekannte Einschränkungen"; hier per UI-Test
        // gefunden, Opus-Review-Befund B-2, gezielte Nachprüfung des P6-Reviews) – sonst wäre
        // „import.ergebnis.ok.schaltflaeche" für XCUITest nicht mehr einzeln auffindbar.
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("import.ergebnis")
    }
}

/// Minimaler Kopf für die eigenständige Formatversions-Vorabprüfung (Invariante 10) – toleriert eine
/// strukturell abweichende künftige Datei, solange das Feld `formatVersion` selbst lesbar ist.
private struct FormatVersionKopf: Decodable {
    let formatVersion: Int
}

enum ImportLeseFehler: Error, Equatable {
    case dateiUngueltig
}

extension ImportLeseFehler: LocalizedError {
    var errorDescription: String? {
        switch self {
        case .dateiUngueltig:
            return
                "Die Datei konnte nicht gelesen werden. Sie ist möglicherweise beschädigt oder keine gültige Sicherungsdatei. Der Import wurde nicht durchgeführt."
        }
    }
}
