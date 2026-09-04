//
//  RegelnUITests.swift
//  AusgabenUITests
//

import XCTest

/// UI-Tests für die Regelverwaltung (P8: Regelübersicht, Anlage, Änderung, Einzelausnahme,
/// Überspringen, Pause/Kündigung – F-11 bis F-16 vollständig über die Oberfläche erreichbar).
/// Fester Prüfkontext: `docs/reviews/p8-akzeptanzmatrix.md`.
final class RegelnUITests: XCTestCase {

    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    @MainActor
    private func oeffneRegeln(_ app: XCUIApplication) {
        let verwaltungTab = app.tabBars.buttons["Verwaltung"]
        XCTAssertTrue(verwaltungTab.waitForExistence(timeout: 3))
        verwaltungTab.tap()
        let eintrag = app.descendants(matching: .any)["verwaltung.regeln.eintrag"]
        // Seit P9.1 Schritt 5 existiert „Bar" bereits als zusätzliche Zeile vor diesem Eintrag –
        // Scroll-Ausweich gegen den dokumentierten Fallstrick „Lists sind lazy"
        // (`docs/testing/README.md`) über den bereits in dieser Datei vorhandenen Helfer.
        scrolleBisSichtbar(eintrag, in: app, maxVersuche: 4)
        XCTAssertTrue(eintrag.waitForExistence(timeout: 3))
        eintrag.tap()
    }

    @MainActor
    private func oeffneNeueRegel(_ app: XCUIApplication) {
        let neu = app.buttons["regeln.neu.schaltflaeche"]
        XCTAssertTrue(neu.waitForExistence(timeout: 3))
        neu.tap()
    }

    /// SwiftUIs `Form` materialisiert weit außerhalb des sichtbaren Bereichs liegende Zeilen nicht in
    /// der Accessibility-Hierarchie (dieselbe Lazy-Instanziierung wie bei `List`) – ein Element weiter
    /// unten im Formular existiert deshalb erst, nachdem tatsächlich dorthin gescrollt wurde.
    /// `waitForExistence` allein reicht dafür nicht, ein `swipeUp()` schon.
    @MainActor
    private func scrolleBisSichtbar(_ element: XCUIElement, in app: XCUIApplication, maxVersuche: Int = 8) {
        var versuche = 0
        while !element.exists && versuche < maxVersuche {
            app.swipeUp()
            versuche += 1
        }
    }

    /// Gegenstück zu `scrolleBisSichtbar` für ein Element, das oberhalb der aktuellen Scrollposition
    /// liegt (Opus-Review-Befund B-4: für den Vorgang-3-Test muss vor der Fälligkeitsprüfung wieder zu
    /// den weiter oben liegenden „Inhalt ändern"-Schaltflächen zurückgescrollt werden).
    @MainActor
    private func scrolleNachObenBisSichtbar(_ element: XCUIElement, in app: XCUIApplication, maxVersuche: Int = 8) {
        var versuche = 0
        while !element.exists && versuche < maxVersuche {
            app.swipeDown()
            versuche += 1
        }
    }

    /// Ersetzt den Inhalt eines Textfelds vollständig, unabhängig von dessen aktuellem (u. U.
    /// währungsformatiertem) Wert – löscht per Rückwärtslöschen mit Sicherheitsspanne statt eines fest
    /// angenommenen Zeichenzählers.
    @MainActor
    private func ersetzeBetrag(_ neuerBetrag: String, in app: XCUIApplication) {
        let betragFeld = app.textFields["regeln.formular.betrag"]
        XCTAssertTrue(betragFeld.waitForExistence(timeout: 3))
        betragFeld.tap()
        if let bestehenderText = betragFeld.value as? String, !bestehenderText.isEmpty {
            let loeschen = String(repeating: XCUIKeyboardKey.delete.rawValue, count: bestehenderText.count + 4)
            betragFeld.typeText(loeschen)
        }
        betragFeld.typeText(neuerBetrag)
    }

    @MainActor
    private func waehlePickerOption(_ identifier: String, option: String, in app: XCUIApplication) {
        let picker = app.descendants(matching: .any)[identifier]
        XCTAssertTrue(picker.waitForExistence(timeout: 3), "Picker \(identifier) nicht gefunden.")
        picker.tap()
        let eintrag = app.element(mitText: option)
        XCTAssertTrue(
            eintrag.waitForExistence(timeout: 2), "Option „\(option)“ im Picker \(identifier) nicht gefunden.")
        eintrag.tap()
    }

    /// Wählt „Vorheriger Monat, Tag 15" im kompakten `DatePicker` – wie in `ErfassungDetailUITests`,
    /// immer innerhalb des gültigen Bereichs und ohne Monatswechsel-Sonderfälle. Der kompakte
    /// `DatePicker` trägt unabhängig von einer eigenen `accessibilityIdentifier`-Zuweisung stets das
    /// systemseitige deutsche Label „Datumsauswahl".
    @MainActor
    private func waehleTag15DesVormonats(in app: XCUIApplication) {
        let datumsauswahl = app.buttons["Datumsauswahl"].firstMatch
        XCTAssertTrue(datumsauswahl.waitForExistence(timeout: 2))
        datumsauswahl.tap()

        let vorherigerMonat = app.buttons["DatePicker.PreviousMonth"]
        XCTAssertTrue(vorherigerMonat.waitForExistence(timeout: 2))
        vorherigerMonat.tap()

        let tag15 = app.staticTexts["15"]
        XCTAssertTrue(tag15.waitForExistence(timeout: 2))
        tag15.tap()

        let schliessen = app.buttons["PopoverDismissRegion"]
        XCTAssertTrue(schliessen.waitForExistence(timeout: 2))
        schliessen.tap()
    }

    /// Wählt „Nächster Monat, Tag 15" – für Datumsfelder mit einer Untergrenze `> heute`
    /// (`RegelRhythmusAendernAnsicht`s Stichtag, `RegelInhaltAendernAnsicht`s Stichtag), immer gültig
    /// unabhängig vom Ausführungstag.
    @MainActor
    private func waehleTag15DesNaechstenMonats(in app: XCUIApplication) {
        let datumsauswahl = app.buttons["Datumsauswahl"].firstMatch
        XCTAssertTrue(datumsauswahl.waitForExistence(timeout: 2))
        datumsauswahl.tap()

        let naechsterMonat = app.buttons["DatePicker.NextMonth"]
        XCTAssertTrue(naechsterMonat.waitForExistence(timeout: 2))
        naechsterMonat.tap()

        let tag15 = app.staticTexts["15"]
        XCTAssertTrue(tag15.waitForExistence(timeout: 2))
        tag15.tap()

        let schliessen2 = app.buttons["PopoverDismissRegion"]
        XCTAssertTrue(schliessen2.waitForExistence(timeout: 2))
        schliessen2.tap()
    }

    @MainActor
    private func fuelleVorlagenfelder(betrag: String, in app: XCUIApplication) {
        let betragFeld = app.textFields["regeln.formular.betrag"]
        XCTAssertTrue(betragFeld.waitForExistence(timeout: 3))
        betragFeld.tap()
        betragFeld.typeText(betrag)
        waehlePickerOption("regeln.formular.kategorie", option: "Lebensmittel", in: app)
    }

    // MARK: - Vorgang 1: Regel anlegen, startdatum >= heute

    @MainActor
    func testRegelAnlegenAbHeuteOhneF16DialogErscheintAlsAktiv() throws {
        let app = starteAppNachEinrichtung()
        oeffneRegeln(app)
        oeffneNeueRegel(app)

        let nameFeld = app.textFields["regeln.anlage.name"]
        XCTAssertTrue(nameFeld.waitForExistence(timeout: 3))
        nameFeld.tap()
        nameFeld.typeText("Testregel Heute")

        fuelleVorlagenfelder(betrag: "12,00", in: app)

        let speichern = app.buttons["regeln.anlage.speichern"]
        XCTAssertTrue(speichern.waitForExistence(timeout: 2))
        XCTAssertTrue(
            speichern.isEnabled,
            "Bei startdatum >= heute darf keine F-16-Auswahl nötig sein – Speichern muss sofort nutzbar sein."
        )
        speichern.tap()

        XCTAssertTrue(
            app.element(dasEnthaelt: "Testregel Heute").waitForExistence(timeout: 3),
            "Die neu angelegte Regel muss unmittelbar in der Übersicht erscheinen."
        )
    }

    // MARK: - Vorgang 2: Regel anlegen, startdatum < heute (F-16 + Entscheidung 15)

    @MainActor
    func testRegelAnlegenMitVergangenemStartdatumErzwingtF16AuswahlMitWirkungsbeschreibung() throws {
        let app = starteAppNachEinrichtung()
        oeffneRegeln(app)
        oeffneNeueRegel(app)

        let nameFeld = app.textFields["regeln.anlage.name"]
        XCTAssertTrue(nameFeld.waitForExistence(timeout: 3))
        nameFeld.tap()
        nameFeld.typeText("Testregel Vergangenheit")

        waehleTag15DesVormonats(in: app)

        let speichern = app.buttons["regeln.anlage.speichern"]
        XCTAssertTrue(speichern.waitForExistence(timeout: 2))
        XCTAssertFalse(
            speichern.isEnabled,
            "Bei startdatum < heute muss Speichern ohne getroffene F-16-Auswahl deaktiviert bleiben."
        )

        // Die F-16-Auswahl liegt zwischen Intervall und den Vorlagenfeldern – vor dem Herunterscrollen
        // zu den Vorlagenfeldern bedienen, da SwiftUIs `Form` weit außerhalb des sichtbaren Bereichs
        // liegende Elemente lazy instanziiert und `waitForExistence` sonst fälschlich fehlschlägt.
        let nurAbHeute = app.buttons["regeln.anlage.f16.nur_ab_heute"]
        XCTAssertTrue(nurAbHeute.waitForExistence(timeout: 2))
        nurAbHeute.tap()

        XCTAssertTrue(
            app.element(dasEnthaelt: "Termine zwischen Startdatum und heute").waitForExistence(timeout: 2),
            "Die Wirkungsbeschreibung der gewählten Option muss sichtbar sein (Entscheidung 15)."
        )

        let vergangeneNacherzeugen = app.buttons["regeln.anlage.f16.vergangene_nacherzeugen"]
        vergangeneNacherzeugen.tap()
        XCTAssertTrue(
            app.element(dasEnthaelt: "Alle fälligen Termine seit dem Startdatum").waitForExistence(timeout: 2),
            "Die Wirkungsbeschreibung muss beim Wechsel der Auswahl auf die neue Option umschalten."
        )

        fuelleVorlagenfelder(betrag: "20,00", in: app)
        XCTAssertTrue(speichern.isEnabled, "Nach einer getroffenen F-16-Auswahl muss Speichern nutzbar sein.")

        speichern.tap()
        XCTAssertTrue(
            app.element(dasEnthaelt: "Testregel Vergangenheit").waitForExistence(timeout: 3),
            "Die Regel muss trotz vergangenem Startdatum erfolgreich angelegt werden."
        )
    }

    // MARK: - Übersicht: aktiv/pausiert/gekündigt getrennt

    @MainActor
    func testUebersichtTrenntAktivPausiertGekuendigt() throws {
        let app = starteAppNachEinrichtung()
        oeffneRegeln(app)
        oeffneNeueRegel(app)

        let nameFeld = app.textFields["regeln.anlage.name"]
        XCTAssertTrue(nameFeld.waitForExistence(timeout: 3))
        nameFeld.tap()
        nameFeld.typeText("Zustandsregel")
        fuelleVorlagenfelder(betrag: "5,00", in: app)
        app.buttons["regeln.anlage.speichern"].tap()

        XCTAssertTrue(app.element(dasEnthaelt: "Zustandsregel").waitForExistence(timeout: 3))
        app.element(dasEnthaelt: "Zustandsregel").tap()

        // Pausieren
        let pausieren = app.buttons["regeln.detail.pausieren.schaltflaeche"]
        scrolleBisSichtbar(pausieren, in: app)
        XCTAssertTrue(pausieren.waitForExistence(timeout: 3))
        pausieren.tap()

        let pauseBestaetigen = app.buttons["regeln.detail.pause.bestaetigen"]
        scrolleBisSichtbar(pauseBestaetigen, in: app)
        XCTAssertTrue(pauseBestaetigen.waitForExistence(timeout: 3))
        pauseBestaetigen.tap()

        XCTAssertTrue(
            app.element(dasEnthaelt: "Pausiert").waitForExistence(timeout: 3),
            "Der Status muss nach dem Pausieren als „Pausiert“ angezeigt werden."
        )

        app.navigationBars.buttons.firstMatch.tap()
        XCTAssertTrue(
            app.staticTexts["Pausiert"].waitForExistence(timeout: 3),
            "Die Übersicht muss einen eigenen Abschnitt „Pausiert“ mit der Regel zeigen."
        )
    }

    // MARK: - Vorgang 7: Kündigen

    @MainActor
    func testRegelKuendigenErscheintInGekuendigtAbschnitt() throws {
        let app = starteAppNachEinrichtung()
        oeffneRegeln(app)
        oeffneNeueRegel(app)

        let nameFeld = app.textFields["regeln.anlage.name"]
        XCTAssertTrue(nameFeld.waitForExistence(timeout: 3))
        nameFeld.tap()
        nameFeld.typeText("Kuendigungsregel")
        fuelleVorlagenfelder(betrag: "8,00", in: app)
        app.buttons["regeln.anlage.speichern"].tap()

        XCTAssertTrue(app.element(dasEnthaelt: "Kuendigungsregel").waitForExistence(timeout: 3))
        app.element(dasEnthaelt: "Kuendigungsregel").tap()

        let kuendigen = app.buttons["regeln.detail.kuendigen.schaltflaeche"]
        scrolleBisSichtbar(kuendigen, in: app)
        XCTAssertTrue(kuendigen.waitForExistence(timeout: 3))
        kuendigen.tap()

        XCTAssertTrue(
            app.staticTexts["regeln.detail.kuendigen.hinweis"].waitForExistence(timeout: 2),
            "Vor der Bestätigung muss ein Warnhinweis sichtbar sein (Entscheidung 8/11)."
        )
        let kuendigenBestaetigen = app.buttons["regeln.detail.kuendigen.bestaetigen"]
        scrolleBisSichtbar(kuendigenBestaetigen, in: app)
        XCTAssertTrue(kuendigenBestaetigen.waitForExistence(timeout: 2))
        kuendigenBestaetigen.tap()

        XCTAssertTrue(
            app.element(dasEnthaelt: "Gekündigt").waitForExistence(timeout: 3),
            "Der Status muss nach dem Kündigen als „Gekündigt“ angezeigt werden."
        )

        app.navigationBars.buttons.firstMatch.tap()
        XCTAssertTrue(app.staticTexts["Gekündigt"].waitForExistence(timeout: 3))
    }

    // MARK: - Vorgang 4: Rhythmus ändern mit Pflichtvorschau

    @MainActor
    func testRhythmusAendernZeigtErsteNeueFaelligkeitVorBestaetigung() throws {
        let app = starteAppNachEinrichtung()
        oeffneRegeln(app)
        oeffneNeueRegel(app)

        let nameFeld = app.textFields["regeln.anlage.name"]
        XCTAssertTrue(nameFeld.waitForExistence(timeout: 3))
        nameFeld.tap()
        nameFeld.typeText("Rhythmusregel")
        fuelleVorlagenfelder(betrag: "15,00", in: app)
        app.buttons["regeln.anlage.speichern"].tap()

        XCTAssertTrue(app.element(dasEnthaelt: "Rhythmusregel").waitForExistence(timeout: 3))
        app.element(dasEnthaelt: "Rhythmusregel").tap()

        let rhythmusAendern = app.buttons["regeln.detail.rhythmus_aendern.schaltflaeche"]
        scrolleBisSichtbar(rhythmusAendern, in: app)
        XCTAssertTrue(rhythmusAendern.waitForExistence(timeout: 3))
        rhythmusAendern.tap()

        // Der Stichtag muss > wirksamAb der offenen Version liegen (`RegelRhythmusAendernAnsicht`s
        // eigene Untergrenze) – die Regel wurde soeben mit startdatum = heute angelegt, der
        // vorbelegte Stichtag (ebenfalls heute) erfüllt „> wirksamAb" deshalb noch nicht.
        waehleTag15DesNaechstenMonats(in: app)

        let vorschauFaelligkeit = app.descendants(matching: .any)["regeln.aendern.vorschau.erste_faelligkeit"]
        scrolleBisSichtbar(vorschauFaelligkeit, in: app)
        XCTAssertTrue(
            vorschauFaelligkeit.waitForExistence(timeout: 2),
            "Die erste neue Fälligkeit muss vor dem Bestätigen sichtbar sein (Invariante 3)."
        )

        let speichern = app.buttons["regeln.aendern.rhythmus.speichern"]
        scrolleBisSichtbar(speichern, in: app)
        XCTAssertTrue(speichern.waitForExistence(timeout: 3))
        XCTAssertTrue(speichern.isEnabled)
        speichern.tap()

        XCTAssertTrue(
            app.navigationBars.staticTexts.element(boundBy: 0).waitForExistence(timeout: 3),
            "Nach dem Speichern muss die Detailansicht wieder sichtbar sein."
        )
    }

    // MARK: - Vorgang 3: Inhalt ändern (Opus-Review-Befund B-4)

    @MainActor
    func testInhaltAendernAendertBetragUndLaesstFaelligkeitsdatenUnveraendert() throws {
        let app = starteAppNachEinrichtung()
        oeffneRegeln(app)
        oeffneNeueRegel(app)

        let nameFeld = app.textFields["regeln.anlage.name"]
        XCTAssertTrue(nameFeld.waitForExistence(timeout: 3))
        nameFeld.tap()
        nameFeld.typeText("Inhaltsregel")
        fuelleVorlagenfelder(betrag: "10,00", in: app)
        app.buttons["regeln.anlage.speichern"].tap()

        XCTAssertTrue(app.element(dasEnthaelt: "Inhaltsregel").waitForExistence(timeout: 3))
        app.element(dasEnthaelt: "Inhaltsregel").tap()

        let vorschauZeile = app.descendants(matching: .any)["regeln.detail.vorschau.zeile"].firstMatch
        scrolleBisSichtbar(vorschauZeile, in: app)
        XCTAssertTrue(vorschauZeile.waitForExistence(timeout: 3))
        let faelligkeitVorher = vorschauZeile.label

        let inhaltAendern = app.buttons["regeln.detail.inhalt_aendern.schaltflaeche"]
        scrolleNachObenBisSichtbar(inhaltAendern, in: app)
        XCTAssertTrue(inhaltAendern.waitForExistence(timeout: 3))
        inhaltAendern.tap()

        ersetzeBetrag("25,00", in: app)

        let speichern = app.buttons["regeln.aendern.inhalt.speichern"]
        XCTAssertTrue(speichern.waitForExistence(timeout: 2))
        XCTAssertTrue(
            speichern.isEnabled,
            "Der vorbelegte Stichtag muss bereits gültig sein (Opus-Review-Befund N-2)."
        )
        speichern.tap()

        XCTAssertTrue(
            app.element(dasEnthaelt: "25,00").waitForExistence(timeout: 3),
            "Der geänderte Betrag muss nach dem Speichern in der Detailansicht sichtbar sein."
        )

        let vorschauZeileNachher = app.descendants(matching: .any)["regeln.detail.vorschau.zeile"].firstMatch
        scrolleBisSichtbar(vorschauZeileNachher, in: app)
        XCTAssertTrue(vorschauZeileNachher.waitForExistence(timeout: 3))
        XCTAssertEqual(
            vorschauZeileNachher.label, faelligkeitVorher,
            "Eine reine Inhaltsänderung darf den Zeitplan/die Fälligkeitsdaten nicht verändern (ADR-005 §4.3)."
        )
    }

    // MARK: - Pausieren → Fortsetzen (Opus-Review-Befund B-1/B-4)

    @MainActor
    func testPausierenGefolgtVonFortsetzenBleibtNachErneutemLadenLadefaehig() throws {
        let app = starteAppNachEinrichtung()
        oeffneRegeln(app)
        oeffneNeueRegel(app)

        let nameFeld = app.textFields["regeln.anlage.name"]
        XCTAssertTrue(nameFeld.waitForExistence(timeout: 3))
        nameFeld.tap()
        nameFeld.typeText("Pausierfortsetzregel")
        fuelleVorlagenfelder(betrag: "7,00", in: app)
        app.buttons["regeln.anlage.speichern"].tap()

        XCTAssertTrue(app.element(dasEnthaelt: "Pausierfortsetzregel").waitForExistence(timeout: 3))
        app.element(dasEnthaelt: "Pausierfortsetzregel").tap()

        let pausieren = app.buttons["regeln.detail.pausieren.schaltflaeche"]
        scrolleBisSichtbar(pausieren, in: app)
        XCTAssertTrue(pausieren.waitForExistence(timeout: 3))
        pausieren.tap()

        let pauseBestaetigen = app.buttons["regeln.detail.pause.bestaetigen"]
        scrolleBisSichtbar(pauseBestaetigen, in: app)
        XCTAssertTrue(pauseBestaetigen.waitForExistence(timeout: 3))
        pauseBestaetigen.tap()

        XCTAssertTrue(
            app.element(dasEnthaelt: "Pausiert").waitForExistence(timeout: 3),
            "Der Status muss nach dem Pausieren als „Pausiert“ angezeigt werden."
        )

        let fortsetzen = app.buttons["regeln.detail.fortsetzen.schaltflaeche"]
        scrolleBisSichtbar(fortsetzen, in: app)
        XCTAssertTrue(fortsetzen.waitForExistence(timeout: 3))
        fortsetzen.tap()

        // Untergrenze ist `offenePause.von + 1 Tag`; die offene Pause wurde soeben mit `von = heute`
        // angelegt (Opus-Review-Befund B-3), ein künftiges Datum ist daher immer gültig.
        waehleTag15DesNaechstenMonats(in: app)

        let fortsetzenBestaetigen = app.buttons["regeln.detail.fortsetzen.bestaetigen"]
        scrolleBisSichtbar(fortsetzenBestaetigen, in: app)
        XCTAssertTrue(fortsetzenBestaetigen.waitForExistence(timeout: 3))
        fortsetzenBestaetigen.tap()

        XCTAssertFalse(
            app.alerts.firstMatch.waitForExistence(timeout: 1),
            "Ein gültiges Fortsetzungsdatum darf keinen Fehler auslösen (Regressionsschutz für Opus-Review-Befund B-1)."
        )

        // Persistenznachweis (Opus-Review-Befund B-1): eine zuvor ungültig persistierbare Pause hätte
        // jeden künftigen Ladevorgang dieser Ansicht mit einem Fehler abgebrochen
        // (`WiederholungspauseMapping.domaene(_:)` verwendet den validierenden Init) – erneutes
        // Verlassen und Laden muss deshalb weiterhin fehlerfrei funktionieren.
        app.navigationBars.buttons.firstMatch.tap()
        let zeileErneut = app.element(dasEnthaelt: "Pausierfortsetzregel")
        XCTAssertTrue(zeileErneut.waitForExistence(timeout: 3))
        zeileErneut.tap()

        XCTAssertTrue(
            app.element(dasEnthaelt: "Pausiert").waitForExistence(timeout: 3),
            "Die Regel muss nach erneutem Laden weiterhin korrekt anzeigbar sein und ihren Status behalten."
        )
    }

    // MARK: - Entscheidung 15: Wirkung von „vergangene Termine nacherzeugen"

    @MainActor
    func testVergangeneTermineNacherzeugenErstelltTatsaechlichAusgabenInDerVergangenheit() throws {
        let app = starteAppNachEinrichtung()
        oeffneRegeln(app)
        oeffneNeueRegel(app)

        let nameFeld = app.textFields["regeln.anlage.name"]
        XCTAssertTrue(nameFeld.waitForExistence(timeout: 3))
        nameFeld.tap()
        nameFeld.typeText("Nacherzeugungsregel")

        waehleTag15DesVormonats(in: app)
        let vergangeneNacherzeugen = app.buttons["regeln.anlage.f16.vergangene_nacherzeugen"]
        XCTAssertTrue(vergangeneNacherzeugen.waitForExistence(timeout: 2))
        vergangeneNacherzeugen.tap()

        fuelleVorlagenfelder(betrag: "31,17", in: app)
        app.buttons["regeln.anlage.speichern"].tap()

        XCTAssertTrue(app.element(dasEnthaelt: "Nacherzeugungsregel").waitForExistence(timeout: 3))

        let ausgabenTab = app.tabBars.buttons["Ausgaben"]
        XCTAssertTrue(ausgabenTab.waitForExistence(timeout: 3))
        ausgabenTab.tap()

        XCTAssertTrue(
            app.element(dasEnthaelt: "31,17").waitForExistence(timeout: 3),
            "„Vergangene Termine nacherzeugen“ muss tatsächlich eine Ausgabe für den vergangenen fälligen Termin erzeugen, nicht nur die Regel anlegen (Entscheidung 15)."
        )
    }

    // MARK: - Vorgang 5 & 6: Einzelinstanz bearbeiten (F-14) und Termin überspringen (F-15)
    // Nutzt die bereits fällige Beispielserie aus P7 (UI_TESTS_WIEDERHOLUNG_FAELLIGE_SERIE).

    @MainActor
    func testEinzelinstanzBearbeitenZeigtWiederkehrendHinweis() throws {
        let app = XCUIApplication()
        app.launchEnvironment["UI_TESTS_IN_MEMORY_SPEICHER"] = "1"
        // Wie alle fachfremden UI-Tests (`starteAppFrisch`-Vorgabe): Diese Tests prüfen die
        // Regelverwaltung, nicht den Erfassungsfokus (D-5) – ohne diese Variable öffnet das
        // automatisch fokussierte Betragsfeld die Tastatur und beeinträchtigt die nachfolgende
        // Navigation/Scroll-Interaktion.
        app.launchEnvironment["UI_TESTS_AUTOFOKUS_DEAKTIVIERT"] = "1"
        app.launchEnvironment["UI_TESTS_WIEDERHOLUNG_FAELLIGE_SERIE"] = "1"
        app.launch()

        let ausgabenTab = app.tabBars.buttons["Ausgaben"]
        XCTAssertTrue(ausgabenTab.waitForExistence(timeout: 3))
        ausgabenTab.tap()

        let zeile = app.element(dasEnthaelt: "9,99")
        XCTAssertTrue(zeile.waitForExistence(timeout: 5))
        zeile.tap()

        XCTAssertTrue(
            app.staticTexts["erfassung.detail.wiederkehrend_hinweis"].waitForExistence(timeout: 3),
            "Eine wiederkehrend erzeugte Ausgabe muss beim Bearbeiten als solche kenntlich sein (Kapitel 4)."
        )

        let notizFeld = app.textFields["erfassung.detail.notiz"]
        scrolleBisSichtbar(notizFeld, in: app)
        XCTAssertTrue(notizFeld.waitForExistence(timeout: 2))
        notizFeld.tap()
        notizFeld.typeText("Einzelausnahme")
        app.buttons["erfassung.detail.speichern"].tap()

        XCTAssertTrue(
            app.element(dasEnthaelt: "9,99").waitForExistence(timeout: 3),
            "Die bearbeitete Ausgabe muss weiterhin in der Liste sichtbar bleiben."
        )

        // Persistenznachweis über die Liste statt nur über das noch offene Formular (Opus-Review-Befund
        // B-4): der Eintrag wird nach dem Speichern über die Liste erneut geöffnet – eine frische
        // Formularinstanz statt des lokalen Zustands direkt nach dem Tippen.
        app.element(dasEnthaelt: "9,99").tap()
        let notizFeldErneut = app.textFields["erfassung.detail.notiz"]
        scrolleBisSichtbar(notizFeldErneut, in: app)
        XCTAssertTrue(notizFeldErneut.waitForExistence(timeout: 3))
        XCTAssertEqual(
            notizFeldErneut.value as? String, "Einzelausnahme",
            "Die Notiz muss tatsächlich persistiert worden sein, nicht nur lokal im Formular gestanden haben."
        )
    }

    @MainActor
    func testKuenftigenTerminUeberspringenBleibtDauerhaftSichtbar() throws {
        let app = XCUIApplication()
        app.launchEnvironment["UI_TESTS_IN_MEMORY_SPEICHER"] = "1"
        // Wie alle fachfremden UI-Tests (`starteAppFrisch`-Vorgabe): Diese Tests prüfen die
        // Regelverwaltung, nicht den Erfassungsfokus (D-5) – ohne diese Variable öffnet das
        // automatisch fokussierte Betragsfeld die Tastatur und beeinträchtigt die nachfolgende
        // Navigation/Scroll-Interaktion.
        app.launchEnvironment["UI_TESTS_AUTOFOKUS_DEAKTIVIERT"] = "1"
        app.launchEnvironment["UI_TESTS_WIEDERHOLUNG_FAELLIGE_SERIE"] = "1"
        app.launch()

        oeffneRegeln(app)
        let zeile = app.element(dasEnthaelt: "UI-Test-Serie")
        XCTAssertTrue(zeile.waitForExistence(timeout: 5))
        zeile.tap()

        let ueberspringenButtons = app.buttons.matching(identifier: "regeln.detail.vorschau.ueberspringen")
        scrolleBisSichtbar(ueberspringenButtons.firstMatch, in: app)
        XCTAssertTrue(ueberspringenButtons.firstMatch.waitForExistence(timeout: 3))
        ueberspringenButtons.firstMatch.tap()

        XCTAssertTrue(
            app.staticTexts["regeln.ueberspringen.hinweis"].waitForExistence(timeout: 2),
            "Vor der Bestätigung muss ein Warnhinweis sichtbar sein (Entscheidung 8/11)."
        )
        app.buttons["regeln.ueberspringen.bestaetigen"].tap()

        // Sichtbar im dauerhaften Abschnitt „Übersprungene Termine" (Entscheidung 13) – Persistenznachweis
        // über ein erneutes Laden: Detailansicht verlassen und erneut öffnen.
        let uebersprungeneZeile = app.descendants(matching: .any)["regeln.detail.uebersprungen.zeile"]
        scrolleBisSichtbar(uebersprungeneZeile, in: app)
        XCTAssertTrue(uebersprungeneZeile.waitForExistence(timeout: 3))

        app.navigationBars.buttons.firstMatch.tap()
        let zeileErneut = app.element(dasEnthaelt: "UI-Test-Serie")
        XCTAssertTrue(zeileErneut.waitForExistence(timeout: 3))
        zeileErneut.tap()

        let uebersprungeneZeileErneut = app.descendants(matching: .any)["regeln.detail.uebersprungen.zeile"]
        scrolleBisSichtbar(uebersprungeneZeileErneut, in: app)
        XCTAssertTrue(
            uebersprungeneZeileErneut.waitForExistence(timeout: 3),
            "Der übersprungene Termin muss nach erneutem Laden weiterhin sichtbar sein (Persistenznachweis, Entscheidung 13)."
        )
    }

    // MARK: - Entscheidung 14: Nicht nacherzeugte Termine

    @MainActor
    func testNichtNacherzeugteTermineWerdenAusgewiesen() throws {
        let app = XCUIApplication()
        app.launchEnvironment["UI_TESTS_IN_MEMORY_SPEICHER"] = "1"
        // Wie alle fachfremden UI-Tests (`starteAppFrisch`-Vorgabe): Diese Tests prüfen die
        // Regelverwaltung, nicht den Erfassungsfokus (D-5) – ohne diese Variable öffnet das
        // automatisch fokussierte Betragsfeld die Tastatur und beeinträchtigt die nachfolgende
        // Navigation/Scroll-Interaktion.
        app.launchEnvironment["UI_TESTS_AUTOFOKUS_DEAKTIVIERT"] = "1"
        app.launchEnvironment["UI_TESTS_WIEDERHOLUNG_FAELLIGE_SERIE"] = "1"
        app.launch()

        oeffneRegeln(app)
        oeffneNeueRegel(app)

        let nameFeld = app.textFields["regeln.anlage.name"]
        XCTAssertTrue(nameFeld.waitForExistence(timeout: 3))
        nameFeld.tap()
        nameFeld.typeText("Nachtragsregel")

        waehleTag15DesVormonats(in: app)
        let nurAbHeute = app.buttons["regeln.anlage.f16.nur_ab_heute"]
        XCTAssertTrue(nurAbHeute.waitForExistence(timeout: 2))
        nurAbHeute.tap()

        fuelleVorlagenfelder(betrag: "9,00", in: app)
        app.buttons["regeln.anlage.speichern"].tap()

        XCTAssertTrue(app.element(dasEnthaelt: "Nachtragsregel").waitForExistence(timeout: 3))
        app.element(dasEnthaelt: "Nachtragsregel").tap()

        let nichtNacherzeugtZeile = app.descendants(matching: .any)["regeln.detail.nicht_nacherzeugt.zeile"]
        scrolleBisSichtbar(nichtNacherzeugtZeile, in: app)
        XCTAssertTrue(
            nichtNacherzeugtZeile.waitForExistence(timeout: 3),
            "Bei „nur ab heute erzeugen“ mit vergangenem Startdatum muss der Abschnitt „Nicht nacherzeugte Termine“ erscheinen."
        )
    }

    // MARK: - Manuelle Auslösung

    @MainActor
    func testJetztAktualisierenZeigtErgebnis() throws {
        let app = starteAppNachEinrichtung()
        oeffneRegeln(app)

        let aktualisieren = app.buttons["regeln.jetzt_aktualisieren.schaltflaeche"]
        XCTAssertTrue(aktualisieren.waitForExistence(timeout: 3))
        aktualisieren.tap()

        XCTAssertTrue(
            app.staticTexts["Keine neuen Termine fällig."].waitForExistence(timeout: 3)
                || app.element(dasEnthaelt: "neue Ausgaben erzeugt").waitForExistence(timeout: 1),
            "Die manuelle Auslösung muss ein Ergebnis anzeigen (Entscheidung 9)."
        )
    }
}
