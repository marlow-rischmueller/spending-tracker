//
//  AusgabenApp.swift
//  Ausgaben
//
//  Created by Marlow Rischmüller on 13.08.26.
//

import AusgabenDomain
import AusgabenPersistenz
import Foundation
import SwiftUI

@main
struct AusgabenApp: App {
    @State private var repositories: AppRepositories?
    @State private var initialisierungsFehler: String?
    /// Synchron vor der ersten `await`-Stelle in `initialisieren()` geprüft/gesetzt und per `defer`
    /// zurückgesetzt – schließt die Lücke, dass ein zweiter Aufruf (Doppeltipp auf „Erneut versuchen“)
    /// während einer laufenden Unterbrechung des ersten Aufrufs eintreten könnte. Siehe Dokumentation
    /// von `initialisieren()`.
    @State private var initialisierungLaeuft = false
    /// Nur für den UI-Test des Fehler-/Retry-Pfads (`UI_TESTS_ERSTVERSUCH_EINRICHTUNG_SCHLAEGT_FEHL`):
    /// verhindert, dass ein erfolgreicher Retry denselben Testfehler ein zweites Mal auslöst. Als
    /// `@State` überlebt der Wert den erneuten `initialisieren()`-Aufruf innerhalb derselben
    /// App-Sitzung; ohne produktive Wirkung, siehe `wirfUITestFehlerFallsAngefordert(...)`.
    @State private var uiTestEinrichtungsfehlerBereitsAusgeloest = false
    /// Seit P7: hält die app-weit geteilte `WiederholungsErzeugungsLauf`-Instanz (Entscheidung 8/10
    /// der P7-Akzeptanzmatrix) und leitet die automatischen Auslöser aus ADR-005 §4.5 weiter.
    @State private var wiederholungsAusloeser: WiederholungsErzeugungsAusloeser?
    /// Ergebnis des P4-Abgleichs beim Start (Matrix Abschnitt 6, B-13). Wird im Hintergrund gefüllt
    /// und von `SicherungenAnsicht` angezeigt.
    @State private var logoStartbefund = LogoStartbefund()
    @Environment(\.scenePhase) private var scenePhase

    private let uhr: any Uhr = SystemUhr()

    var body: some Scene {
        WindowGroup {
            Group {
                if let repositories {
                    WurzelAnsicht()
                } else if let initialisierungsFehler {
                    // Der Identifier sitzt bewusst auf dem Beschreibungstext, nicht auf dem
                    // `ContentUnavailableView`-Container selbst: Ein Identifier direkt auf dem
                    // Container würde dessen Kinder – hier die Retry-Schaltfläche in `actions:` –
                    // zu einem kombinierten Element zusammenfassen und dadurch für
                    // `app.buttons[...]` unerreichbar machen (dasselbe Muster wie bei einem
                    // `VStack`, siehe `AusgabenUITests.swift`).
                    ContentUnavailableView {
                        Label("fehler.datenbank.titel", systemImage: "exclamationmark.triangle")
                    } description: {
                        Text(initialisierungsFehler)
                            .accessibilityIdentifier("initialisierung.fehler")
                    } actions: {
                        Button("initialisierung.erneut_versuchen") {
                            Task { await initialisieren() }
                        }
                        .accessibilityIdentifier("initialisierung.erneut_versuchen")
                    }
                    .disabled(initialisierungLaeuft)
                    .overlay {
                        if initialisierungLaeuft {
                            ProgressView()
                        }
                    }
                } else {
                    ProgressView()
                }
            }
            .environment(\.appRepositories, repositories)
            .environment(\.logoStartbefund, logoStartbefund)
            .task {
                await initialisieren()
            }
            .onChange(of: scenePhase) { _, neuePhase in
                guard neuePhase == .active else { return }
                Task { await wiederholungsAusloeser?.beiVordergrund() }
            }
            .onReceive(NotificationCenter.default.publisher(for: .NSCalendarDayChanged)) { _ in
                Task { await wiederholungsAusloeser?.beiDatumswechsel() }
            }
        }
    }

    /// Öffnet den produktiven `ModelContainer`, legt automatisch die Standardkategorien und die
    /// Zahlungsquelle „Bar“ an (F-01, P9.1 Schritt 5 – der überspringbare Einrichtungsbildschirm
    /// entfällt) und macht danach die Wurzelansicht sichtbar.
    ///
    /// **Zwei Phasen, strikt getrennt.** Phase 1 (alles bis einschließlich
    /// `wirfUITestFehlerFallsAngefordert(...)` unten) baut jeden Wert rein lokal auf und kann an
    /// jeder Stelle fehlschlagen, ohne dass etwas veröffentlicht oder gestartet wurde. Phase 2 (die
    /// letzten fünf Zeilen des `do`-Blocks) weist nur noch bereits fertige lokale Werte
    /// `@State`-Eigenschaften zu und startet die beiden Hintergrund-`Task`s – keine dieser Zeilen kann
    /// selbst werfen, sie laufen deshalb ohne dazwischenliegendes `await` durch. Ein Fehler in Phase 1
    /// springt in den `catch`-Block, **bevor** Phase 2 beginnt: kein `wiederholungsAusloeser`, kein
    /// `repositories`, kein Hintergrund-`Task` – ein fehlgeschlagener Versuch hinterlässt damit
    /// strukturell keine weiterlaufenden alten Auslöser, weil es nie welche gab.
    ///
    /// **`initialisierungLaeuft` schließt eine andere Lücke.** Der MainActor führt den synchronen
    /// Code eines Aufrufs ununterbrochen bis zu dessen erster `await`-Stelle aus – ein zweiter
    /// `initialisieren()`-Aufruf kann also nicht *vor* dem ersten Suspension Point des ersten Aufrufs
    /// einsteigen. Er kann aber sehr wohl *während* einer laufenden Unterbrechung dieses ersten
    /// Aufrufs eintreten, z. B. wenn währenddessen ein zweites Mal auf „Erneut versuchen“ getippt
    /// wird (Phase 1 enthält mehrere `await`-Stellen ab der Ersteinrichtung; Container/Store öffnen
    /// selbst ist synchron und nicht die erste Unterbrechung).
    /// Ohne eine zusätzliche Sperre könnten dann zwei vollständige Phase-1-Durchläufe parallel bis
    /// Phase 2 kommen und zwei `beiStart()`- sowie zwei `PapierkorbBereinigung()`-Hintergrundläufe
    /// auslösen. Prüfung und Setzen von `initialisierungLaeuft` laufen deshalb synchron als Teil der
    /// bestehenden Guard-Zeile, **vor** der ersten `await`-Stelle – ein währenddessen eintreffender
    /// zweiter Aufruf findet `initialisierungLaeuft == true` bereits vor und kehrt sofort zurück. Die
    /// Retry-Schaltfläche ist zusätzlich UI-seitig deaktiviert, solange ein Versuch läuft – ein
    /// zweiter Tipp ist dadurch gar nicht erst möglich, nicht nur durch die Sperre im Hintergrund
    /// abgefangen.
    private func initialisieren() async {
        guard repositories == nil, !initialisierungLaeuft else { return }
        initialisierungLaeuft = true
        defer { initialisierungLaeuft = false }
        do {
            // UI-Tests setzen diese Launch-Umgebungsvariable (`AusgabenUITests`), damit jeder Testlauf
            // mit einem leeren, isolierten Bestand startet – unabhängig davon, was auf dem realen
            // Simulator-Gerät aus einem früheren Lauf noch gespeichert ist. Dieselbe Isolation gilt für
            // die Sicherungsstände (P6): ein eigenes, temporäres Verzeichnis statt
            // `Application Support/Sicherungen/`.
            let verwendetTestSpeicher = ProcessInfo.processInfo.environment["UI_TESTS_IN_MEMORY_SPEICHER"] == "1"
            let container =
                try
                (verwendetTestSpeicher
                ? AusgabenModelContainer.erzeugeInMemory() : AusgabenModelContainer.erzeugeProduktiv())
            let speicher = SwiftDataSpeicher(container: container)

            // Automatische Ersteinrichtung (F-01, P9.1 Schritt 5): legt bei leerem Kategorienbestand
            // die Standardkategorien und „Bar“ (als Standardquelle markiert) atomar an; bei bereits
            // vorhandenem Bestand ein garantiertes No-op (I-11) – unschädlich bei jedem App-Start und
            // jedem Retry (E-11, T-19, T-25).
            try await StammdatenEinrichtung(abschluss: speicher).abschliessen(
                zahlungsquellen: [StammdatenEinrichtung.ZahlungsquelleEingabe(name: "Bar", istStandard: true)],
                heute: uhr.heute()
            )

            if verwendetTestSpeicher {
                try await seedeWiederholungsTestserieFallsAngefordert(speicher: speicher, heute: uhr.heute())
                try await seedeLogoLueckeFallsAngefordert(speicher: speicher, heute: uhr.heute())
            }

            // Eine einzige, app-weite `WiederholungsErzeugungsLauf`-Instanz (Entscheidung 8/10 der
            // P7-Akzeptanzmatrix), injiziert sowohl in den Auslöser unten als auch in
            // `WiederholungsRegelverwaltung` – zwei unabhängig konstruierte Instanzen hätten je ihr
            // eigenes `laufenderTask` und würden zwei gleichzeitige vollständige Läufe nicht
            // verhindern. Reine, nicht werfende Initialisierer – noch keine Zustandszuweisung.
            let wiederholungsErzeugungsLauf = WiederholungsErzeugungsLauf(erzeugung: speicher)
            let wiederholungsRegelverwaltung = WiederholungsRegelverwaltung(
                anlage: speicher,
                aenderung: speicher,
                lauf: wiederholungsErzeugungsLauf
            )
            let ausloeser = WiederholungsErzeugungsAusloeser(lauf: wiederholungsErzeugungsLauf, uhr: uhr)

            let sicherungsVerzeichnis =
                verwendetTestSpeicher
                ? FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
                : try sicherungsVerzeichnisProduktiv()
            let sicherungsVerwaltung = try DateibasierteSicherungsVerwaltung(verzeichnis: sicherungsVerzeichnis)
            // Logodateien liegen wie die Sicherungsstände außerhalb der Datenbank (E-3, ADR-007
            // §4.3) und teilen deren Isolation im UI-Test: ein eigenes temporäres Basisverzeichnis
            // statt `Application Support/`.
            let logoBasisverzeichnis =
                verwendetTestSpeicher
                ? sicherungsVerzeichnis.appendingPathComponent("Logos")
                : try anwendungsUnterstuetzungsVerzeichnis()
            let haendlerLogos = try DateibasierterHaendlerLogoSpeicher(basisverzeichnis: logoBasisverzeichnis)
            let neueRepositories = AppRepositories(
                kategorien: speicher,
                unterkategorien: speicher,
                zahlungsquellen: speicher,
                ausgaben: speicher,
                haendler: speicher,
                ausgabeErfassung: speicher,
                grabsteine: speicher,
                installationszustand: speicher,
                importSchreiber: speicher,
                sicherungsVerwaltung: sicherungsVerwaltung,
                haendlerLogos: haendlerLogos,
                wiederholungsSerien: speicher,
                wiederholungsRegelVersionen: speicher,
                wiederholungsVorkommnisse: speicher,
                wiederholungspausen: speicher,
                wiederholungsRegelverwaltung: wiederholungsRegelverwaltung,
                wiederholungsAusnahmeBearbeitung: speicher
            )

            // Letzte fehlschlagfähige Stelle in Phase 1 – siehe Typdokumentation dieser Methode.
            try wirfUITestFehlerFallsAngefordert(verwendetTestSpeicher: verwendetTestSpeicher)

            // Phase 2 – ab hier ausschließlich Veröffentlichung und Hintergrundstarts, nichts davon
            // kann mehr werfen oder muss auf ein `await` warten, bevor die nächste Zeile läuft.
            initialisierungsFehler = nil
            wiederholungsAusloeser = ausloeser
            repositories = neueRepositories
            // App-Start-Auslöser (ADR-005 §4.5) – läuft losgelöst im Hintergrund, analog
            // `PapierkorbBereinigung` unten: Ein automatischer Auslöser darf laut Matrix §3.3 nie den
            // App-Start oder eine Bedienung blockieren (Opus-Review-Befund B-3). Ein Fehlschlag wird
            // von `WiederholungsErzeugungsAusloeser` selbst geloggt und blockiert nichts; der nächste
            // Auslöser holt eine unterbliebene Erzeugung idempotent nach.
            Task {
                await ausloeser.beiStart()
            }
            // Automatische 30-Tage-Papierkorb-Bereinigung beim App-Start (F-10, K5, P6). Best-Effort im
            // Hintergrund: Ein Fehlschlag hier darf den App-Start nicht blockieren – der nächste Start
            // holt fällige Einträge unverändert nach (Invariante 13, `PapierkorbBereinigung`).
            Task {
                try? await PapierkorbBereinigung().bereinigen(ausgabeRepository: speicher, heute: uhr.heute())
            }
            // P4-Abgleich beim Start und anschließende Verwaisten-Bereinigung der Logodateien
            // (Matrix Abschnitt 6 und 7, T-33, Opus-Review-Befunde B-13 und B-8).
            //
            // **Beide laufen in genau dieser Reihenfolge in einem gemeinsamen Hintergrund-Task.**
            // Die Startprüfung entscheidet, ob ein zurückgestellter Bestand noch gebraucht wird;
            // erst danach darf die Bereinigung laufen, die bei vorhandenem Rückstellbestand aussetzt.
            // Umgekehrt bliebe die Bereinigung dauerhaft stillgelegt (B-8).
            //
            // Best-Effort im Hintergrund wie die Papierkorb-Bereinigung: Ein Fehlschlag darf den
            // App-Start nicht blockieren, der nächste Start holt ihn nach. Der Task startet erst in
            // Phase 2, nach der vollständigen Veröffentlichung – ein fehlgeschlagener
            // Initialisierungsversuch hinterlässt deshalb keinen laufenden Abgleich.
            //
            // **Dies ist der einzige Aufruf der Bereinigung im gesamten Projekt** – insbesondere ruft
            // der Importpfad sie nicht auf, womit die Zusicherung „läuft nie unmittelbar nach einem
            // Import" strukturell und nicht nur zeitlich gilt.
            Task {
                if let befund = try? await HaendlerLogoStartpruefung().pruefen(
                    haendlerRepository: speicher, logoSpeicher: haendlerLogos)
                {
                    logoStartbefund.setzen(befund)
                }
                try? await HaendlerLogoBereinigung().bereinigen(
                    haendlerRepository: speicher, logoSpeicher: haendlerLogos)
            }
        } catch {
            initialisierungsFehler = error.localizedDescription
        }
    }

    /// UI-Test-Hook für den Fehler-/Retry-Pfad (`UI_TESTS_ERSTVERSUCH_EINRICHTUNG_SCHLAEGT_FEHL`,
    /// analog `UI_TESTS_WIEDERHOLUNG_FAELLIGE_SERIE`): wirft **einmalig** – nach der bereits
    /// erfolgreich abgeschlossenen Ersteinrichtung, unmittelbar vor der Veröffentlichung in Phase 2 –
    /// einen festen Testfehler. Bildet damit gezielt den zuvor ungeprüften „späten“ Fehlerpfad nach:
    /// ein Fehlschlag, nachdem alle fachlichen Daten (Standardkategorien, „Bar“) bereits geschrieben
    /// sind, aber bevor irgendetwas veröffentlicht oder gestartet wurde. Nur wirksam gemeinsam mit dem
    /// isolierten UI-Test-Speicher (`verwendetTestSpeicher`), niemals im produktiven Start.
    private func wirfUITestFehlerFallsAngefordert(verwendetTestSpeicher: Bool) throws {
        guard verwendetTestSpeicher,
            ProcessInfo.processInfo.environment["UI_TESTS_ERSTVERSUCH_EINRICHTUNG_SCHLAEGT_FEHL"] == "1",
            !uiTestEinrichtungsfehlerBereitsAusgeloest
        else { return }
        uiTestEinrichtungsfehlerBereitsAusgeloest = true
        throw UITestErsterEinrichtungsversuchFehler.absichtlich
    }

    private enum UITestErsterEinrichtungsversuchFehler: Error, LocalizedError {
        case absichtlich
        var errorDescription: String? {
            "UI-Test: absichtlicher Fehlschlag des ersten Einrichtungsversuchs."
        }
    }

    /// Testbares Auslösen ohne Regelverwaltungs-UI (Entscheidung 12 der P7-Akzeptanzmatrix, analog
    /// `UI_TESTS_IMPORT_DATEI_PFAD`): Nur wirksam gemeinsam mit `UI_TESTS_IN_MEMORY_SPEICHER=1`. Die
    /// Standardkategorien existieren zu diesem Zeitpunkt bereits garantiert (automatische
    /// Ersteinrichtung oben, P9.1 Schritt 5) – der eigene `abschliessen(...)`-Aufruf hier ist dadurch
    /// ein garantiertes No-op und bleibt nur zur Wahrung des kleinstmöglichen Diffs bestehen, statt der
    /// dahinterliegenden Voraussetzung („Standardkategorien vorhanden“) einen zweiten, nun
    /// überflüssigen Schreibpfad zu geben.
    /// Testhook für die sichtbare Startmeldung des P4-Abgleichs (B-13): legt einen Händler an, dessen
    /// Logo-Deskriptor auf eine Datei zeigt, die es **nicht** gibt.
    ///
    /// Genau der Zustand, den ein nach dem Datenbank-Commit abgebrochener Import hinterlässt. Er lässt
    /// sich aus einem UI-Test sonst nicht herstellen: Das Logo-Verzeichnis liegt im Sandkasten der App
    /// unter einem zufälligen Namen und ist vom Testläufer aus nicht adressierbar.
    ///
    /// Der Hook schreibt ausschließlich einen regulären Händler über den echten Repository-Vertrag –
    /// er umgeht keine Prüfung, ersetzt keine Logik und wirkt nur gemeinsam mit dem isolierten
    /// UI-Test-Speicher. Die Startprüfung selbst läuft unverändert.
    private func seedeLogoLueckeFallsAngefordert(speicher: SwiftDataSpeicher, heute: Kalendertag) async throws {
        guard ProcessInfo.processInfo.environment["UI_TESTS_LOGO_LUECKE"] == "1" else { return }
        let repository: any HaendlerRepository = speicher
        // Ein Deskriptor mit einer Prüfsumme, zu der nie eine Datei geschrieben wurde.
        let deskriptor = HaendlerLogo.fuer(daten: Data("ui-test-luecke".utf8))
        _ = try await repository.speichern(
            try Haendler(
                metadaten: try EntitaetsMetadaten(
                    id: UUID(),
                    erstelltAm: heute,
                    geaendertAm: heute,
                    aenderungskennung: Aenderungskennung(revision: 0, geraeteID: UUID())
                ),
                anzeigename: "Testhaendler ohne Logodatei",
                logo: deskriptor
            ),
            heute: heute
        )
    }

    private func seedeWiederholungsTestserieFallsAngefordert(speicher: SwiftDataSpeicher, heute: Kalendertag)
        async throws
    {
        guard ProcessInfo.processInfo.environment["UI_TESTS_WIEDERHOLUNG_FAELLIGE_SERIE"] == "1" else { return }
        _ = try await StammdatenEinrichtung(abschluss: speicher).abschliessen(zahlungsquellen: [], heute: heute)
        let kategorieRepository: any KategorieRepository = speicher
        guard let kategorie = try await kategorieRepository.alle(einschliesslichArchivierter: true).first else {
            return
        }

        let anlage: any WiederholungsRegelAnlage = speicher
        _ = try await anlage.anlegen(
            name: "UI-Test-Serie",
            startdatum: heute.plus(monate: -2),
            intervall: try Wiederholungsintervall(einheit: .monate, vielfaches: 1),
            anker: nil,
            vorlage: WiederholungsVorlage(betrag: try Geldbetrag(cent: 999), kategorieID: kategorie.metadaten.id),
            nacherzeugungsWahl: .vergangeneTermineNacherzeugen,
            heute: heute
        )
    }

    /// `Application Support/Sicherungen/` (ADR-007 §4.3), außerhalb der Datenbankdatei.
    private func sicherungsVerzeichnisProduktiv() throws -> URL {
        try anwendungsUnterstuetzungsVerzeichnis().appendingPathComponent("Sicherungen")
    }

    /// `Application Support/` – gemeinsames Basisverzeichnis der Sicherungsstände (ADR-007 §4.3) und
    /// der Händlerlogos (E-3, Matrix Abschnitt 7).
    private func anwendungsUnterstuetzungsVerzeichnis() throws -> URL {
        guard
            let verzeichnis = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
        else {
            throw AusgabenModelContainer.Fehler.anwendungsUnterstuetzungsVerzeichnisNichtVerfuegbar
        }
        return verzeichnis
    }
}
