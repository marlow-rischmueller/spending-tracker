//
//  ErfassungUITests.swift
//  AusgabenUITests
//

import XCTest

/// UI-Tests für die Zwei-Schritt-Erfassung (F-02, F-04, F-09, `ErfassungAnsicht`/`ErfassungDetailAnsicht`).
final class ErfassungUITests: XCTestCase {

    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    // MARK: - D-5: Betragsfeld-Fokus
    //
    // `XCUIElement.hasFocus` erwies sich in diesem Simulator/Testlauf als kein verlässliches Signal
    // (lieferte auch nach einem expliziten manuellen `.tap()` auf ein sichtbar tippbares Feld
    // durchgehend `false`) – vermutlich eine Eigenheit dieser Simulator-/Tastatur-Konfiguration, siehe
    // Xcode-`hasFocus`-Dokumentation. Der Fokus wird deshalb hier verhaltensbasiert nachgewiesen:
    // Tippen **ohne** vorangehenden `.tap()` gelangt nur dann tatsächlich in das Feld, wenn es bereits
    // echten Tastaturfokus besitzt – ein belastbarerer Nachweis als eine einzelne Eigenschaftsabfrage.
    //
    // Beide Tests aktivieren den realen Autofokus ausdrücklich (`mitAutofokus: true`) – die
    // allgemeinen, fachfremden UI-Tests starten dagegen standardmäßig ohne ihn (siehe
    // `UITestUnterstuetzung.swift`, `ErfassungAnsicht.autofokusDeaktiviert`). Ob ein Autofokus über
    // einen bloßen Tab-Wechsel weg und zurück hinweg bestehen bleibt bzw. die Tastatur dabei sichtbar
    // stört, ist kein Simulator-Abnahmekriterium – das wird beim nächsten iPhone-Build unter G-4
    // beobachtend geprüft.

    /// Der Erfassungsreiter ist laut `WurzelAnsicht` der Standardbereich – das Betragsfeld muss daher
    /// schon beim allerersten Bildschirmaufbau nach einem vollständigen App-Start ohne jede
    /// Interaktion fokussiert sein.
    @MainActor
    func testBetragsfeldIstBeimOeffnenDesErfassungsreitersFokussiert() throws {
        let app = starteAppNachEinrichtung(mitAutofokus: true)

        let betragFeld = app.textFields["erfassung.betrag"]
        XCTAssertTrue(betragFeld.waitForExistence(timeout: 3))

        // Bewusst ohne vorangehenden `.tap()` (siehe Erklärung oben).
        betragFeld.typeText("12,50")
        XCTAssertEqual(
            betragFeld.value as? String, "12,50",
            "Das Betragsfeld muss beim erstmaligen Öffnen des Erfassungsreiters automatisch fokussiert "
                + "sein (D-5) – sonst wäre die Eingabe ohne vorherigen Tap ins Leere gelaufen."
        )
    }

    /// Belegt, dass der Autofokus nicht nur beim allerersten Prozessstart eines Testlaufs wirkt
    /// (z. B. über ein versehentlich persistiertes Flag), sondern bei **jedem** vollständigen
    /// App-Start erneut greift: Die App wird beendet und erneut gestartet, danach muss das
    /// Betragsfeld wieder ohne Tap bedienbar sein.
    @MainActor
    func testAutofokusGreiftBeiJedemNeuenVollstaendigenAppStartErneut() throws {
        var app = starteAppNachEinrichtung(mitAutofokus: true)
        var betragFeld = app.textFields["erfassung.betrag"]
        XCTAssertTrue(betragFeld.waitForExistence(timeout: 3))
        betragFeld.typeText("1,00")
        XCTAssertEqual(betragFeld.value as? String, "1,00")

        app.terminate()
        app = starteAppNachEinrichtung(mitAutofokus: true)
        betragFeld = app.textFields["erfassung.betrag"]
        XCTAssertTrue(betragFeld.waitForExistence(timeout: 3))

        // Bewusst ohne vorangehenden `.tap()` (siehe Erklärung oben).
        betragFeld.typeText("2,00")
        XCTAssertEqual(
            betragFeld.value as? String, "2,00",
            "Der Autofokus muss bei jedem neuen vollständigen App-Start erneut greifen (D-5)."
        )
    }

    /// Ein erfolgreicher Speichervorgang über eine Schnellkategorie hinterlässt kein fokussiertes
    /// Betragsfeld (`ErfassungAnsicht.schnellkategorieAntippen`, unverändert seit vor D-5) – ein
    /// unmittelbar folgender Tab-Wechsel bleibt uneingeschränkt möglich. Läuft bewusst ohne den
    /// D-5-Autofokus (Vorgabe `mitAutofokus: false`), da diese Prüfung nicht dem Erststart-Fokus
    /// gilt, sondern dem Zustand nach dem Speichern.
    @MainActor
    func testSchnellerfassungHinterlaesstKeinFokussiertesBetragsfeld() throws {
        let app = starteAppNachEinrichtung()

        let betragFeld = app.textFields["erfassung.betrag"]
        XCTAssertTrue(betragFeld.waitForExistence(timeout: 3))
        betragFeld.tap()
        betragFeld.typeText("12,50")
        app.element(mitText: "Lebensmittel").tap()
        XCTAssertTrue(app.descendants(matching: .any)["erfassung.rueckgaengig.hinweis"].waitForExistence(timeout: 2))

        let ausgabenTab = app.tabBars.buttons["Ausgaben"]
        XCTAssertTrue(ausgabenTab.waitForExistence(timeout: 2))
        ausgabenTab.tap()
        XCTAssertTrue(
            app.descendants(matching: .any)["ausgabenliste.zeile"].waitForExistence(timeout: 3),
            "Der Tab-Wechsel nach einer erfolgreichen Schnellerfassung muss ungehindert funktionieren."
        )
    }

    @MainActor
    func testSchnellaktionenSindOhneGueltigenBetragDeaktiviert() throws {
        let app = starteAppNachEinrichtung()

        let weitereDetails = app.buttons["erfassung.weitere_details"]
        XCTAssertTrue(weitereDetails.waitForExistence(timeout: 3))
        XCTAssertFalse(
            weitereDetails.isEnabled,
            "Ohne gültigen Betrag darf weder eine Schnellkategorie noch „Weitere Details“ nutzbar sein."
        )
    }

    @MainActor
    func testSchnellkategorieSpeichertSofortUndZeigtRueckgaengig() throws {
        let app = starteAppNachEinrichtung()

        let betragFeld = app.textFields["erfassung.betrag"]
        XCTAssertTrue(betragFeld.waitForExistence(timeout: 3))
        betragFeld.tap()
        betragFeld.typeText("12,50")

        // "Lebensmittel" ist die erste Standardkategorie (niedrigste sortierung) und deshalb bei einem
        // frischen, noch ungenutzten Bestand garantiert unter den ersten Schnellkategorien (F-04).
        let lebensmittel = app.element(mitText: "Lebensmittel")
        XCTAssertTrue(lebensmittel.waitForExistence(timeout: 2))
        lebensmittel.tap()

        XCTAssertTrue(
            app.descendants(matching: .any)["erfassung.rueckgaengig.hinweis"].waitForExistence(timeout: 2),
            "Nach dem Speichern muss kurzzeitig eine Rückgängig-Möglichkeit erscheinen (F-09)."
        )

        let ausgabenTab = app.tabBars.buttons["Ausgaben"]
        XCTAssertTrue(ausgabenTab.waitForExistence(timeout: 2))
        ausgabenTab.tap()

        XCTAssertTrue(
            app.descendants(matching: .any)["ausgabenliste.zeile"].waitForExistence(timeout: 3),
            "Eine über die Schnellerfassung gespeicherte Ausgabe muss sofort in der Liste erscheinen."
        )
        XCTAssertTrue(app.element(dasEnthaelt: "12,50").exists)
    }

    @MainActor
    func testRueckgaengigEntferntDieSoebenGespeicherteAusgabe() throws {
        let app = starteAppNachEinrichtung()

        let betragFeld = app.textFields["erfassung.betrag"]
        XCTAssertTrue(betragFeld.waitForExistence(timeout: 3))
        betragFeld.tap()
        betragFeld.typeText("5,00")
        app.element(mitText: "Lebensmittel").tap()

        let rueckgaengig = app.buttons["erfassung.rueckgaengig.schaltflaeche"]
        XCTAssertTrue(rueckgaengig.waitForExistence(timeout: 2))
        rueckgaengig.tap()

        let ausgabenTab = app.tabBars.buttons["Ausgaben"]
        XCTAssertTrue(ausgabenTab.waitForExistence(timeout: 2))
        ausgabenTab.tap()

        XCTAssertTrue(
            app.descendants(matching: .any)["ausgabenliste.leer"].waitForExistence(timeout: 3),
            "Nach Rückgängig darf die zuvor gespeicherte Ausgabe nicht mehr in der Liste erscheinen."
        )
    }

    @MainActor
    func testWeitereDetailsErlaubtKategorieauswahlUndSpeichern() throws {
        let app = starteAppNachEinrichtung()

        let betragFeld = app.textFields["erfassung.betrag"]
        XCTAssertTrue(betragFeld.waitForExistence(timeout: 3))
        betragFeld.tap()
        betragFeld.typeText("7,77")

        let weitereDetails = app.buttons["erfassung.weitere_details"]
        XCTAssertTrue(weitereDetails.waitForExistence(timeout: 2))
        XCTAssertTrue(weitereDetails.isEnabled)
        weitereDetails.tap()

        let kategoriePicker = app.descendants(matching: .any)["erfassung.detail.kategorie"]
        XCTAssertTrue(kategoriePicker.waitForExistence(timeout: 3))
        kategoriePicker.tap()

        let sonstiges = app.element(mitText: "Sonstiges")
        XCTAssertTrue(sonstiges.waitForExistence(timeout: 2), "Die Kategorieauswahl muss „Sonstiges“ anbieten.")
        sonstiges.tap()

        let speichern = app.buttons["erfassung.detail.speichern"]
        XCTAssertTrue(speichern.waitForExistence(timeout: 2))
        XCTAssertTrue(speichern.isEnabled, "Mit gültigem Betrag und gewählter Kategorie muss Speichern nutzbar sein.")
        speichern.tap()

        let ausgabenTab = app.tabBars.buttons["Ausgaben"]
        XCTAssertTrue(ausgabenTab.waitForExistence(timeout: 2))
        ausgabenTab.tap()

        XCTAssertTrue(
            app.element(dasEnthaelt: "7,77").waitForExistence(timeout: 3),
            "Eine über „Weitere Details“ mit gewählter Kategorie erfasste Ausgabe muss in der Liste erscheinen."
        )
    }

    /// Erfasst über „Weitere Details" eine Ausgabe mit gewähltem Händlertext, ohne einen Vorschlag
    /// anzutippen – reiner freier Text, wie es der erste Beleg bei einem neuen Händler ist.
    @MainActor
    private func erfasseMitHaendlerFreitext(betrag: String, haendlerName: String, in app: XCUIApplication) {
        let betragFeld = app.textFields["erfassung.betrag"]
        XCTAssertTrue(betragFeld.waitForExistence(timeout: 3))
        betragFeld.tap()
        betragFeld.typeText(betrag)

        app.buttons["erfassung.weitere_details"].tap()

        let kategoriePicker = app.descendants(matching: .any)["erfassung.detail.kategorie"]
        XCTAssertTrue(kategoriePicker.waitForExistence(timeout: 3))
        kategoriePicker.tap()
        let sonstiges = app.element(mitText: "Sonstiges")
        XCTAssertTrue(sonstiges.waitForExistence(timeout: 2))
        sonstiges.tap()

        let haendlerFeld = app.textFields["erfassung.detail.haendler"]
        XCTAssertTrue(haendlerFeld.waitForExistence(timeout: 2))
        haendlerFeld.tap()
        haendlerFeld.typeText(haendlerName)

        app.buttons["erfassung.detail.speichern"].tap()
        XCTAssertTrue(app.descendants(matching: .any)["erfassung.rueckgaengig.hinweis"].waitForExistence(timeout: 2))
    }

    /// Regressionstest zu Opus-Review-Befund B-2 (K12-Verletzung): Wählt einen Händler-Vorschlag, der
    /// **exakt** dem bereits getippten Text entspricht – dabei ändert sich `haendlerText` nicht, ein
    /// naiver „nächste Textänderung ignorieren"-Mechanismus bliebe fälschlich „scharf". Ergänzt die
    /// Person danach weiteren Text, muss trotzdem ein **neuer** Händler entstehen (K12: „Kein
    /// Codepfad darf einen bestehenden Händler ohne diese Entscheidung zuordnen") – nicht die
    /// stillschweigende Zuordnung zum zuvor ausgewählten Händler.
    @MainActor
    func testHaendlerVorschlagMitExaktemNamenGefolgtVonWeitererEingabeLegtNeuenHaendlerAn() throws {
        let app = starteAppNachEinrichtung()

        // Erster Beleg: legt den Händler "Rewe" als freien Text an.
        erfasseMitHaendlerFreitext(betrag: "10,00", haendlerName: "Rewe", in: app)

        // Zweiter Beleg: Betrag eingeben, Details öffnen, Kategorie wählen.
        let betragFeld = app.textFields["erfassung.betrag"]
        XCTAssertTrue(betragFeld.waitForExistence(timeout: 3))
        betragFeld.tap()
        betragFeld.typeText("20,00")
        app.buttons["erfassung.weitere_details"].tap()

        let kategoriePicker = app.descendants(matching: .any)["erfassung.detail.kategorie"]
        XCTAssertTrue(kategoriePicker.waitForExistence(timeout: 3))
        kategoriePicker.tap()
        let sonstiges = app.element(mitText: "Sonstiges")
        XCTAssertTrue(sonstiges.waitForExistence(timeout: 2))
        sonstiges.tap()

        // Händlerfeld: "Rewe" eintippen, den erscheinenden Vorschlag mit exakt demselben Namen
        // antippen, dann Text ergänzen.
        let haendlerFeld = app.textFields["erfassung.detail.haendler"]
        XCTAssertTrue(haendlerFeld.waitForExistence(timeout: 2))
        haendlerFeld.tap()
        haendlerFeld.typeText("Rewe")

        let vorschlagRewe = app.buttons["Rewe"]
        XCTAssertTrue(
            vorschlagRewe.waitForExistence(timeout: 3), "Der bestehende Händler „Rewe“ muss vorgeschlagen werden.")
        vorschlagRewe.tap()

        haendlerFeld.tap()
        haendlerFeld.typeText(" Nord")

        app.buttons["erfassung.detail.speichern"].tap()

        let ausgabenTab = app.tabBars.buttons["Ausgaben"]
        XCTAssertTrue(ausgabenTab.waitForExistence(timeout: 2))
        ausgabenTab.tap()

        XCTAssertTrue(
            app.element(dasEnthaelt: "Rewe Nord").waitForExistence(timeout: 3),
            "Die zweite Ausgabe muss dem neu angelegten Händler „Rewe Nord“ zugeordnet sein, nicht dem "
                + "zuvor ausgewählten „Rewe“ – sonst zeigt die Liste den falschen, alten Händlernamen an."
        )
    }
}
