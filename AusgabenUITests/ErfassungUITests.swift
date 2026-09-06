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

    // MARK: - B-5 (P9.1 Stopp E, Gerätebefund): Tastaturfalle in der leeren Schnellerfassung

    /// Regressionstest zu Befund B-5: Am Gerät gemeldet (Schritt 11 Phase 2) – das Dezimal-Tastenfeld
    /// hat bei leerem Betragsfeld weder eine „Fertig"-Taste noch lässt es sich durch Herunterwischen
    /// oder Antippen daneben schließen; ohne eine tatsächliche Eingabe war ein Verlassen der Erfassung
    /// nicht möglich. Behoben durch eine eigene „Fertig"-Schaltfläche in der **Navigationsleiste**
    /// (`erfassung.betrag.tastatur_fertig`), die ausschließlich den Fokus zurücksetzt – keine Eingabe
    /// wird verändert, keine Ausgabe entsteht. Der initiale Autofokus (G-3, `mitAutofokus: true`)
    /// bleibt dabei unverändert bestehen.
    ///
    /// Der erste Lösungsversuch, eine Tastatur-Werkzeugleiste (`.toolbar(placement: .keyboard)`),
    /// scheiterte genau an diesem Fall: Bei programmgesteuertem Fokus aus dem Autofokus-`.task` baute
    /// SwiftUI die Leiste gar nicht erst auf (Dezimaltastatur vollständig vorhanden, Zubehörbereich
    /// `inputView` leer), sodass der Ausstieg im gemeldeten Szenario nicht existierte.
    ///
    /// **Nachweisgrenze:** Dieser Test belegt den Zustandsübergang – Ausstieg vorhanden, Tastatur
    /// danach geschlossen, Betrag unverändert, keine Ausgabe angelegt, „Weitere Details" weiterhin
    /// gesperrt. Dass sich die Dezimaltastatur am echten Gerät nicht auch anders schließen ließe, kann
    /// er nicht zeigen; die abschließende Bestätigung am Gerät bleibt Teil von G-3/G-4.
    @MainActor
    func testTastaturLaesstSichBeiLeeremBetragOhneEingabeUndOhneSpeichernSchliessen() throws {
        let app = starteAppNachEinrichtung(mitAutofokus: true)

        let betragFeld = app.textFields["erfassung.betrag"]
        XCTAssertTrue(betragFeld.waitForExistence(timeout: 3))
        // Ein leeres SwiftUI-`TextField` liefert über XCUITest den Platzhaltertext als `.value`
        // (kein leerer String) – der eigentliche Nachweis „keine Eingabe erfolgt“ ist deshalb der
        // Wertvergleich vor/nach dem Tippen auf „Fertig“, nicht ein Vergleich gegen `""`.
        let wertVorFertig = betragFeld.value as? String

        let fertigTaste = app.buttons["erfassung.betrag.tastatur_fertig"]
        XCTAssertTrue(
            fertigTaste.waitForExistence(timeout: 2),
            "Bei fokussiertem, leerem Betragsfeld muss ein bedienbarer Ausstieg über die Tastatur existieren."
        )
        fertigTaste.tap()

        XCTAssertFalse(
            app.buttons["erfassung.betrag.tastatur_fertig"].exists,
            "Nach dem Tippen auf „Fertig“ muss die Tastatur geschlossen sein (kein fokussiertes Feld mehr)."
        )
        XCTAssertEqual(
            betragFeld.value as? String, wertVorFertig,
            "Das Schließen der Tastatur darf keine Eingabe im Betragsfeld hinterlassen."
        )
        XCTAssertFalse(
            app.descendants(matching: .any)["erfassung.rueckgaengig.hinweis"].exists,
            "Das Schließen der Tastatur darf keine Ausgabe anlegen."
        )
        XCTAssertFalse(
            app.buttons["erfassung.weitere_details"].isEnabled,
            "Ohne gültigen Betrag muss „Weitere Details“ weiterhin gesperrt bleiben."
        )
    }

    // MARK: - B-6 (P9.1 Stopp E, Nachbesserung): Platzgrenze bei sichtbarer Händlerzeile und Tastatur

    /// Regressionstest zu Befund B-6: Sobald die Händlerzeile (E-12) sichtbar ist und die
    /// Betrags-Tastatur weiterhin geöffnet bleibt, lag „Weitere Details“ zuvor unerreichbar hinter
    /// der Tastatur – eine dokumentierte Platzgrenze dieses Bildschirms
    /// (`docs/reviews/p9-1-stopp-e-codex-nachbesserung.md`). Der B-5-Ausstieg über „Fertig“ schließt
    /// zwar die Tastatur, ersetzt aber keine grundsätzlich bedienbare kleine Bildschirmhöhe. Dieser
    /// Test prüft deshalb ausdrücklich den *anderen*, davon unabhängigen Bedienweg: Bei weiterhin
    /// geöffneter Tastatur zur Schaltfläche scrollen und sie antippen – ohne vorher „Fertig“ zu
    /// verwenden (das wäre B-5, nicht B-6) und ohne auf ein verdecktes Element zu tippen. Ergänzt
    /// `testTastaturLaesstSichBeiLeeremBetragOhneEingabeUndOhneSpeichernSchliessen` (B-5), die den
    /// bewussten Tastaturausstieg selbst prüft.
    @MainActor
    func testWeitereDetailsBleibtBeiGeoeffneterTastaturUndSichtbarerHaendlerzeileErreichbar() throws {
        let app = starteAppNachEinrichtung()
        legeHaendlerMitStandardkategorieAn(name: "Rewe", standardkategorie: "Lebensmittel", in: app)

        let betragFeld = app.textFields["erfassung.betrag"]
        XCTAssertTrue(betragFeld.waitForExistence(timeout: 3))
        betragFeld.tap()
        betragFeld.typeText("9,90")

        XCTAssertTrue(
            app.descendants(matching: .any)["erfassung.haendler.titel"].waitForExistence(timeout: 3),
            "Die Händlerzeile muss sichtbar sein – nur dann tritt die B-6-Platzgrenze überhaupt auf."
        )
        XCTAssertTrue(
            app.buttons["erfassung.betrag.tastatur_fertig"].waitForExistence(timeout: 2),
            "Die Tastatur muss für diesen Nachweis geöffnet bleiben (B-5-Ausstieg vorhanden, aber ungenutzt)."
        )

        let weitereDetails = app.buttons["erfassung.weitere_details"]
        XCTAssertTrue(weitereDetails.waitForExistence(timeout: 2))
        XCTAssertFalse(
            weitereDetails.isHittable,
            "Vor dem Scrollen muss „Weitere Details“ tatsächlich hinter der geöffneten Tastatur liegen – "
                + "sonst prüft dieser Test nicht den gemeldeten B-6-Zustand."
        )

        // Der vorgesehene Bedienweg: Bei weiterhin offener Tastatur innerhalb des scrollbaren Inhalts
        // nach oben wischen, bis „Weitere Details“ oberhalb der Tastatur liegt.
        let inhalt = app.scrollViews["erfassung.inhalt.scroll"]
        XCTAssertTrue(inhalt.waitForExistence(timeout: 2))
        for _ in 0..<4 {
            if weitereDetails.isHittable { break }
            inhalt.swipeUp()
        }
        XCTAssertTrue(
            weitereDetails.isHittable,
            "„Weitere Details“ muss bei geöffneter Tastatur und sichtbarer Händlerzeile über Scrollen "
                + "erreichbar werden (B-6)."
        )
        XCTAssertTrue(
            app.buttons["erfassung.betrag.tastatur_fertig"].exists,
            "Das Scrollen selbst darf die Tastatur nicht schließen – „Fertig“ muss weiterhin vorhanden sein."
        )

        weitereDetails.tap()

        let kategoriePicker = app.descendants(matching: .any)["erfassung.detail.kategorie"]
        XCTAssertTrue(
            kategoriePicker.waitForExistence(timeout: 3),
            "Das Detailformular muss sich öffnen und mindestens den Kategorie-Picker zeigen."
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
        // Tastatur zuerst ausdrücklich über den B-5-Ausstieg schließen: Seit E-2 („Rewe" erhält aus dem
        // ersten Beleg eine Standardkategorie) erscheint hier die Händlerzeile (E-12). Damit
        // überschreitet der Inhalt der Erfassung die bei eingeblendeter Tastatur verbleibende Höhe, und
        // „Weitere Details" liegt hinter der Tastatur – ein Tipp darauf träfe die Tastatur statt der
        // Schaltfläche (belegt im `.xcresult` der Stopp-E-Nachbesserung). Das ist eine bestehende
        // Layoutgrenze dieses Bildschirms (Folgearbeit, siehe
        // `docs/reviews/p9-1-stopp-e-codex-nachbesserung.md`), keine Abschwächung dieser Prüfung: Der
        // reale Bedienweg ist genau dieser. Die fachliche Aussage des Tests (K12) bleibt unverändert.
        let tastaturFertig = app.buttons["erfassung.betrag.tastatur_fertig"]
        XCTAssertTrue(
            tastaturFertig.waitForExistence(timeout: 2),
            "Bei fokussiertem Betragsfeld muss der Tastaturausstieg „Fertig“ verfügbar sein (B-5)."
        )
        tastaturFertig.tap()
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

        // Dieselbe Eingrenzung wie in `ErfassungDetailUITests.testHaendlerVorschlagWirdBewusstUebernommen`:
        // Seit E-2 (Befund B-1) erhält „Rewe" aus dem ersten Beleg eine Standardkategorie und erscheint
        // dadurch zusätzlich als Händler-Schnellzugriff (`erfassung.schnellhaendler.…`) auf dem
        // Erfassungsbildschirm hinter dem geöffneten Sheet – `app.buttons["Rewe"]` war deshalb nicht mehr
        // eindeutig (belegt in
        // `docs/reviews/p9-1-stopp-e-nachtrag-logs/07-ui-suiten-erfassung-vollstaendig.log`: „Multiple
        // matching elements found"). Erst strukturell auf die Vorschlagselemente des Detailformulars
        // eingrenzen, dann innerhalb dieser über das Label – bewusst kein `firstMatch` auf der globalen
        // Label-Abfrage, damit der Test Schnellzugriff und Vorschlag weiterhin unterscheidet.
        let vorschlagRewe = app.buttons
            .matching(identifier: "erfassung.detail.haendler.vorschlag")
            .matching(NSPredicate(format: "label == %@", "Rewe"))
            .element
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

    // MARK: - P9.1 Schritt 9: Händler-Schnellzugriffe (E-12, S-3)

    /// Legt über die Verwaltung einen Händler mit gesetzter Standardkategorie an – die
    /// Voraussetzung, um als Schnellzugriffs-Kandidat zu gelten (I-2) – und kehrt anschließend zum
    /// Erfassungsreiter zurück.
    @MainActor
    private func legeHaendlerMitStandardkategorieAn(name: String, standardkategorie: String, in app: XCUIApplication) {
        let verwaltungTab = app.tabBars.buttons["Verwaltung"]
        XCTAssertTrue(verwaltungTab.waitForExistence(timeout: 3))
        verwaltungTab.tap()
        XCTAssertTrue(app.descendants(matching: .any)["verwaltung.liste"].waitForExistence(timeout: 3))

        let neuButton = app.buttons["verwaltung.haendler.neu.schaltflaeche"]
        for _ in 0..<4 {
            if neuButton.waitForExistence(timeout: 1) { break }
            app.swipeUp()
        }
        XCTAssertTrue(neuButton.waitForExistence(timeout: 1))
        neuButton.tap()

        let nameFeld = app.textFields["stammdaten.formular.name"]
        XCTAssertTrue(nameFeld.waitForExistence(timeout: 2))
        nameFeld.tap()
        nameFeld.typeText(name)

        let kategorieEintrag = app.element(mitText: standardkategorie)
        XCTAssertTrue(kategorieEintrag.waitForExistence(timeout: 5), "Die Standardkategorie muss auswählbar sein.")
        kategorieEintrag.tap()

        app.buttons["stammdaten.formular.speichern"].tap()
        XCTAssertTrue(app.element(mitText: name).waitForExistence(timeout: 3))

        let erfassungTab = app.tabBars.buttons["Erfassung"]
        XCTAssertTrue(erfassungTab.waitForExistence(timeout: 3))
        erfassungTab.tap()
    }

    @MainActor
    private func schnellkategorieButtonAnzahl(_ app: XCUIApplication) -> Int {
        app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "erfassung.schnellkategorie.")).count
    }

    /// T-37: Ein Händler mit Standardkategorie erscheint als Schnellzugriff; ein bewusster Tap
    /// speichert in genau einer Ausgabe den eingegebenen Betrag, das heutige Datum, den angetippten
    /// Händler, dessen aktuelle Standardkategorie und die wirksame Standard-Zahlungsquelle
    /// („Bar“ auf einer frischen Installation, E-10).
    @MainActor
    func testHaendlerSchnellzugriffErscheintUndSpeichertHaendlerKategorieUndStandardquelle() throws {
        let app = starteAppNachEinrichtung()
        legeHaendlerMitStandardkategorieAn(name: "Rewe", standardkategorie: "Lebensmittel", in: app)

        let betragFeld = app.textFields["erfassung.betrag"]
        XCTAssertTrue(betragFeld.waitForExistence(timeout: 3))
        betragFeld.tap()
        betragFeld.typeText("15,50")

        XCTAssertTrue(
            app.descendants(matching: .any)["erfassung.haendler.titel"].waitForExistence(timeout: 3),
            "Die Händlerzeile muss mit eigener Beschriftung erscheinen, sobald ein Kandidat existiert."
        )
        let reweSchnellzugriff = app.element(mitText: "Rewe")
        XCTAssertTrue(reweSchnellzugriff.waitForExistence(timeout: 2))
        reweSchnellzugriff.tap()

        XCTAssertTrue(
            app.descendants(matching: .any)["erfassung.rueckgaengig.hinweis"].waitForExistence(timeout: 2),
            "Nach dem Speichern muss kurzzeitig eine Rückgängig-Möglichkeit erscheinen."
        )

        let ausgabenTab = app.tabBars.buttons["Ausgaben"]
        XCTAssertTrue(ausgabenTab.waitForExistence(timeout: 2))
        ausgabenTab.tap()

        let zeilen = app.descendants(matching: .any).matching(identifier: "ausgabenliste.zeile")
        XCTAssertTrue(zeilen.firstMatch.waitForExistence(timeout: 3))
        XCTAssertEqual(
            zeilen.count, 1,
            "Ein einziger Tap auf den Händler-Schnellzugriff darf genau eine Ausgabe anlegen, keine zweite."
        )
        zeilen.firstMatch.tap()

        let kategoriePicker = app.descendants(matching: .any)["erfassung.detail.kategorie"]
        XCTAssertTrue(kategoriePicker.waitForExistence(timeout: 3))
        XCTAssertTrue(
            kategoriePicker.staticTexts["Lebensmittel"].waitForExistence(timeout: 2),
            "Die Ausgabe muss die Standardkategorie des angetippten Händlers tragen."
        )

        let haendlerFeld = app.textFields["erfassung.detail.haendler"]
        XCTAssertTrue(haendlerFeld.waitForExistence(timeout: 2))
        XCTAssertEqual(
            haendlerFeld.value as? String, "Rewe",
            "Die Ausgabe muss dem angetippten Händler zugeordnet sein."
        )

        let zahlungsquellePicker = app.descendants(matching: .any)["erfassung.detail.zahlungsquelle"]
        XCTAssertTrue(zahlungsquellePicker.waitForExistence(timeout: 2))
        XCTAssertTrue(
            zahlungsquellePicker.label.contains("Bar") || zahlungsquellePicker.value as? String == "Bar",
            "Die wirksame Standard-Zahlungsquelle „Bar“ muss vorbelegt sein, gefunden: "
                + "\(zahlungsquellePicker.label) / \(String(describing: zahlungsquellePicker.value))"
        )
    }

    /// E-12: Die bis zu acht Kategorie-Schnellaktionen bleiben unverändert, auch wenn zusätzlich eine
    /// Händlerzeile mit eigenen Plätzen erscheint – beide Abschnitte konkurrieren nicht um Platz.
    /// Vergleicht die Trefferzahl relativ (mit/ohne Händlerzeile) statt gegen eine hartkodierte
    /// absolute Zahl (siehe `SicherungImportUITests` zur Begründung dieses Musters).
    @MainActor
    func testHaendlerzeileVerdraengtKategorieSchnellaktionenNicht() throws {
        let baseline = starteAppNachEinrichtung()
        let betragBaseline = baseline.textFields["erfassung.betrag"]
        XCTAssertTrue(betragBaseline.waitForExistence(timeout: 3))
        betragBaseline.tap()
        betragBaseline.typeText("5,00")
        XCTAssertTrue(baseline.element(mitText: "Lebensmittel").waitForExistence(timeout: 2))
        let anzahlOhneHaendler = schnellkategorieButtonAnzahl(baseline)
        XCTAssertGreaterThan(anzahlOhneHaendler, 0, "Ohne Händler müssen weiterhin Kategorie-Schnellaktionen erscheinen.")
        baseline.terminate()

        let app = starteAppNachEinrichtung()
        legeHaendlerMitStandardkategorieAn(name: "Rewe", standardkategorie: "Lebensmittel", in: app)

        let betragFeld = app.textFields["erfassung.betrag"]
        XCTAssertTrue(betragFeld.waitForExistence(timeout: 3))
        betragFeld.tap()
        betragFeld.typeText("5,00")

        XCTAssertTrue(app.descendants(matching: .any)["erfassung.haendler.titel"].waitForExistence(timeout: 3))
        XCTAssertTrue(app.element(mitText: "Rewe").waitForExistence(timeout: 2))

        let anzahlMitHaendler = schnellkategorieButtonAnzahl(app)
        XCTAssertEqual(
            anzahlMitHaendler, anzahlOhneHaendler,
            "Die Händlerzeile darf die Anzahl der Kategorie-Schnellaktionen weder verringern noch mit ihr "
                + "um Plätze konkurrieren (E-12)."
        )
    }

    /// K12-Regressionsschutz für die neue Händlerzeile: Ein Tap auf eine Kategorie-Schnellaktion darf
    /// trotz sichtbarer Händlerzeile keinen Händler zuordnen – nur ein bewusster Tap auf den
    /// Händler-Schnellzugriff selbst tut das (I-3).
    @MainActor
    func testKategorieSchnellaktionSetztKeinenHaendlerTrotzSichtbarerHaendlerzeile() throws {
        let app = starteAppNachEinrichtung()
        legeHaendlerMitStandardkategorieAn(name: "Rewe", standardkategorie: "Lebensmittel", in: app)

        let betragFeld = app.textFields["erfassung.betrag"]
        XCTAssertTrue(betragFeld.waitForExistence(timeout: 3))
        betragFeld.tap()
        betragFeld.typeText("3,50")
        XCTAssertTrue(app.descendants(matching: .any)["erfassung.haendler.titel"].waitForExistence(timeout: 3))

        app.element(mitText: "Lebensmittel").tap()
        XCTAssertTrue(app.descendants(matching: .any)["erfassung.rueckgaengig.hinweis"].waitForExistence(timeout: 2))

        let ausgabenTab = app.tabBars.buttons["Ausgaben"]
        XCTAssertTrue(ausgabenTab.waitForExistence(timeout: 2))
        ausgabenTab.tap()
        let zeile = app.descendants(matching: .any)["ausgabenliste.zeile"]
        XCTAssertTrue(zeile.waitForExistence(timeout: 3))
        zeile.tap()

        let haendlerFeld = app.textFields["erfassung.detail.haendler"]
        XCTAssertTrue(haendlerFeld.waitForExistence(timeout: 2))
        XCTAssertNotEqual(
            haendlerFeld.value as? String, "Rewe",
            "Eine Kategorie-Schnellaktion darf keinen Händler zuordnen, selbst wenn eine Händlerzeile "
                + "sichtbar ist – nur ein Tap auf den Händler-Schnellzugriff selbst darf das."
        )
    }
}
