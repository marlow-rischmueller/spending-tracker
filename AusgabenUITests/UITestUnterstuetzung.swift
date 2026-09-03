//
//  UITestUnterstuetzung.swift
//  AusgabenUITests
//

import XCTest

/// Startet die App mit einem frischen, isolierten In-Memory-Speicher statt des produktiven
/// SwiftData-Stores auf dem Simulator-Gerät (`AusgabenApp.initialisieren()`, Launch-Umgebungsvariable
/// `UI_TESTS_IN_MEMORY_SPEICHER`). Ohne diese Isolation wäre der Einrichtungsablauf (F-01) nur beim
/// allerersten Testlauf auf einem Simulator beobachtbar – jeder Kategorienbestand aus einem früheren
/// Lauf bliebe sonst zwischen Testausführungen erhalten.
///
/// - Parameter mitAutofokus: Steuert die Launch-Umgebungsvariable `UI_TESTS_AUTOFOKUS_DEAKTIVIERT`
///   (D-5, `ErfassungAnsicht.swift`). Vorgabe `false` (Autofokus deaktiviert): Alle allgemeinen,
///   fachfremden UI-Tests starten damit ohne den automatischen Erfassungsfokus – nur die gezielten
///   D-5-Tests (`ErfassungUITests`) setzen `true` und aktivieren das reale Produktverhalten
///   ausdrücklich. Das Produktverhalten selbst ändert sich dadurch nicht; die Variable unterdrückt
///   ausschließlich diese eine Fokuszuweisung.
@MainActor
func starteAppFrisch(mitAutofokus: Bool = false) -> XCUIApplication {
    let app = XCUIApplication()
    app.launchEnvironment["UI_TESTS_IN_MEMORY_SPEICHER"] = "1"
    if !mitAutofokus {
        app.launchEnvironment["UI_TESTS_AUTOFOKUS_DEAKTIVIERT"] = "1"
    }
    app.launch()
    return app
}

/// Startet die App wie `starteAppFrisch(mitAutofokus:)`, überspringt aber sofort den
/// Einrichtungsablauf, falls er erscheint – für Tests, die einen bereits eingerichteten Bestand
/// (Standardkategorien, keine Zahlungsquellen) voraussetzen und nicht selbst den Einrichtungsablauf
/// prüfen.
@MainActor
func starteAppNachEinrichtung(mitAutofokus: Bool = false) -> XCUIApplication {
    let app = starteAppFrisch(mitAutofokus: mitAutofokus)
    let ueberspringen = app.buttons["einrichtung.ueberspringen"]
    if ueberspringen.waitForExistence(timeout: 3) {
        ueberspringen.tap()
    }
    return app
}

extension XCUIApplication {
    /// Findet ein Element mit dem gegebenen sichtbaren Text unabhängig vom konkreten
    /// Accessibility-Elementtyp. SwiftUI bildet z. B. `Label(name, systemImage:)` in Listenzeilen nicht
    /// zuverlässig als `staticText` ab, sondern häufig als kombiniertes Zellen-Element – ein fester
    /// Elementtyp wäre daher brüchig.
    func element(mitText text: String) -> XCUIElement {
        descendants(matching: .any).matching(NSPredicate(format: "label == %@", text)).firstMatch
    }

    /// Wie `element(mitText:)`, aber mit Teiltextsuche statt exaktem Vergleich. Für Zeilen mit
    /// mehreren kombinierten Textinhalten (z. B. `AusgabenZeile`: Kategorie, Betrag und Datum in
    /// einem Element) wäre `label == "..."` nie ein Treffer, weil die zugängliche Beschriftung alle
    /// Kindtexte konkateniert.
    func element(dasEnthaelt text: String) -> XCUIElement {
        descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS[c] %@", text)).firstMatch
    }
}
