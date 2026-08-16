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
            // zu beobachten.
            let verwendetTestSpeicher = ProcessInfo.processInfo.environment["UI_TESTS_IN_MEMORY_SPEICHER"] == "1"
            let container =
                try
                (verwendetTestSpeicher
                ? AusgabenModelContainer.erzeugeInMemory() : AusgabenModelContainer.erzeugeProduktiv())
            let speicher = SwiftDataSpeicher(container: container)
            let neueRepositories = AppRepositories(
                kategorien: speicher,
                unterkategorien: speicher,
                zahlungsquellen: speicher,
                ausgaben: speicher,
                haendler: speicher,
                ausgabeErfassung: speicher,
                ersteinrichtungAbschluss: speicher
            )
            let bestand = try await neueRepositories.kategorien.alle(einschliesslichArchivierter: true)
            repositories = neueRepositories
            erfordertEinrichtung = bestand.isEmpty
        } catch {
            initialisierungsFehler = error.localizedDescription
        }
    }
}
