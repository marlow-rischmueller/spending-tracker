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
    @State private var erfordertEinrichtung = false
    @State private var initialisierungsFehler: String?
    /// Seit P7: hält die app-weit geteilte `WiederholungsErzeugungsLauf`-Instanz (Entscheidung 8/10
    /// der P7-Akzeptanzmatrix) und leitet die automatischen Auslöser aus ADR-005 §4.5 weiter.
    @State private var wiederholungsAusloeser: WiederholungsErzeugungsAusloeser?
    @Environment(\.scenePhase) private var scenePhase

    private let uhr: any Uhr = SystemUhr()

    var body: some Scene {
        WindowGroup {
            Group {
                if let repositories {
                    if erfordertEinrichtung {
                        EinrichtungAnsicht(
                            ersteinrichtungAbschluss: repositories.ersteinrichtungAbschluss,
                            uhr: uhr
                        ) {
                            erfordertEinrichtung = false
                        }
                    } else {
                        WurzelAnsicht()
                    }
                } else if let initialisierungsFehler {
                    ContentUnavailableView {
                        Label("fehler.datenbank.titel", systemImage: "exclamationmark.triangle")
                    } description: {
                        Text(initialisierungsFehler)
                    }
                } else {
                    ProgressView()
                }
            }
            .environment(\.appRepositories, repositories)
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

    /// Öffnet den produktiven `ModelContainer` und ermittelt anhand des Kategorienbestands, ob der
    /// überspringbare Einrichtungsablauf (F-01) gezeigt werden muss. Läuft genau einmal beim
    /// App-Start – ein erneuter `.task`-Aufruf (z. B. nach Szenenwechsel) findet `repositories`
    /// bereits gesetzt vor und bricht sofort ab.
    private func initialisieren() async {
        guard repositories == nil else { return }
        do {
            // UI-Tests setzen diese Launch-Umgebungsvariable (`AusgabenUITests`), damit jeder Testlauf
            // mit einem leeren, isolierten Bestand startet – unabhängig davon, was auf dem realen
            // Simulator-Gerät aus einem früheren Lauf noch gespeichert ist. Ohne das wäre der
            // Einrichtungsablauf (F-01) nach dem ersten erfolgreichen Testlauf nie wieder reproduzierbar
            // zu beobachten. Dieselbe Isolation gilt für die Sicherungsstände (P6): ein eigenes,
            // temporäres Verzeichnis statt `Application Support/Sicherungen/`.
            let verwendetTestSpeicher = ProcessInfo.processInfo.environment["UI_TESTS_IN_MEMORY_SPEICHER"] == "1"
            let container =
                try
                (verwendetTestSpeicher
                ? AusgabenModelContainer.erzeugeInMemory() : AusgabenModelContainer.erzeugeProduktiv())
            let speicher = SwiftDataSpeicher(container: container)

            // Eine einzige, app-weite `WiederholungsErzeugungsLauf`-Instanz (Entscheidung 8/10 der
            // P7-Akzeptanzmatrix), injiziert sowohl in den Auslöser unten als auch in
            // `WiederholungsRegelverwaltung` – zwei unabhängig konstruierte Instanzen hätten je ihr
            // eigenes `laufenderTask` und würden zwei gleichzeitige vollständige Läufe nicht verhindern.
            let wiederholungsErzeugungsLauf = WiederholungsErzeugungsLauf(erzeugung: speicher)
            let wiederholungsRegelverwaltung = WiederholungsRegelverwaltung(
                anlage: speicher,
                aenderung: speicher,
                lauf: wiederholungsErzeugungsLauf
            )
            let ausloeser = WiederholungsErzeugungsAusloeser(lauf: wiederholungsErzeugungsLauf, uhr: uhr)
            wiederholungsAusloeser = ausloeser

            if verwendetTestSpeicher {
                // Erzeugt die geseedete Testserie deterministisch selbst zu Ende (siehe dort), statt
                // sich auf den nun losgelöst laufenden `beiStart()` unten zu verlassen – ein UI-Test
                // darf sich nicht auf den Abschluss eines Hintergrund-Tasks verlassen.
                try await seedeWiederholungsTestserieFallsAngefordert(
                    speicher: speicher,
                    lauf: wiederholungsErzeugungsLauf,
                    heute: uhr.heute()
                )
            }
            // App-Start-Auslöser (ADR-005 §4.5) – läuft losgelöst im Hintergrund, analog
            // `PapierkorbBereinigung` unten: Ein automatischer Auslöser darf laut Matrix §3.3 nie den
            // App-Start oder eine Bedienung blockieren (Opus-Review-Befund B-3). Ein Fehlschlag wird
            // von `WiederholungsErzeugungsAusloeser` selbst geloggt und blockiert nichts; der nächste
            // Auslöser holt eine unterbliebene Erzeugung idempotent nach.
            Task {
                await ausloeser.beiStart()
            }

            let sicherungsVerzeichnis =
                verwendetTestSpeicher
                ? FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
                : try sicherungsVerzeichnisProduktiv()
            let sicherungsVerwaltung = try DateibasierteSicherungsVerwaltung(verzeichnis: sicherungsVerzeichnis)
            let neueRepositories = AppRepositories(
                kategorien: speicher,
                unterkategorien: speicher,
                zahlungsquellen: speicher,
                ausgaben: speicher,
                haendler: speicher,
                ausgabeErfassung: speicher,
                ersteinrichtungAbschluss: speicher,
                grabsteine: speicher,
                installationszustand: speicher,
                importSchreiber: speicher,
                sicherungsVerwaltung: sicherungsVerwaltung,
                wiederholungsSerien: speicher,
                wiederholungsRegelVersionen: speicher,
                wiederholungsVorkommnisse: speicher,
                wiederholungspausen: speicher,
                wiederholungsRegelverwaltung: wiederholungsRegelverwaltung,
                wiederholungsAusnahmeBearbeitung: speicher
            )
            let bestand = try await neueRepositories.kategorien.alle(einschliesslichArchivierter: true)
            repositories = neueRepositories
            erfordertEinrichtung = bestand.isEmpty

            // Automatische 30-Tage-Papierkorb-Bereinigung beim App-Start (F-10, K5, P6). Best-Effort im
            // Hintergrund: Ein Fehlschlag hier darf den App-Start nicht blockieren – der nächste Start
            // holt fällige Einträge unverändert nach (Invariante 13, `PapierkorbBereinigung`).
            Task {
                try? await PapierkorbBereinigung().bereinigen(ausgabeRepository: speicher, heute: uhr.heute())
            }
        } catch {
            initialisierungsFehler = error.localizedDescription
        }
    }

    /// Testbares Auslösen ohne Regelverwaltungs-UI (Entscheidung 12 der P7-Akzeptanzmatrix, analog
    /// `UI_TESTS_IMPORT_DATEI_PFAD`): Nur wirksam gemeinsam mit `UI_TESTS_IN_MEMORY_SPEICHER=1`. Legt
    /// zunächst die Standardkategorien an (wie ein regulärer Ersteinrichtungs-Abschluss), damit die
    /// anschließend geseedete, rückdatierte Beispielserie tatsächlich ohne den überspringbaren
    /// Einrichtungsablauf (F-01) sichtbar wird, und danach eine feste monatliche Serie mit
    /// Startdatum vor zwei Monaten.
    ///
    /// Ruft `lauf.durchfuehren(heute:)` selbst unmittelbar auf, statt sich auf den separat und
    /// losgelöst laufenden `beiStart()`-Auslöser zu verlassen (Opus-Review-Befund B-3 machte
    /// `beiStart()` nicht blockierend): Ein UI-Test, der auf sichtbare erzeugte Ausgaben wartet,
    /// braucht einen deterministischen Abschluss vor der Rückkehr aus `initialisieren()`, nicht die
    /// bloße Hoffnung, dass ein zeitlich unabhängiger Hintergrund-Task rechtzeitig fertig wird. Der
    /// anschließend trotzdem gestartete `beiStart()` läuft für diese Serie idempotent leer.
    private func seedeWiederholungsTestserieFallsAngefordert(
        speicher: SwiftDataSpeicher,
        lauf: WiederholungsErzeugungsLauf,
        heute: Kalendertag
    ) async throws {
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
        _ = try await lauf.durchfuehren(heute: heute)
    }

    /// `Application Support/Sicherungen/` (ADR-007 §4.3), außerhalb der Datenbankdatei.
    private func sicherungsVerzeichnisProduktiv() throws -> URL {
        guard
            let verzeichnis = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
        else {
            throw AusgabenModelContainer.Fehler.anwendungsUnterstuetzungsVerzeichnisNichtVerfuegbar
        }
        return verzeichnis.appendingPathComponent("Sicherungen")
    }
}
