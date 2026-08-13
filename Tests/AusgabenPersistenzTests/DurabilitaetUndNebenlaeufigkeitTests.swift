import AusgabenDomain
import AusgabenPersistenz
import Foundation
import Testing

/// Zwei Prüfungen, die von den übrigen Persistenztests bewusst nicht abgedeckt werden, weil diese
/// ausschließlich gegen einen einzelnen In-Memory-`ModelContext` mit sequenziellen Aufrufen laufen:
///
/// 1. **Haltbarkeit über einen Neustart hinweg** – der eigentliche Zweck von P3 – wird von keinem
///    In-Memory-Test berührt, da `fetch` dort auch ungespeicherte Objekte im selben Kontext sieht.
/// 2. **Nebenläufige Schreibvorgänge auf denselben `SwiftDataSpeicher`** prüfen, ob die
///    Actor-Isolation die in ADR-009 §4.3 geforderte Eindeutigkeit der vergebenen Revisionen
///    tatsächlich unter echter Nebenläufigkeit durchsetzt, nicht nur bei sequenziellen Aufrufen.
@Suite("Haltbarkeit und Nebenläufigkeit")
struct DurabilitaetUndNebenlaeufigkeitTests {
    private func heute() throws -> Kalendertag { try Kalendertag(jahr: 2026, monat: 8, tag: 13) }

    @Test("Entitäten und Installationszustand überstehen das Schließen und erneute Öffnen des Stores")
    func testUeberlebtNeuoeffnenDesContainers() async throws {
        let verzeichnis = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: verzeichnis, withIntermediateDirectories: true)
        let url = verzeichnis.appendingPathComponent("haltbarkeit.store")
        let tag = try heute()

        let angelegteID: UUID
        do {
            let container = try AusgabenModelContainer.erzeugeAnURL(url)
            let speicher = SwiftDataSpeicher(container: container)
            let kategorieRepo: any KategorieRepository = speicher
            let angelegt = try await kategorieRepo.speichern(
                try Kategorie(metadaten: try testMetadaten(tag: tag), name: "Lebensmittel", sortierung: 0),
                heute: tag
            )
            angelegteID = angelegt.metadaten.id
            // `container`/`speicher` verlassen hier den Gültigkeitsbereich – der einzige Verweis auf
            // die zugrunde liegende SQLite-Verbindung dieses Tests wird damit freigegeben, bevor unten
            // ein zweiter, unabhängiger Container an derselben URL geöffnet wird.
        }

        let zweiterContainer = try AusgabenModelContainer.erzeugeAnURL(url)
        let zweiterSpeicher = SwiftDataSpeicher(container: zweiterContainer)
        let kategorieRepo: any KategorieRepository = zweiterSpeicher
        let wiedergefunden = try #require(await kategorieRepo.finden(id: angelegteID))
        #expect(wiedergefunden.name == "Lebensmittel")

        let zustand = try await zweiterSpeicher.lesen()
        #expect(zustand.lokalerZaehler == 1)
    }

    @Test("N gleichzeitige Schreibvorgänge auf denselben Speicher vergeben N verschiedene, lückenlose Revisionen")
    func testGleichzeitigeSchreibvorgaengeErgebenEindeutigeRevisionen() async throws {
        let speicher = try neuerSpeicher()
        let ausgabeRepo: any AusgabeRepository = speicher
        let tag = try heute()
        let anzahl = 25

        let revisionen = try await withThrowingTaskGroup(of: Int64.self) { gruppe -> [Int64] in
            for _ in 0..<anzahl {
                gruppe.addTask {
                    let ausgabe = try Ausgabe(
                        metadaten: try testMetadaten(tag: tag),
                        betrag: try Geldbetrag(cent: 100),
                        datum: tag,
                        heute: tag,
                        kategorieID: UUID()
                    )
                    let gespeichert = try await ausgabeRepo.speichern(ausgabe, heute: tag)
                    return gespeichert.metadaten.aenderungskennung.revision
                }
            }
            var ergebnis: [Int64] = []
            for try await revision in gruppe {
                ergebnis.append(revision)
            }
            return ergebnis
        }

        #expect(Set(revisionen).count == anzahl)
        #expect(revisionen.sorted() == Array(Int64(1)...Int64(anzahl)))

        let zustand = try await speicher.lesen()
        #expect(zustand.lokalerZaehler == Int64(anzahl))
    }
}
