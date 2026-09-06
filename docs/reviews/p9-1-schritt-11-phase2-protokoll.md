# P9.1 Schritt 11, Phase 2 – Geräteprüfungsprotokoll

Laufendes Protokoll der interaktiven Gerätephase gemäß `docs/reviews/p9-1-schritt-11-kurzplan.md`,
Abschnitt 2. Jeder Eintrag trennt ausdrücklich:

- **Technische Ausführung** (was der Agent selbst geprüft/gebaut hat),
- **Gerätebeobachtung** (was der Benutzer am iPhone/in Xcode gesehen und ausdrücklich bestätigt hat),
- **Bewertung** (Einordnung anhand des Kurzplans, keine Vermischung mit Annahmen).

Rohlogs/Screenshots werden, soweit als Datei vorhanden, unter
`docs/reviews/p9-1-schritt-11-nachtrag-logs/` abgelegt und von hier aus verlinkt.

---

## 0. Ausgangslage (vor dem ersten Geräteschritt)

- Repository-Stand: `main` auf `57d6e3f` (P9.1 Schritt 11), Arbeitsbaum sauber; Zusatz-Worktree
  `.claude/worktrees/p9-fix-bundle` unverändert auf `d16a85c`.
- Bundle-ID `com.marlow.ausgaben` (App), `com.marlow.AusgabenTests`, `com.marlow.AusgabenUITests`
  unverändert in beiden Ständen. `DEVELOPMENT_TEAM` ausschließlich in der git-ignorierten
  `Konfiguration/Signing.local.xcconfig` (Inhalt nicht ausgegeben).
- Vom Benutzer mitgeteilt: App aktuell nicht auf dem iPhone installiert; nach früheren Tests bereits
  gelöscht. Kein alter, migrationsfähiger Bestand mehr vorhanden.

## 1. Stopp B – Einordnung (Fall B)

Siehe `p9-1-schritt-11-kurzplan.md`, Abschnitt 8 (dort ausführlich dokumentiert):

- **Bewertung:** Fall B nach Abschnitt 2.3 des Kurzplans. Stopp B ist **nicht mehr praktisch
  nachholbar** als echter Update-/Migrationsnachweis, da kein alter Bestand mehr existiert.
- **Kein bestandener Migrationstest wird behauptet.**
- Die bereits erfolgte, außerhalb dieses Plans liegende Löschung zählt **weder** als bestandener
  Stopp B **noch** als die für G-7 vorgesehene bewusste Löschung.
- **Ersatzabdeckung** (ausdrücklich als Ersatz gekennzeichnet, kein gleichwertiger Gerätenachweis):
  automatisierte Migrationstests T-18, T-18a, T-44, T-45, T-46 sowie der spätere G-9-Update-Nachweis.
- Endgültige Bewertung bleibt Stopp E vorbehalten.

## 2. Frische Installation

- **Gerätebeobachtung (Benutzer):** Build lief ohne Probleme; einmalige iOS-Vertrauensabfrage für das
  Entwicklerzertifikat („dem Entwickler Team wird nicht vertraut") ist die normale erstmalige
  Systemabfrage, kein Signing-Fehler; nach manueller Bestätigung in den iPhone-Einstellungen App
  gestartet. Kein Einrichtungsbildschirm; App öffnet direkt in der Erfassung mit fokussiertem
  Betragsfeld.
- **Bewertung:** Erster Geräte-Build erfolgreich (Voraussetzung für G-0 erfüllt). Kein
  Einrichtungsbildschirm entspricht dem seit Schritt 5/E-11 beabsichtigten Verhalten. Deckt sich
  inhaltlich mit dem für G-3 erwarteten Ergebnis; G-3 wird dennoch gesondert und mit explizitem
  Nachweis (Dezimaltastatur sichtbar) geprüft, nicht anhand dieser beiläufigen Beobachtung als
  bestanden gewertet.

## 3. G-0 (Signing-Regression)

- **Technische Ausführung (Agent):** `Konfiguration/Signing.local.xcconfig` temporär umbenannt (Inhalt
  nicht gelesen/ausgegeben). Simulator-Build (`xcodebuild … -destination 'platform=iOS
  Simulator,name=iPhone 17' build`) → `BUILD SUCCEEDED` mit „Sign to Run Locally". `bash
  scripts/pruefen.sh` → „Alle Prüfungen erfolgreich", inklusive des dort bereits vorhandenen
  automatisierten Schritts „Signing-Rückfallschutz erfolgreich". Datei anschließend wieder in
  `Konfiguration/Signing.local.xcconfig` zurückbenannt.
- **Gerätebeobachtung (Benutzer):** Erneuter Geräte-Build nach der Umbenennung schlägt fehl mit:
  „Signing for 'Ausgaben' requires a development team. Select a development team in the Signing &
  Capabilities editor."
- **Bewertung:** **G-0 bestanden.** Erster Build gelang; nach Entfernen der lokalen Signing-Datei
  schlägt ausschließlich der Geräte-Build gezielt mit einer Team-bezogenen Fehlermeldung fehl,
  während Simulator-Build und `pruefen.sh` unverändert grün bleiben – genau das in Abschnitt 2.4 des
  Kurzplans geforderte Ergebnis. Kein hartcodierter Team-Wert im Projekt, Abhängigkeit besteht
  ausschließlich über die nicht versionierte lokale Datei.

## 4. Bestätigung: normaler Zustand nach Wiederherstellung

- **Gerätebeobachtung (Benutzer):** Erneuter Geräte-Build nach Rückbenennung von
  `Konfiguration/Signing.local.xcconfig` lief korrekt.
- **Bewertung:** Normaler Ausgangszustand für G-3–G-5 bestätigt.

## 5. G-3 (Fokus/Dezimaltastatur beim Öffnen der Erfassung)

- **Gerätebeobachtung (Benutzer):** Dezimaltastatur öffnet automatisch, Betragsfeld ist selektiert.
- **Bewertung:** **G-3 bestanden**, wie in der Akzeptanzmatrix definiert (`docs/reviews/p9-1-akzeptanzmatrix.md:960`).

### Neuer Befund (außerhalb des Geltungsbereichs von G-3/G-4, nicht blockierend)

- **Gerätebeobachtung (Benutzer):** Bei leerem Betragsfeld gibt es auf der Dezimaltastatur keine
  „Fertig"-Taste (nur Ziffern 0–9, Komma, Backspace); die Tastatur lässt sich weder durch Herunterwischen
  noch durch Antippen neben dem Feld schließen. Die Tab-Leiste ist durch die Tastatur praktisch
  vollständig verdeckt (schimmert durch den Liquid-Glass-Effekt nur schwach durch), dadurch ist bei
  leerem Feld kein Tab-Wechsel möglich. Ein Verlassen der Erfassung gelingt nur, indem zuerst ein Betrag
  eingegeben und die Erfassung abgeschlossen wird.
- **Einordnung:** G-4 ist laut Akzeptanzmatrix (`p9-1-akzeptanzmatrix.md:961`) ausdrücklich nur für den
  Zustand „nach abgeschlossener Erfassung" definiert; der hier beobachtete leere Zustand ist davon nicht
  erfasst und stellt keinen G-3/G-4-Fehlschlag dar. Als eigenständiger UX-Befund für eine künftige
  Version eingeordnet (Benutzerentscheidung), **keine Codeänderung in dieser Sitzung** (ohnehin
  ausgeschlossen). Wird als Folgearbeit analog Abschnitt 5 des Kurzplans vorgemerkt, nicht als
  P9.1-Blocker behandelt.

## 6. G-4 (Tab-Wechsel nach abgeschlossener Erfassung)

- **Gerätebeobachtung (Benutzer):** Test-Ausgabe erfasst und gespeichert, zu anderem Tab gewechselt und
  zurück zur Erfassung. Tastatur öffnet beim Zurückkehren automatisch wieder (erwünschtes Verhalten,
  konsistent mit G-3). Der bereits dokumentierte Tastatur-Trap bei leerem Feld tritt erneut auf (kein
  neuer Befund, Bestätigung des bestehenden). Auf gezielte Nachfrage bestätigt: **kein** weiteres
  Problem beim Wechsel selbst (keine Überlappung, keine hängende/doppelte Tastatur, kein falscher
  Zustand).
- **Bewertung:** **G-4 bestanden** wie in der Akzeptanzmatrix definiert (`p9-1-akzeptanzmatrix.md:961`,
  „nach abgeschlossener Erfassung … keine dauerhaft störende Tastatur"). Der Tastatur-Trap bei leerem
  Feld bleibt gesondert als nicht-blockierende Folgearbeit erfasst (Abschnitt 5), keine
  Produktivcodeänderung in dieser Sitzung (Benutzer hat die Aufhebung dieser Stoppregel nicht verlangt).

## 7. G-5 (Detailformular: Fokus/Tastatur, Abbrechen/Speichern)

- **Gerätebeobachtung (Benutzer):** Notizfeld bleibt beim Fokussieren automatisch über der Tastatur
  sichtbar. Händlerfeld **scrollt nicht automatisch** – bleibt an seiner ursprünglichen Position: war es
  vorher im oberen Bereich sichtbar, bleibt es sichtbar; war es weiter unten, wird es **vollständig von
  der Tastatur verdeckt** und muss manuell hochgescrollt werden, um es wieder zu sehen. Zusätzlich
  reproduziert: Tastatur schließt nicht durch Antippen neben ein Feld und nicht durch Herunterwischen
  (gleiches Verhalten wie bereits bei G-3/G-4 dokumentiert). Abbrechen und Speichern im Detailformular
  auf Nachfrage ausdrücklich als korrekt funktionierend bestätigt.
- **Bewertung:** **Bestätigte Reproduktion von D-7** (`docs/reviews/p9-1-akzeptanzmatrix.md:134`:
  „Im Detailformular scrollt das fokussierte Feld nicht zuverlässig über die Tastatur;
  Händler-/Notizfeld verschwindet", Schweregrad „mittel", bislang am Gerät gemeldet, im Quelltext nicht
  lokalisiert). **Kein neuer Befund.** Notizfeld-Teil von G-5 besteht; Händlerfeld-Teil verfehlt die
  Erwartung „bleibt sichtbar" bei tieferer Position, ist aber über manuelles Scrollen weiterhin
  bedienbar (kein Datenverlust, keine Blockade der Bedienung). Abbrechen/Speichern bestehen. **G-5 gilt
  damit als teilweise nicht bestanden** (Händlerfeld-Teilaspekt), bei ansonsten bestätigt korrektem
  Verhalten. Keine Codeänderung in dieser Sitzung. Einordnung als Blocker vs. Folgearbeit siehe
  Rückfrage an den Benutzer (unten).

**Benutzerentscheidung:** D-7 bleibt als bekannte, mit „mittel" eingestufte Folgearbeit dokumentiert
und wird im nächsten Implementierungsschritt behoben (kein Blocker für die restliche Gerätephase).
Phase 2 wird fortgesetzt.

## 8. G-1 (PhotosPicker ohne Berechtigungsdialog)

- **Gerätebeobachtung (Benutzer):** Kein Berechtigungsdialog beim Öffnen des PhotosPicker über „Logo
  wählen"; Foto erfolgreich ausgewählt und Logo hinterlegt. Auf gezielte Nachfrage bestätigt: nach der
  Auswahl weiterhin **kein** Eintrag für die App unter Einstellungen → Datenschutz & Sicherheit → Fotos.
- **Bewertung:** **G-1 bestanden**, wie in der Akzeptanzmatrix definiert. Architekturannahme E-6
  (PhotosPicker ohne Fotomediathek-Berechtigung) am Gerät bestätigt.

### Nebenbeobachtungen (kein Teil von G-1, nicht blockierend)

- **UX-Rückmeldung:** Zuschneide-/Ausrichtungsmaske beim Logo „nicht sehr intuitiv", funktioniert aber.
  Als unverbindliche Folgearbeit vorgemerkt, kein Funktionsfehler.
- **Neuer Feature-/Design-Wunsch:** Im Tab „Ausgaben" soll der Händler wie im Tab „Übersicht" als
  Hauptangabe (statt Kategorie) mit Logo angezeigt werden. Dies ist eine Anzeige-/Designentscheidung,
  keine der geplanten G-Prüfungen, und ausdrücklich außerhalb des Scopes dieser Sitzung (keine
  Produktivcode- oder Designänderungen in Phase 2). Als Folgearbeit für eine künftige Planungssitzung
  vorgemerkt, hier nicht umgesetzt.

## 9. G-2 (Zuschneiden/Ausrichten des Logos)

- **Gerätebeobachtung (Benutzer):** Auf gezielte Nachfrage einzeln bestätigt: Verschieben/Zoomen mit
  zur späteren Darstellung passender Vorschau; Abbrechen verwirft korrekt ohne Speicherung; Übernehmen
  speichert das zugeschnittene Logo korrekt.
- **Bewertung:** **G-2 bestanden**, alle drei in der Akzeptanzmatrix vorgesehenen Teilfälle einzeln
  bestätigt.

## 10. G-6 (Kaltstartzeit)

- **Gerätebeobachtung (Benutzer):** 3–5 vollständige Kaltstarts gemessen, alle Werte unter 1 Sekunde,
  in keinem Durchlauf ein Einrichtungsbildschirm. Keine genaueren Einzelwerte als „unter 1 Sekunde"
  erhoben oder mitgeteilt.
- **Bewertung:** **G-6 bestanden.** Diese Beobachtung wird als ausreichender Nachweis für den
  Grenzwert Median < 1,5 s akzeptiert (Benutzerentscheidung) – bei durchgehend unter 1 s liegenden
  Werten ist der Median rechnerisch zwangsläufig ebenfalls unter 1,5 s. Es werden **keine** genaueren
  Einzelwerte oder eine höhere Messgenauigkeit behauptet, als tatsächlich mitgeteilt wurde; keine
  weiteren Zeitmessungen vorgesehen.

## 11. G-8 (Dynamic Type/VoiceOver) – vom Benutzer verbindlich als Teilprüfung beendet

- **Gerätebeobachtung (Benutzer):** VoiceOver in Schnellzugriffen und Händlerverwaltung getestet,
  funktioniert. Größte Schriftgröße: in der Erfassung (Schnellzugriffe Kategorien/Händler) kommt es zu
  Verdeckung/Überlappung. Händlerverwaltung und Zuschnittsansicht wurden für die größte Schriftgröße
  **nicht getestet**.
- **Bewertung:**
  - VoiceOver: in den getesteten Bereichen (Schnellzugriffe, Händlerverwaltung) **bestanden**.
  - Dynamic Type: in der Erfassung geprüft, dort **Überlappungen festgestellt** (Befund, als
    nicht-prioritäre Folgearbeit vorgemerkt). In Händlerverwaltung und Zuschnittsansicht **nicht
    getestet** – keine Aussage möglich, weder bestanden noch nicht bestanden.
  - **G-8 gilt damit ausdrücklich nicht als vollständig bestanden.**
- **Benutzerentscheidung (verbindlich):** G-8 wird nicht weitergeführt, da VoiceOver und Dynamic Type
  für die private Nutzung derzeit nicht relevant sind. Keine weiteren G-8-Prüfungen oder
  Nachbesserungen in dieser oder einer automatisch folgenden Sitzung – eine Wiederaufnahme setzt eine
  spätere, ausdrückliche Neupriorisierung durch den Benutzer voraus.

## 12. G-10-Vorbereitung, Schritt 1 (Sicherung erzeugen)

- **Gerätebeobachtung (Benutzer):** Format-2-JSON-Sicherung einschließlich Logos ohne Probleme erzeugt.
- **Bewertung:** Schritt 1 von Abschnitt 2.6 des Kurzplans erledigt. Schritte 2–4 (Datei außerhalb des
  Containers sichern, formale Prüfung, vollständige Ausgangsdaten-Dokumentation) stehen noch aus.

### Neuer Befund: Autocomplete-Vorschläge im Händlerfeld hinter der Tastatur verdeckt

- **Gerätebeobachtung (Benutzer):** Im Detailformular unter „Weitere Details" zeigt das Händlerfeld
  eine Autocomplete-Liste passender Händler. Das Eingabefeld selbst liegt über der Tastatur, die
  Autocomplete-Vorschlagsliste darunter bleibt jedoch hinter der Tastatur verdeckt, sofern nicht manuell
  gescrollt wird.
- **Einordnung:** Verwandt mit dem bereits dokumentierten D-7-Familienbefund (Tastatur-Scrollverhalten
  im Detailformular), aber eine eigene, bisher nicht in D-7 erfasste Ausprägung (Vorschlagsliste statt
  Feld selbst). Als eigenständige Folgearbeit vorgemerkt, keine Codeänderung in dieser Sitzung.

### Zusatzbeobachtung: Standardkategorie-Änderung verschiebt „Weitere Details" hinter die Tastatur

- **Gerätebeobachtung (Benutzer):** Nach dem Setzen der Standardkategorie erscheint der Händler
  zusätzlich als Schnellzugriff in der Erfassung; dadurch rutscht der Punkt „Weitere Details" weiter
  nach unten und wird von der Tastatur verdeckt.
- **Einordnung:** Direkte Folge der wachsenden, aktuell unbegrenzt vertikal angeordneten
  Schnellzugriffsliste – Kontext für den folgenden Feature-Wunsch, kein eigener Blocker.

### Feature-Wunsch (neu, außerhalb des Scopes dieser Sitzung): Gemeinsames Top-9-Ranking für Schnellzugriffe

- **Anforderung (Benutzer, bestätigt):** Kategorie- und Händler-Schnellzugriffe zu einem gemeinsamen
  Pool zusammenführen; feste 3×3-Kachel (max. 9 Einträge); Sortierung nach Nutzungshäufigkeit
  absteigend über beide Typen hinweg; „Weitere Details" bleibt darunter; aus den Top 9 gefallene
  Einträge nur noch über „Weitere Details" erreichbar, bis sie durch Nutzung wieder aufsteigen.
- **Bezug zum bestehenden Stand:** Aktuell zwei getrennte, unabhängig sortierte und unterschiedlich
  begrenzte Listen (`Schnellkategorien.auswahl(...)`, `Schnellhaendler.auswahl(...)`, Händler-Cap
  `standardMaxAnzahl = 4`), siehe `docs/reviews/p9-1-akzeptanzmatrix.md` Abschnitt E-12. Die dortige,
  bewusste Entscheidung gegen eine „häufigste Kategorie dieses Händlers"-Heuristik (Zeile 500–502)
  betrifft einen anderen Aspekt (Kategorie-Zuordnung pro Tap) und steht diesem Wunsch nicht per se
  entgegen, zeigt aber, dass Sortier-/Ranking-Fragen hier bereits einmal bewusst architektonisch
  entschieden wurden.
- **Einordnung:** Eine echte Architektur-/UX-Entscheidung (Zusammenlegung zweier bisher unabhängiger,
  unterschiedlich begrenzter Ranglisten). **Nicht Teil von P9.1 Schritt 11 / Phase 2**, keine
  Codeänderung in dieser Sitzung. Als konkret spezifizierter Feature-Wunsch für eine künftige
  Planungssitzung vorgemerkt.

## 13. G-10-Vorbereitung, Schritte 2–3 (Sicherung außerhalb des Containers, formale Prüfung)

- **Gerätebeobachtung (Benutzer):** Sicherungsdatei über iCloud Drive auf den Mac übertragen, 61 KB.
- **Technische Ausführung (Agent):** Datei zunächst versehentlich im versionierten `docs/`-Verzeichnis
  abgelegt (vom Benutzer dorthin kopiert) – enthält echte persönliche Finanzdaten und wurde daher
  **sofort ins Scratchpad-Verzeichnis außerhalb des Repositorys verschoben** (war nur untracked, kein
  Commit-Risiko entstanden, `git status` vor und nach der Verschiebung geprüft). Formale Prüfung per
  Python/`json`-Modul, rein lesend: gültiges JSON; `formatVersion = 2`; Top-Level-Schlüssel vollständig
  (`ausgaben`, `haendler`, `haendlerLogos`, `kategorien`, `unterkategorien`, `zahlungsquellen`,
  `ausgabenGrabsteine`, `erstelltAm`, `appVersion`, `geraeteID`); `haendlerLogos`: 1 Eintrag mit
  gesetzten Feldern `datenBase64` (52.552 Zeichen), `pruefsumme` (64 Zeichen), `format`, `kantenlaenge`,
  `haendlerID`. Weitere Bereiche: 9 Kategorien, 1 Händler, 4 Ausgaben, 1 Zahlungsquelle, 0
  Papierkorb-Einträge, 0 Unterkategorien. Keine Inhalte (Base64-Daten) ausgegeben, nur Längen/Struktur.
- **Bewertung:** Schritte 2 und 3 aus Abschnitt 2.6 des Kurzplans erledigt. Wie im Kurzplan
  ausdrücklich festgehalten, belegt diese formale Prüfung nur die strukturelle Gültigkeit, **nicht**
  einen erfolgreichen Restore – das erfolgt erst durch G-7. Datei bleibt bis dahin im
  Scratchpad-Verzeichnis (außerhalb des Repos).

## 14. G-10-Vorbereitung, Schritt 4 (vollständige Ausgangsdaten-Dokumentation)

**Wichtiger Hinweis zu personenbezogenen/echten Daten:** Auf ausdrückliche Anweisung des Benutzers
werden die tatsächlichen Inhalte (Beträge, Händlernamen, Kategorienamen, Zeitstempel, IDs) **nicht** in
committete Dokumentation aufgenommen. Sie liegen ausschließlich lokal, außerhalb des Repositorys, unter
`.../scratchpad/G10-ausgangsdaten-vorher-liste.txt` bzw. `.../scratchpad/Ausgaben-Sicherung.json` und
werden für den G-7-Abgleich verwendet, aber nicht versioniert.

- **Bekannter Befund zur Reihenfolge:** Die Sicherungsdatei wurde **vor** dem Setzen der
  Händler-Standardkategorie erzeugt (`standardKategorieID` fehlt im Händler-Datensatz der Sicherung –
  bei `nil` schreibt `Codable` das Feld laut `p9-1-akzeptanzmatrix.md:721` gar nicht erst). Ein Restore
  aus dieser Sicherung stellt die Standardkategorie-Zuordnung folglich **nicht** wieder her.
  **Benutzerentscheidung:** bestehende Sicherung dennoch verwenden; die Standardkategorie wird nach dem
  G-7-Restore **manuell erneut gesetzt**. Das ist ein bewusst in Kauf genommenes Reihenfolgeproblem des
  Testablaufs, **kein** App-/Restore-Fehler, und wird bei der G-7-Bewertung entsprechend eingeordnet
  (fehlende Standardkategorie nach Restore ist hier erwartet, kein Fehlschlag).
- **Struktur der Ausgangsdaten** (Zähler, keine Inhalte): 9 Kategorien, 0 Unterkategorien, 1
  Zahlungsquelle (mit Standardmarkierung), 1 Händler (mit Logo, ohne Standardkategorie – siehe oben), 4
  Ausgaben, 0 Papierkorb-Einträge. Deckt sich mit der formalen Prüfung aus Abschnitt 13.
- **Bewertung:** Schritt 4 aus Abschnitt 2.6 des Kurzplans erledigt (Dokumentation vorhanden, lokal,
  nicht committet). G-10 ist damit formal vorbereitet; der vollständige Nachweis (inkl. byte-identischer
  Logos und verifizierter Prüfsummen) steht wie im Kurzplan vorgesehen erst nach dem G-7-Restore aus.

## 15. Stopp C – G-7 (Löschung, Neuinstallation, Wiederherstellung)

- **Gerätebeobachtung (Benutzer):** App vollständig gelöscht, aktueller Build neu installiert,
  Sicherung importiert. Auf gezielte Nachfrage einzeln bestätigt: alle 9 Kategorien und 4 Ausgaben
  vorhanden, keine Duplikate; Händlerlogo sichtbar angezeigt; kein Fehler/keine Warnung beim Import
  (insbesondere kein Prüfsummenfehler); Zahlungsquelle mit Standardmarkierung korrekt wiederhergestellt.
- **Erwartete, bewusst in Kauf genommene Abweichung:** Die Händler-Standardkategorie fehlt nach dem
  Restore (siehe Abschnitt 14 – Sicherung wurde vor dem Setzen der Standardkategorie erzeugt,
  Benutzerentscheidung, alte Sicherung zu verwenden und die Standardkategorie danach manuell erneut zu
  setzen). Dies ist **kein** G-7-Fehlschlag.
- **Bewertung:** **G-7 bestanden** für alle in der Sicherung tatsächlich enthaltenen Inhalte – aus der
  Sicherung wiederhergestellt wurden nachweislich: 9 Kategorien, 4 Ausgaben (keine Duplikate),
  Händlerlogo (Prüfsumme ohne Fehlermeldung), Zahlungsquelle samt Standardmarkierung. **Nicht** aus der
  Sicherung wiederhergestellt wurde die Händler-Standardkategorie – sie war nicht in der Sicherung
  enthalten (Abschnitt 14) und wurde danach separat **manuell** neu gesetzt (Abschnitt 16), nicht durch
  den Restore-Vorgang selbst. **Es wird nicht behauptet, dass der Restore-Mechanismus die
  Standardkategorie wiederhergestellt hat.**
  **Verbleibende Nachweisgrenze:** Ob eine bei der Sicherung tatsächlich *gesetzte*
  Händler-Standardkategorie den Restore-Weg selbst korrekt übersteht, ist durch diesen G-7-Durchlauf
  **nicht** geprüft – dafür fehlte in der verwendeten Sicherung genau dieses Feld. Diese Lücke ist
  bewusst in Kauf genommen (Benutzerentscheidung, Abschnitt 14) und bleibt als offener Punkt für den
  späteren Stopp-E-Review sichtbar.
  Davon unabhängig: **Stopp C erfolgreich passiert**, G-10 (Abschnitt 2.6 des Kurzplans) für die
  tatsächlich gesicherten Inhalte vollständig nachgewiesen. Ab jetzt findet in Phase 2 keine weitere
  App-Löschung mehr statt (Stoppregel).

## 16. Standardkategorie nach Restore manuell erneut gesetzt (kein Restore-Nachweis)

- **Gerätebeobachtung (Benutzer):** Standardkategorie beim Händler über die Verwaltung **manuell**
  erneut gesetzt, bestätigt.
- **Bewertung:** Dies ist eine eigenständige, manuelle Benutzerhandlung **nach** G-7, kein Ergebnis des
  Restore-Vorgangs. Der aktuelle Gerätebestand ist damit wieder inhaltlich deckungsgleich mit dem Stand
  vor G-7; die unter Abschnitt 15 benannte Nachweisgrenze (Restore einer tatsächlich gesetzten
  Standardkategorie ungeprüft) bleibt davon unberührt bestehen.

## 17. G-9-Vorbereitung: zusätzliche Testdaten vollständig angelegt

- **Gerätebeobachtung (Benutzer):** Diverse zusätzliche Ausgaben mit fiktiven Beträgen; „Händler A"
  mit Logo **und** Standardkategorie; „Händler B" mit Symbol (kein Logo); eine Ausgabe in den
  Papierkorb verschoben; Zahlungsquelle X als Standard-Zahlungsquelle gesetzt (abweichend von „Bar");
  eine weitere Ausgabe zusätzlich erfasst.
- **Bewertung:** Alle fünf in Abschnitt 2.8 des Kurzplans geforderten Testdatenarten vollständig
  angelegt, einzeln bestätigt. Bereit für den Update-Build.

### Beantwortete Verständnisfrage (keine Codeänderung, reine Auskunft)

- **Frage:** Wonach ist die Ausgabenliste im Tab „Ausgaben" sortiert?
- **Antwort (Code-Fakt, `Ausgaben/AusgabenListe/AusgabenListeAnsicht.swift:245`):** Sortierung
  `.datumAbsteigend` – neueste Ausgabe des jeweils angezeigten Monats zuerst.

### Neuer Feature-Wunsch (außerhalb des Scopes dieser Sitzung)

- **Anforderung (Benutzer):** In der Übersicht sollen die dort angezeigten „jüngsten Ausgaben" antippbar
  sein, um sie direkt zu bearbeiten (aktuell offenbar nicht möglich).
- **Einordnung:** UX-Erweiterung, keine Geräteprüfung aus dem Kurzplan, keine Codeänderung in dieser
  Sitzung. Als Folgearbeit für eine künftige Planungssitzung vorgemerkt.

## 18. G-9 (Update-Prüfung, I-15)

- **Gerätebeobachtung (Benutzer):** Update-Build über Xcode „Run" ohne vorheriges Löschen ausgeführt.
  Auf gezielte Nachfrage einzeln bestätigt: alle Ausgaben (alt und neu) vorhanden, keine Duplikate;
  Händler-A-Logo und Händler-B-Symbol sichtbar, Standardkategorien korrekt; Papierkorb-Eintrag weiterhin
  vorhanden; Zahlungsquelle X weiterhin als Standard-Zahlungsquelle (nicht auf „Bar" zurückgesprungen).
- **Bewertung:** **G-9 bestanden.** Kernzusicherung I-15 (Update ohne Datenverlust/Duplikate) am Gerät
  belegt. Damit ist die zwingende unmittelbare Voraussetzung für Stopp E (Akzeptanzmatrix Abschnitt 12)
  erfüllt.

### Beantwortete Verständnisfrage (keine Codeänderung, reine Auskunft)

- **Frage:** Wie wird bei mehreren Ausgaben am selben Tag sortiert?
- **Antwort (Code-Fakt, `Sources/AusgabenPersistenz/AusgabeRepository+SwiftDataSpeicher.swift:277`):**
  Tie-Break bei gleichem Datum über `id.uuidString` aufsteigend – deterministisch, aber nicht an
  Erfassungszeitpunkt oder Betrag gekoppelt.

---

## 19. Zusammenfassung: Phase 2 vom Benutzer beendet, mit dokumentierten Abweichungen abgeschlossen

**Dies ist keine Aussage über eine vollständig erfüllte Akzeptanz.** Phase 2 wurde auf ausdrückliche
Entscheidung des Benutzers an diesem Punkt beendet; zwei Punkte bleiben mit dokumentierten Abweichungen
offen:

| Punkt | Ergebnis |
|---|---|
| Stopp B | Fall B, nicht mehr nachholbar (Abschnitt 1) |
| G-0 | bestanden (Abschnitt 3) |
| G-3 | bestanden (Abschnitt 5) |
| G-4 | bestanden (Abschnitt 6) |
| **G-5** | **teilweise nicht bestanden** – Notizfeld, Abbrechen, Speichern bestanden; Händlerfeld bei tieferer Position nicht über der Tastatur sichtbar (bestätigter D-7-Befund, akzeptierte Folgearbeit) (Abschnitt 7) |
| G-1 | bestanden (Abschnitt 8) |
| G-2 | bestanden (Abschnitt 9) |
| G-6 | bestanden, auf Basis der mitgeteilten Beobachtung ohne genauere Einzelwerte (Abschnitt 10) |
| **G-8** | **nicht vollständig bestanden, vom Benutzer verbindlich beendet** – VoiceOver in getesteten Bereichen bestanden, Dynamic Type nur in der Erfassung geprüft (Überlappungen), Händlerverwaltung/Zuschnitt ungetestet (Abschnitt 11) |
| G-10 | für die tatsächlich gesicherten Inhalte vollständig nachgewiesen; Restore einer gesetzten Standardkategorie bleibt ungeprüft (Abschnitte 12–15) |
| Stopp C / G-7 | bestanden für die in der Sicherung enthaltenen Inhalte, mit benannter Nachweisgrenze zur Standardkategorie (Abschnitt 15) |
| G-9 | bestanden (Abschnitt 18) |

**Für den späteren Stopp-E-Review bleiben sichtbar:** die teilweise nicht bestandene G-5-Prüfung
(Händlerfeld/D-7), die vom Benutzer beendete, nicht vollständig bestandene G-8-Prüfung, sowie die unter
Abschnitt 15 benannte Nachweisgrenze zum Restore einer gesetzten Standardkategorie. **G-9 als
unmittelbare Voraussetzung für Stopp E ist bestanden. Stopp E selbst wurde in dieser Sitzung nicht
begonnen.**

Neue, außerhalb des Scopes dieser Sitzung liegende Folgearbeit wurde in den Abschnitten 5, 8, 13 und 17
festgehalten (Autocomplete hinter Tastatur, Top-9-Schnellzugriffs-Ranking, Übersicht-Ausgaben antippbar
machen). Keine Produktivcodeänderung in dieser Sitzung. Kein Push. Noch kein Commit.

**Nächster Schritt laut Auftrag:** Stopp, bevor Stopp E beginnt. Vorbereitung eines klar abgegrenzten
Dokumentationscommits, Scope wird dem Benutzer vor dem Commit vollständig gezeigt.
