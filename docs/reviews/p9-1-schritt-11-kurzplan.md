# P9.1 Schritt 11 – Kurzplan: Abschlussmessung, Geräteprüfungen, abschließender Review

- Status: **Phase 1 (automatisierbarer Abschluss) umgesetzt und committet.** Nachdem der erste
  Prüfkettenlauf T-34 knapp verfehlte (siehe `docs/reviews/p9-1-schritt-11-replan.md`), wurde die dort
  in Abschnitt 7.4 festgelegte, unabhängig Opus-geprüfte K14-Gegenmaßnahme
  (`AusgabeRepository.ausgabenOhneReihenfolge(...)`) implementiert. Isolierte Abschlussmessung: T-34
  Median **210,277 ms** (< 250 ms), T-35 Median **12,796 ms** (< 20 ms) – siehe
  `docs/testing/README.md`, Abschnitt „Testgruppen in P9.1 Schritt 11 (Abschlussmessung)". Phase 2
  (Geräteprüfungen) und Phase 3 (abschließender Opus-Gesamtreview, Stopp E) bleiben wie unten geplant
  offen und sind nicht Teil dieser Sitzung.
- Rekonstruierter Ausgangsstand (dieses Dokument, `git status`/`git log` zum Zeitpunkt der Planung):
  `HEAD = 847c351a75218b33d47ea4ef70bf1385d9de3d13` („P9.1 Schritt 10: UI-Nachweise präzisiert"),
  Arbeitsbaum sauber, Zusatz-Worktree `.claude/worktrees/p9-fix-bundle`
  (Branch `p9-nachbesserung-bundle`) unverändert auf `d16a85c`. P9.1 Schritte 0 bis 10 sind laut
  `docs/reviews/p9-1-akzeptanzmatrix.md` Abschnitt 12 und den zugehörigen Schrittberichten
  abgeschlossen; Schritt 10 erfüllt T-34 mit einem dokumentierten isolierten Median von 235,974 ms
  (`docs/testing/README.md`, Abschnitt „Testgruppen in P9.1 Schritt 10", Korrektur „Abschlussnachbesserung").
- Bezug: `docs/reviews/p9-1-akzeptanzmatrix.md` Abschnitt 10.3 (T-34/T-35), Abschnitt 10.5
  (G-0 bis G-10), Abschnitt 12 (Zeile 11, Stopp-Punkte), Abschnitt 14 (Opus-Review-Auftrag);
  `docs/reviews/p9-1-schritt-10-replan.md`; `docs/testing/README.md` (Abschnitte P9.1 Schritt 8, 9, 10);
  CLAUDE.md §8 (Review-Ergebnis, Nachbesserung), §14 (Grundablauf).
- Nicht-Scope dieses Dokuments und von Schritt 11 insgesamt: P10, P11, CloudKit, App-Icon/Design
  (P9.2), P9.2 im Allgemeinen. Diese Grenzen sind bereits in Abschnitt 2.2 der Akzeptanzmatrix gezogen
  und werden hier nicht erneut zur Disposition gestellt.
- **Korrekturen gegenüber der ersten Fassung** (verbindlich übernommen, keine erneute Vorlage als
  Entscheidungspunkt): G-6/G-8 gelten als Pflichtprüfungen (Abschnitt 2.5); die vollständige
  Gerätephase muss vor Stopp E abgeschlossen sein, G-9 ist zusätzlich die unmittelbare Voraussetzung
  (Abschnitt 3); keine Statusänderung an `p9-1-akzeptanzmatrix.md` (Abschnitt 1.3); Stopp B wird als
  Update-Nachweis geplant, nicht als Löschen+Neuinstallation (Abschnitt 2.3); G-10 steht vor der für
  G-7 vorgesehenen Löschung (Abschnitt 2.6); G-7 wird ohne künstliche Fehlererzeugung geplant, T-24a
  bleibt ein rein automatisierter Nachweis (Abschnitt 2.7); die Gerätephase folgt einer
  zustandsorientierten Reihenfolge (Abschnitt 2.1); die T-34/T-35-Ausführungen werden mit ihrer
  tatsächlichen Mehrfachausführung transparent dargestellt (Abschnitt 1.1).

---

## 0. Rekonstruierter Stand der offenen Geräteprüfungen (Faktenlage, keine neue Bewertung)

Vor der eigentlichen Phasenplanung wird hier zusammengetragen, was die vorhandenen Dokumente über den
Stand von Stopp B, Stopp C und den einzelnen G-Prüfungen tatsächlich aussagen – ohne diese Aussagen zu
verändern:

| Punkt | Dokumentierter Stand | Quelle |
|---|---|---|
| **Stopp B** (nach Schritt 3, vor Schritt 4) | **Zurückgestellt.** Benutzer hat den Gerätebuild vor Schritt 4 ausdrücklich zurückgestellt. Kein Dokument behauptet einen bestandenen Gerätecheck. Die für die Nachholung ursprünglich vorgesehene Handlung ist in Abschnitt 2.3 dieses Plans fachlich korrigiert (Update- statt Löschungsnachweis). | Akzeptanzmatrix Abschnitt 12 (Nachtrag Schritt 4); `p9-1-schritt-4-review.md` |
| **G-0** (Signing-Regression) | Offen, zusammen mit Stopp B. | wie oben |
| **G-3, G-4, G-5** (Fokus/Tastatur/Scrollen) | Offen, zusammen mit Stopp B. | wie oben |
| **Stopp C** (nach Schritt 8) | **Nicht bestanden.** G-7 wurde nicht ausgeführt. | `p9-1-schritt-8-review.md` Abschnitt 8; `docs/testing/README.md` „Ausdrücklich offen: G-7 und damit Stopp C" |
| **G-1, G-2** (PhotosPicker/Zuschnitt, aus Schritt 7) | Offen. | `p9-1-schritt-8-review.md` Abschnitt 8 |
| **G-6** (Kaltstart < 1,5 s) | Offen. **Pflichtprüfung** – Abschnitt 10.5 der Akzeptanzmatrix führt sie ohne Ausnahme unter „verpflichtend". | Akzeptanzmatrix Abschnitt 10.5 |
| **G-8** (Dynamic Type/VoiceOver) | Offen. **Pflichtprüfung**, wie G-6. | wie oben |
| **G-9** (Update-Prüfung, I-15) | **Noch nicht ausgeführt.** Zwingende unmittelbare Voraussetzung für Stopp E. | Akzeptanzmatrix Abschnitt 12 (Stopp E) |
| **G-10** (Sicherung vor Löschung) | Offen. Wird in diesem Plan **vor** der für G-7 vorgesehenen Löschung eingeplant (Abschnitt 2.6), nicht erst danach. | Akzeptanzmatrix E-19; diese Planung |

**Schlussfolgerung für diesen Plan:** Kein einziger Punkt aus Abschnitt 10.5 der Akzeptanzmatrix ist
bislang am echten Gerät nachgewiesen. Der gesamte Abschnitt 10.5 ist zu Beginn von Schritt 11
vollständig offen und **vollständig verpflichtend** – ohne Ausnahme für G-6/G-8. Das ist keine neue
Information, sondern die konsolidierte Bestätigung des bereits in den Schrittberichten 4 und 8
festgehaltenen Zustands.

---

## 1. Phase 1 – Automatisierbarer Abschluss (kein Gerät)

Diese Phase enthält ausschließlich das, was ohne angeschlossenes iPhone und ohne Simulator/UI-Tests
ausführbar ist. Sie darf unabhängig von Phase 2 freigegeben und begonnen werden, sobald der Benutzer
zustimmt – **ausdrücklich ohne dass dafür ein Gerät angeschlossen werden muss.**

### 1.1 Reihenfolge, Isolation und transparente Mehrfachausführung der Pflichtmessungen (T-34, T-35)

Der Schritt-10-Bericht dokumentiert selbstkritisch, dass die im Replan festgelegte Vorgabe von
„genau einem" neuen T-34-Lauf nach der Optimierung tatsächlich nicht eingehalten wurde – T-34 lief
nach dem Bündel mindestens dreimal. Schritt 11 vermeidet diese Unschärfe nicht dadurch, dass er eine
einzige Ausführung behauptet, sondern dadurch, dass er die tatsächliche Mehrfachausführung von
vornherein offenlegt und genau festlegt, welcher Wert zitiert wird.

**Zwei technisch unvermeidbare Ausführungen je Test, offen benannt:**

- `scripts/pruefen.sh` ruft `swift test --no-parallel` **ohne** Filter auf und enthält damit bereits
  je eine Ausführung von T-34 und T-35 als Teil der Gesamtsuite.
- Zusätzlich dazu laufen isolierte, gefilterte Einzelläufe, die den vollständig protokollierten
  Abschlusswert liefern.
- **Es finden also technisch mindestens zwei Ausführungen je Test statt.** Keine der beiden wird als
  „einzige Ausführung" bezeichnet. Zitiert für die Abschlussdokumentation wird ausschließlich der
  **isolierte, mit `tee` protokollierte Lauf** – die in `pruefen.sh` enthaltene Ausführung liefert
  keinen separat archivierten Messwert (dieselbe technische Einschränkung wie in Schritt 10: die
  einzelne Messzeile eines ungefilterten Laufs wird dort nicht separat mitgeschnitten) und wird
  deshalb nur als bestandene/nicht bestandene Regression innerhalb der Gesamtsuite gewertet, nicht als
  eigener zitierter Median.

**Verbindliche Reihenfolge:**

1. **Voraussetzung vor jeder Messung:** ruhiges System – kein Simulator läuft, kein `xcodebuild test`
   läuft, kein weiterer `swift test`-Prozess läuft parallel. **K14-Messungen (T-34, T-35) laufen zu
   keinem Zeitpunkt parallel zu einem Simulator- oder UI-Testlauf.**
2. **Vollständige Prüfkette, genau einmal:** `bash scripts/pruefen.sh` wird **einmal** vollständig
   durchlaufen (Formatierung, Kompilation, vollständige Testsuite inklusive der ersten,
   nicht separat zitierten T-34/T-35-Ausführung, Architekturprüfung, Warnungen als Fehler). Dieser
   Lauf ist das Regressions- und Freigabegate für den gesamten bisherigen P9.1-Stand.
   - **Schlägt die Prüfkette fehl:** Es wird ausschließlich ein **klar diagnostizierter Fehler**
     behoben, dessen Behebung **innerhalb des für Schritt 11 freigegebenen
     Dokumentations-/Abschlussumfangs** liegt (z. B. eine reine Formatierungsabweichung oder ein
     veralteter Lokalisierungseintrag ohne Verhaltensänderung). Handelt es sich stattdessen um einen
     **Produktfehler** oder ist der nötige Korrekturumfang **unklar**, wird **uncommittet gestoppt und
     berichtet**, statt eigenständig ein neues Nachbesserungspaket zu eröffnen. In beiden Fällen: nach
     einer zulässigen, eng begrenzten Korrektur genau **ein** erneuter vollständiger Lauf, keine
     Wiederholungsschleife „auf Verdacht".
3. **Isolierte Abschlussmessung T-34, ein protokollierter Lauf:** unmittelbar danach, auf demselben
   ruhigen System, `swift test --filter testAuswertungsaggregat --no-parallel`, vollständig mit `tee`
   in eine neue Logdatei protokolliert. Dies ist der für die Abschlussdokumentation zitierte
   T-34-Wert – ausdrücklich der **isoliert protokollierte** Wert, nicht die einzige Ausführung des
   Tests in dieser Sitzung.
4. **Isolierte Abschlussmessung T-35, ein protokollierter Lauf:** unmittelbar danach, gleiche
   Bedingungen, `swift test --filter <T-35-Testname> --no-parallel`, ebenfalls vollständig protokolliert.
5. **Keine Wiederholung bis Grün.** Verfehlt der isolierte T-34-Lauf aus Schritt 3 den unveränderten
   250-ms-Zielwert, gilt dieselbe Regel wie in Stopp D: **sofort `REPLAN_REQUIRED`**, keine sofortige
   zweite Messung „zur Kontrolle", kein spontanes Nachjustieren. Die Diagnose würde – analog
   `p9-1-schritt-10-replan.md` – als eigenes Befunddokument entstehen, bevor irgendeine
   Gegenmaßnahme implementiert wird. Verfehlt T-35 seinen Zielwert, gilt dieselbe Regel sinngemäß.
6. **Danach keine weitere Ausführung von T-34/T-35 in dieser Sitzung**, auch nicht „zur Sicherheit".
   Ist ein späterer Lauf aus anderem Grund nötig (z. B. ein erneuter `pruefen.sh`-Lauf nach einer
   zulässigen Dokumentationskorrektur), wird das ausdrücklich als weitere, nicht zitierte Ausführung
   benannt.

**Warum diese Reihenfolge (Prüfkette zuerst, isolierte Messung danach) und nicht umgekehrt:**
`scripts/pruefen.sh` ist nach CLAUDE.md §11 („Vor einem Commit … Tests erfolgreich, relevante Checks
erfolgreich") ohnehin vor dem Commit fällig. Liefe die isolierte Messung zuerst und die Prüfkette
fände danach einen Formatierungs- oder Kompilationsfehler, müsste nach dessen Behebung ohnehin erneut
gemessen werden – das wäre bereits eine weitere, unnötig zusätzliche isolierte Messung. Die Prüfkette
zuerst laufen zu lassen stellt sicher, dass der Code zum Zeitpunkt der zitierten Messung bereits
bekannt korrekt, formatiert und vollständig grün ist.

### 1.2 Abgleich der Akzeptanzmatrix gegen den tatsächlichen Stand

- Prüfen, ob alle Zeilen der Abschnitte 10.1 bis 10.4 (Domäne, Persistenz, Prüfkette/Oberfläche) seit
  ihrer jeweiligen Einführung durchgängig grün geblieben sind – Nachweis über den vollständigen
  `pruefen.sh`-Lauf aus 1.1, nicht durch erneutes Aufrollen einzelner historischer Läufe.
- Abschnitt 15 (Benutzerentscheidungen) gegen den tatsächlichen Code-/Dokumentationsstand prüfen:
  stichprobenhafte Kontrolle, dass D-A bis D-H tatsächlich wie entschieden umgesetzt sind (z. B.
  `Konfiguration/Signing.local.xcconfig` existiert und ist weiterhin durch `.gitignore` ausgeschlossen –
  bereits verifiziert, siehe Abschnitt 0 dieses Plans).
- Abschnitt 11 (Betroffene Dateien) gegen den tatsächlichen `git log`/`git diff` seit Basis-Commit
  `d16a85c` grob gegenprüfen – keine unerklärte zusätzliche Änderung außerhalb des dokumentierten
  Scopes.
- Ergebnis dieses Abgleichs fließt unmittelbar in die Abschlussdokumentation (1.3) ein, insbesondere
  als Liste geprüfter/bestätigter Punkte, nicht als neuer Prüfschritt mit eigenem Testlauf.

### 1.3 Knappe, belegbare Abschlussdokumentation

Aktualisiert werden ausschließlich:

- `docs/testing/README.md` – neuer Abschnitt „Testgruppen in P9.1 Schritt 11 (Abschlussmessung)" mit:
  Verweis auf die beiden neuen Logdateien, den zitierten T-34/T-35-Median, und der expliziten
  Klarstellung aus Abschnitt 1.1, dass jeder Test technisch mindestens zweimal läuft (einmal innerhalb
  von `pruefen.sh`, einmal isoliert protokolliert) und nur der isolierte Lauf als Wert zitiert wird.
- **`docs/reviews/p9-1-akzeptanzmatrix.md` wird durch Schritt 11 nicht verändert – weder inhaltlich
  noch redaktionell.** Die Matrix bleibt als Version 1.2 „FREIGEGEBEN" unangetastet. Abschlussstatus
  und Nachweise gehören ausschließlich in `docs/testing/README.md`, den Schritt-11-Bericht selbst, die
  Geräteprotokolle (Phase 2) und später `docs/reviews/p9-1-review.md` (Stopp E).
- Neue Logdateien unter `docs/reviews/p9-1-schritt-11-nachtrag-logs/` (Prüfkettenlauf, isolierter
  T-34-Lauf, isolierter T-35-Lauf), analog dem bereits etablierten Muster aus den Schritten 4–10.
- Kein Architektur-/ADR-Dokument wird durch Schritt 11 selbst geändert, da keine Architekturentscheidung
  getroffen wird (reine Bestätigungsmessung).

**Klare Trennung der drei Nachweisarten** (verbindlich für die Formulierung der Dokumentation):

1. **Selbst ausgeführte Nachweise:** die drei Läufe aus 1.1 (Prüfkette, isolierte T-34-, isolierte
   T-35-Messung) – vollständig mit `tee` protokolliert, Rohlog abgelegt, Median/Minimum/Maximum
   zitiert, jeweils mit dem Hinweis auf die zusätzliche, nicht separat zitierte Ausführung innerhalb
   der Prüfkette.
2. **Gespeicherte Fremdprotokolle:** bereits bestehende Logs aus früheren Schritten (z. B.
   `t34-entscheidungslauf-nach-optimierung.log` aus Schritt 10), auf die Schritt 11 verweist, ohne sie
   erneut auszuführen oder ihren Inhalt zu verändern.
3. **Analytisch beurteilte Grenzen:** Punkte, die dokumentiert, aber nicht durch einen eigenen Testlauf
   belegt sind (z. B. die in `p9-1-schritt-10-replan.md` Abschnitt 3.2/3.3.2 offen gelassenen
   Messgrenzen, oder die in Abschnitt 5 dieses Plans gelistete Folgearbeit) – diese werden in der
   Abschlussdokumentation ausdrücklich als „nicht gemessen, sondern eingeordnet" gekennzeichnet, nie
   mit einem selbst ausgeführten Nachweis vermischt.

---

## 2. Phase 2 – Zurückgestellte Geräteprüfungen (vollständig geplant, nicht ausgeführt)

**Diese Phase wird in diesem Dokument nur geplant.** Kein Punkt dieser Phase wird in dieser Sitzung
ausgeführt. Vor dem ersten Gerätebuild dieser Phase wird gestoppt und auf eine ausdrückliche Freigabe
des Benutzers gewartet (siehe Abschnitt 4).

**Verbindliche Randbedingungen für die gesamte Phase 2** (aus der Akzeptanzmatrix und E-19):

- Bundle-ID (`com.marlow.ausgaben`) und Team-Zuordnung dürfen sich zu keinem Zeitpunkt in Phase 2
  ändern (R-9); jede Änderung würde jeden Update-Nachweis dieser Phase selbst brechen.
- Echte Signing-Daten bleiben ausschließlich in `Konfiguration/Signing.local.xcconfig`
  (nicht versioniert, bereits vorhanden und geprüft, siehe Abschnitt 0 dieses Plans).
- Eine App-Löschung findet in dieser Phase **genau einmal** statt, ausschließlich an der für G-7
  vorgesehenen Stelle (Abschnitt 2.7) und erst **nach** der G-10-Vorbereitung (Abschnitt 2.6). Bis
  dahin wird die vorhandene Installation ausschließlich per Update (Xcode „Run" über die bestehende
  Installation) fortgeschrieben, niemals gelöscht.

### 2.1 Zustandsorientierte Reihenfolge

Im Unterschied zur ersten Fassung dieses Plans (die eine feste, historisch aus den Schritt-Nummern
abgeleitete Abfolge annahm) richtet sich die Reihenfolge in Phase 2 nach dem **tatsächlich auf dem
Gerät vorgefundenen Zustand**, nicht nach einer im Voraus fixierten Abfolge von Lösch-/Installationsschritten:

```
2.2 Gerätestand ermitteln
        ↓
2.3 Stopp B – soweit noch möglich: Update ohne Löschen, Migrationsnachweis
        ↓
2.4 G-0 sowie G-3 bis G-5
        ↓
2.5 G-1, G-2, G-6, G-8
        ↓
2.6 G-10-Vorbereitung (Sicherung, Aufbewahrung, formale Prüfung, Dokumentation der Ausgangsdaten)
        ↓
2.7 Stopp C – G-7: die einmal bewusst erlaubte Löschung, Neuinstallation, Wiederherstellung
        ↓
2.8 G-9 – vollständigen Ausgangsbestand auf der frischen Installation anlegen,
        nachfolgenden Build ohne Löschen installieren, Bestand prüfen
        ↓
3. Stopp E
```

**Abweichungsregel:** Erzwingen konkrete Gerätegegebenheiten (z. B. ein bereits durch informelle,
außerhalb dieses Plans erfolgte Installationen veränderter Zustand, ein fehlgeschlagener
Signing-Schritt, ein technisches Problem mit dem Gerät selbst) eine andere, sicherere Reihenfolge, wird
**vor** der Abweichung gestoppt und der Benutzer informiert, statt eigenständig umzuplanen.

### 2.2 Ermittlung des Gerätestands (zwingender Ermittlungspunkt vor jedem Gerätezugriff)

Da die App keinen sichtbaren Versionsstring anzeigt, wird der tatsächlich installierte Stand über eine
Kombination sichtbarer Funktionsmerkmale und, ergänzend, über Xcode ermittelt:

1. **Feststellen, welche Fassung installiert ist:**
   - Erscheint beim Start ein Einrichtungsbildschirm? → Stand liegt **vor** E-11 (vor P9.1 Schritt 5),
     also noch die alte P9-Testversion oder ein sehr früher P9.1-Zwischenstand.
   - Existiert unter „Verwaltung" ein Bereich „Händler"? → Stand ist mindestens Schritt 6.
   - Existieren Händler-Schnellzugriffe in der Erfassung? → Stand ist mindestens Schritt 9.
   - Existiert in den Auswertungen die Umschaltung „Kategorien \| Händler"? → Stand ist mindestens
     Schritt 10, also der aktuell letzte committete P9.1-Stand.
   - Ergänzend: Xcode → Window → Devices and Simulators zeigt die installierte Build-Kennung, sofern
     sich diese zwischen den infrage kommenden Ständen unterscheidet.
2. **Feststellen, ob dieser Stand noch als echter Ausgangsbestand für die zurückgestellte
   Migration/das Update geeignet ist:** geeignet ist ausschließlich ein Stand mit einem Schema **vor**
   `SchemaV6` bzw. ohne die in Schritt 3–10 eingeführten Merkmale. Läuft auf dem Gerät bereits ein
   aktueller, bis Schritt 10 reichender P9.1-Build (z. B. weil zwischenzeitlich – außerhalb dieses
   formalen Plans, etwa im Rahmen der in E-19 erwähnten ungefähr wöchentlichen Geräteinstallationen –
   bereits ein neuerer Build gelaufen ist), **ist der frühere Ausgangszustand nicht mehr vorhanden.**
3. **Ergebnis dokumentieren**, bevor irgendeine weitere Gerätehandlung erfolgt: welcher Stand wurde
   vorgefunden, anhand welcher Merkmale, mit welcher Einordnung (geeignet/nicht mehr geeignet für
   Stopp B).

### 2.3 Stopp B (bedingt: Update-Nachweis statt Löschung)

**Die zuvor geplante Handlung „App löschen, P9.1 frisch installieren" entfällt ersatzlos für Stopp B.**
Ein Löschen und eine anschließende Neuinstallation weisen keine Migration und kein Update nach – sie
erzeugen lediglich einen neuen, leeren Bestand. Stopp B verlangt stattdessen einen echten
Update-Vorgang auf dem tatsächlich vorgefundenen Bestand.

**Fall A – der in 2.2 ermittelte Stand ist noch geeignet:**

| Schritt | Ausgangszustand | Benutzerhandlung | Erwartetes Ergebnis | Vorher anzulegen/sichern | Nachweis | Stopp bei Fehlschlag |
|---|---|---|---|---|---|---|
| Repräsentative Daten dokumentieren | Vorgefundener, noch geeigneter Bestand (2.2) | Vorhandene Kategorien, Ausgaben, Zahlungsquellen, ggf. Papierkorb-Einträge vollständig auflisten/fotografieren | Vollständige, konkret nachprüfbare Vorher-Liste liegt vor | – | Liste/Screenshots | – |
| Update ohne Löschen | Wie oben, **nicht gelöscht** | Aktuellen Schritt-10-Build über Xcode „Run" auf die vorhandene Installation spielen | App startet erfolgreich mit dem migrierten Bestand; kein Absturz, kein Rücksprung auf einen Einrichtungsbildschirm | Vorher-Liste (siehe oben) | Screenshot des Startzustands | **Stopp B** – kein Fortschritt in Phase 2, bis der Startzustand nach dem Update geklärt ist |
| Bestand nach dem Update prüfen | App läuft nach dem Update | Alle in der Vorher-Liste erfassten Datensätze in Kategorien, Ausgaben, Zahlungsquellen, Papierkorb gegenprüfen | Jeder Datensatz aus der Vorher-Liste ist unverändert vorhanden, keine Duplikate | Vorher-Liste | Abgleichsprotokoll (Vorher-Liste mit Haken/Abweichungen) | **Stopp B** – ein fehlender oder duplizierter Datensatz ist ein Migrationsbefund, kein UI-Detail, und wird als eigenes Befunddokument behandelt, bevor Phase 2 fortgesetzt wird |

Gelingt Fall A, ist Stopp B damit als echter Update-/Migrationsnachweis bestanden. Die nach E-18
grundsätzlich erlaubte einmalige Löschung der alten Testinstallation wird dadurch für diesen Bestand
**gegenstandslos** – er wird nicht gelöscht, sondern per Update fortgeschrieben. Die separate,
für G-7 vorgesehene Löschung (Abschnitt 2.7) ist davon unabhängig und bleibt bestehen, da sie dem
Sicherungs-/Wiederherstellungsnachweis dient, nicht dem Migrationsnachweis.

**Fall B – der in 2.2 ermittelte Stand ist nicht mehr geeignet** (auf dem Gerät läuft bereits ein
aktueller P9.1-Build, der frühere Ausgangszustand ist nicht mehr vorhanden):

- Dieser Plan **behauptet in diesem Fall keinen rückwirkenden Migrationsnachweis.**
- Die nach E-18 einmal erlaubte Löschung der alten Testinstallation darf **nicht** vorschnell als
  Ersatz für Stopp B herangezogen werden – ein späteres Löschen und Neuinstallieren (etwa bei G-7)
  weist ebenso wenig eine Migration nach wie die ursprünglich verworfene Handlung in Fall A.
- Stattdessen wird **vor dem nächsten Geräteauftrag** ein konkreter Entscheidungspunkt dokumentiert
  (Abschnitt 6): wie Stopp B unter diesen Umständen noch realistisch nachgewiesen werden kann – oder
  ob er als nicht mehr nachholbare Geräteprüfung einzuordnen ist, ersatzweise gedeckt durch die bereits
  bestehenden automatisierten Migrationstests (T-18, T-18a, T-44, T-45, T-46) und den nachfolgenden
  G-9-Update-Nachweis.
- **Diese Entscheidung wird erst getroffen, wenn der Benutzer den tatsächlichen Gerätestand mitteilt**
  – sie wird hier nicht vorweggenommen.

Unabhängig vom Fall werden **im Anschluss** an Stopp B (auf dem dann jeweils vorliegenden
Installationsstand) die folgenden Einzelprüfungen durchgeführt:

### 2.4 G-0 sowie G-3 bis G-5

| Prüfung | Ausgangszustand | Benutzerhandlung | Erwartetes Ergebnis | Vorher anzulegen/sichern | Nachweis | Stopp bei Fehlschlag |
|---|---|---|---|---|---|---|
| **G-0** | Nach Abschnitt 2.3 vorliegender Installationsstand, `Konfiguration/Signing.local.xcconfig` vorhanden (bestätigt, Abschnitt 0) | Gerätebuild ausführen; anschließend Datei umbenennen und Gerätebuild erneut versuchen | Erster Build gelingt; nach Umbenennung schlägt **nur** der Gerätebuild fehl, Simulator-Build und `scripts/pruefen.sh` laufen unverändert durch | Aktuelle Datei vor dem Umbenennungstest sichern (Kopie) | Zwei Build-Protokolle (Erfolg, gezielter Fehlschlag) | Kein Fortschritt in Phase 2, bis der Signing-Pfad nachweislich korrekt ist |
| **G-3** | Erfassungsbereich geöffnet, leeres Betragsfeld | Erfassung öffnen | Betragsfeld ist beim Öffnen fokussiert, Dezimaltastatur sichtbar | – | Bildschirmaufnahme oder Beschreibung + Zeitstempel | Befunddokument, kein sofortiger Codeeingriff ohne Ursachenklärung |
| **G-4** | Nach abgeschlossener Erfassung | Tab wechseln, zurückkehren | Keine dauerhaft störende Tastatur | – | Beschreibung | wie oben |
| **G-5** | Detailformular einer bestehenden Ausgabe geöffnet | Jedes fokussierbare Feld einzeln antippen, insbesondere Händler-/Notizfeld; Tastatur schließen; Fokus wechseln; abbrechen; speichern | Fokussiertes Feld bleibt sichtbar; alle Interaktionen verhalten sich korrekt | Mindestens eine Test-Ausgabe mit Notiz und Händler anlegen | Beschreibung je Teilfall | wie oben |

### 2.5 G-1, G-2, G-6, G-8

Alle vier sind nach Abschnitt 10.5 der Akzeptanzmatrix **Pflichtprüfungen ohne Ausnahme.**

| Prüfung | Ausgangszustand | Benutzerhandlung | Erwartetes Ergebnis | Vorher anzulegen/sichern | Nachweis | Stopp bei Fehlschlag |
|---|---|---|---|---|---|---|
| **G-1** | Händlerverwaltung geöffnet, kein Fotomediathek-Eintrag in den Systemeinstellungen für die App | „Logo wählen" antippen | `PhotosPicker` öffnet **ohne** Berechtigungsdialog; Einstellungen → Datenschutz → Fotos zeigt danach weiterhin keinen Eintrag für die App | – | Screenshot der Einstellungsseite vor/nach | Findet ein Berechtigungsdialog statt oder erscheint ein Eintrag: Stopp, Rückverweis auf E-6 (Architekturannahme falsifiziert) |
| **G-2** | Foto in `PhotosPicker` ausgewählt | Verschieben, hinein-/herauszoomen, Vorschau prüfen, einmal abbrechen (Ausgangsfoto erneut wählen), einmal übernehmen | Vorschau entspricht der späteren Darstellung; Abbrechen verwirft, Übernehmen speichert das zugeschnittene Logo | Ein Testfoto in der Fotomediathek des Testgeräts | Screenshot vor/nach Zuschnitt | Stopp, Rückverweis auf E-6/R-6 |
| **G-6** | App vollständig beendet (nicht nur im Hintergrund) | Kaltstart auslösen, Zeit bis Erfassungsbereich bedienbar ist messen (Stoppuhr, mehrere Wiederholungen) | Median < 1,5 s ohne Einrichtungsbildschirm | – | Mehrere Zeitmessungen, Median notiert | Bei Überschreitung: Befunddokument analog Stopp D, keine sofortige Codeänderung ohne Diagnose |
| **G-8** | Einstellungen → Bedienungshilfen → größte Schriftgröße aktiviert; VoiceOver aktiviert | Schnellzugriffe (Kategorien und Händler), Händlerverwaltung, Zuschnittsansicht mit VoiceOver bzw. größter Schriftgröße bedienen | Alle Elemente bleiben lesbar/bedienbar, keine abgeschnittenen oder unbenannten Elemente | – | Beschreibung je Bereich, ggf. Screenshot | Konkrete Fundstelle dokumentieren, Bewertung ob Blocker oder Folgearbeit nach denselben Kriterien wie CLAUDE.md §8 |

### 2.6 G-10-Vorbereitung (vor der für G-7 vorgesehenen Löschung)

G-7 (Abschnitt 2.7) enthält ausdrücklich eine App-Löschung. G-10 wird deshalb **davor** eingeplant,
nicht danach:

| Schritt | Tätigkeit | Nachweis |
|---|---|---|
| 1 | Format-2-JSON-Sicherung **einschließlich Logos** über die App erzeugen, auf dem Stand nach Abschnitt 2.5 | Zeitstempel/Screenshot des Exportvorgangs |
| 2 | Sicherungsdatei **außerhalb des App-Containers** aufbewahren (z. B. über die Dateifreigabe auf den Mac übertragen) | Vorhandensein der Datei außerhalb des Geräts, Dateigröße notiert |
| 3 | **Formale** Lesbarkeit und Vollständigkeit **soweit vor der Löschung möglich** prüfen: gültiges JSON, `formatVersion == 2`, `haendlerLogos`-Liste vorhanden und nicht leer, erwartete Anzahl Einträge, Prüfsummenfelder gesetzt | Kurzer Befund zur Dateistruktur |
| 4 | Ausgangsdaten **vollständig** dokumentieren: alle Kategorien, Unterkategorien, Händler (inkl. Standardkategorie, Symbol/Logo-Zuordnung), Zahlungsquellen (inkl. Standardmarkierung), Ausgaben, Papierkorb-Einträge | Liste/Screenshots je Bereich |
| 5 | **Erst danach** ist die für G-7 vorgesehene einmalige Löschung zulässig | – |

**Ausdrückliche Einschränkung, was G-10 an dieser Stelle beweist und was nicht:** Die formale Prüfung
in Schritt 3 belegt ausschließlich, dass die Sicherungsdatei **strukturell** gültig ist. Sie belegt
**nicht**, dass ein Import aus dieser Datei tatsächlich gelingt, dass alle Logodateien byte-identisch
zurückkehren oder dass die Prüfsummen nach einem echten Restore verifiziert werden können – das wird
**erst durch den anschließenden G-7-Restore praktisch bewiesen** (Abschnitt 2.7). Vor diesem Restore
wird deshalb **kein vollständig bestandener G-10-Nachweis behauptet**, sondern ausschließlich die hier
beschriebene formale Vorprüfung.

### 2.7 Stopp C – G-7 (Löschung, Neuinstallation, Wiederherstellung, ohne künstliche Fehlererzeugung)

**Der zuvor geplante, erzwungene Schreibschutz bzw. Logo-Teilfehler auf dem echten iPhone entfällt
ersatzlos.** Ein manipulierter Schreibschutz des App-Verzeichnisses oder eine sonstige künstliche
Fehlererzeugung ist auf dem echten Gerät technisch nicht realistisch und sicher ausführbar und wird
deshalb nicht geplant.

Stopp C setzt sich stattdessen aus zwei bereits vorhandenen bzw. hier geplanten, klar getrennten
Bausteinen zusammen:

1. **T-24a (Teilfehler und Wiederholungsreparatur) ist bereits automatisiert belegt** – der
   erzwungene Logo-Teilfehler und seine Reparatur durch einen wiederholten Import werden über die
   bestehende `@testable`-Fehlerinjektion in `AusgabenPersistenzTests` nachgewiesen (Akzeptanzmatrix
   Abschnitt 10.2, T-24a). Dieser Nachweis wird durch Schritt 11 **nicht erneut** am Gerät geführt,
   da eine gezielte Fehlerinjektion dort nicht realistisch reproduzierbar ist und der automatisierte
   Nachweis bereits vorliegt.
2. **G-7 am echten Gerät** prüft den **ungestörten** vollständigen Sicherungs-/Wiederherstellungsweg:

| Prüfung | Ausgangszustand | Benutzerhandlung | Erwartetes Ergebnis | Vorher anzulegen/sichern | Nachweis | Stopp bei Fehlschlag |
|---|---|---|---|---|---|---|
| **G-7** | Installation nach Abschnitt 2.6 (G-10-Sicherung bereits erzeugt und außerhalb des Containers aufbewahrt) | App löschen (die einmal bewusst erlaubte Löschung dieser Phase); aktuellen Build neu installieren; die in 2.6 erzeugte Sicherung importieren | Vollständiger Bestand (Kategorien, Unterkategorien, Händler samt Standardkategorie, Ausgaben, Papierkorb, Zahlungsquellen samt Standardmarkierung) wiederhergestellt; **alle Händlerlogos sichtbar vorhanden**, Prüfsumme korrekt | Sicherungsdatei aus 2.6 sowie die dort erstellte Ausgangsdaten-Dokumentation | Wiederherstellungsbericht (App-intern), Abgleich gegen die Ausgangsdaten-Liste aus 2.6, Screenshots der Händlerlogos | **Stopp C** – kein Übergang zu G-9 ohne vollständig bestandenes G-7 |

Erst mit einem erfolgreichen G-7-Restore gilt G-10 (Abschnitt 2.6) als **vollständig** nachgewiesen –
die formale Vorprüfung allein reichte dafür nicht aus.

### 2.8 G-9 – verpflichtende Update-Prüfung, unmittelbare Voraussetzung für Stopp E

| Prüfung | Ausgangszustand | Benutzerhandlung | Erwartetes Ergebnis | Vorher anzulegen/sichern | Nachweis | Stopp bei Fehlschlag |
|---|---|---|---|---|---|---|
| **G-9** | Frische, aus G-7 wiederhergestellte P9.1-Installation (**nicht neu gelöscht**) | Zusätzlich anlegen: mehrere Kategorien-/Unterkategorienausgaben, mindestens ein weiterer Händler mit Standardkategorie **und eigenem Logo**, mindestens ein Händler nur mit Symbol, eine Ausgabe in den Papierkorb verschieben, eine von „Bar" abweichende Standard-Zahlungsquelle setzen. Danach: **ohne die App zu löschen**, den nächsten Gerätebuild über Xcode „Run" auf dieselbe Installation spielen | Nach dem Update: alle Ausgaben, alle Stammdaten, der Papierkorb-Eintrag, die abweichende Standardquelle, alle Händler-Standardkategorien und **sichtbar alle Logos** (die aus G-7 wiederhergestellten **und** die neu angelegten) unverändert vorhanden; keine Duplikate an irgendeiner Stelle | Vollständige Liste der vor diesem Update zusätzlich angelegten Datensätze | Vorher-Liste, Nachher-Screenshots je Bereich (Ausgaben, Verwaltung, Auswertungen, Papierkorb) | **Stopp E wird nicht begonnen** – G-9 ist die zwingende unmittelbare Voraussetzung für Stopp E (Akzeptanzmatrix Abschnitt 12); ein Fehlschlag hier ist ein direkter I-15-Bruch und erfordert `REPLAN_REQUIRED` auf Architekturebene, keine Nachbesserung im laufenden Schritt |

**Ausdrückliche Erinnerung (aus dem Auftrag übernommen):** Für G-9 darf die bestehende, aus G-7
wiederhergestellte App **nicht** gelöscht werden; Bundle-ID und Team-Zuordnung dürfen sich nicht
ändern. Ein Löschen vor G-9 würde den zu prüfenden Update-Pfad selbst zerstören. Nach G-7 findet in
Phase 2 keine weitere Löschung mehr statt.

---

## 3. Phase 3 – Abschließender unabhängiger Review (Stopp E)

- **Voraussetzung:** Phase 1 vollständig abgeschlossen und committet; **die gesamte Phase 2
  vollständig abgeschlossen** – Stopp B (soweit nach Abschnitt 2.3 nachweisbar, andernfalls die dort
  vorgesehene Einordnung dokumentiert), G-0, G-3 bis G-5, G-1, G-2, G-6, G-8, G-10, Stopp C/G-7 und
  **zuletzt G-9**. G-9 ist dabei die in der Akzeptanzmatrix (Abschnitt 12) ausdrücklich genannte
  **unmittelbare** Voraussetzung für Stopp E („Davor die Geräteprüfung G-9 … weil sie die
  Kernzusicherung I-15 belegt") – die übrigen Geräteprüfungen sind nach Abschnitt 10.5 der
  Akzeptanzmatrix ebenso Pflichtbestandteil des P9.1-Abschlusses und müssen daher vor Stopp E
  abgeschlossen sein, auch wenn die Matrix G-9 als einzige Prüfung namentlich unmittelbar vor Stopp E
  nennt.
- **Genau ein frischer, rein lesender Opus-Reviewer** wird beauftragt (kein Worker, keine
  Selbstprüfung als Ersatz, kein zweiter paralleler Review). Der Reviewer schreibt keinen
  Produktivcode, keine Projektdateien, keinen eigenen Bericht – der Hauptagent legt das Ergebnis unter
  `docs/reviews/p9-1-review.md` ab (Akzeptanzmatrix Abschnitt 14).
- **Prüfgegenstand:** der dann **vollständig committete** Gesamtstand – die gesamte
  P9.1-Akzeptanzmatrix (alle Scope-Punkte S-0 bis S-10, alle Invarianten I-1 bis I-16, alle
  Pflicht-Tests T-01 bis T-46), die einschlägigen ADRs (003, 004, 006, 007, 008, 009, 010, 012), der
  tatsächliche Code- und Teststand, die vollständige P9.1-Commit-Historie (Schritte 0–11) und **alle**
  Geräteprotokolle aus Phase 2 – nicht nur G-9.
- **Keine Mitgestaltung durch den Reviewer.** Er liefert ausschließlich `APPROVED`,
  `REVISION_REQUIRED` oder `REPLAN_REQUIRED` mit konkreten, nummerierten Befunden (CLAUDE.md §8).
- **Bündelung:** Alle Erstbefunde werden in einem einzigen Fix-Commit gebündelt behoben (CLAUDE.md §8,
  Abschnitt „Akzeptanzmatrix und gebündelte Nachbesserung").
- **Nachprüfung:** höchstens **eine** gezielte Nachprüfung derselben Sitzung (bei fortsetzbarer
  Review-Sitzung) bzw. mit demselben, vollständig übergebenen Kontext (Erstbericht, Fix-Commit, Diff)
  bei neu gestartetem Reviewer – ausschließlich zu den nummerierten Erstbefunden und dadurch
  verursachten Regressionen, kein zweites Gesamt-Review.
- **Keine routinemäßigen Worker.** Neue Befunde der Nachprüfung werden nur dann in derselben
  Paketphase behoben, wenn sie Datenverlust, Sicherheitsrisiko, Architekturbruch, Scope-Bruch oder eine
  unerfüllte explizite Anforderung bedeuten (CLAUDE.md §8); alles andere wird als Folgearbeit
  eingeplant, kein zusätzlicher Opus-Durchgang für UX-Politur.

---

## 4. Commit- und Stopp-Punkte

**Ergebnis der Prüfung anhand der verbindlichen Matrix: Der Schritt-11-Commit erfolgt nach der
automatisierten Abschlussmessung und Dokumentation (Phase 1) – nicht erst nach den
Geräteprüfungen.**

Begründung ausschließlich aus vorhandenen Dokumenten, ohne neue Produktentscheidung:

1. Die Zeilenstruktur der Akzeptanzmatrix (Abschnitt 12) führt für **jeden** Implementierungsschritt
   0–11 eine eigene Commit-Grenze. Zeile 11 lautet ausdrücklich `P9.1 Schritt 11: Abschlussmessung und
   Dokumentation` mit der Prüfung „Wiederholung T-34/T-35, Doku vollständig" – **kein** G-Punkt ist in
   dieser Zeile als Commit-Voraussetzung genannt.
2. Die Geräteprüfungen stehen in der Matrix als **eigene Stopp-Punkte** (Stopp B, C, E) außerhalb der
   nummerierten Implementierungsschritte, nicht als Bestandteil einer der elf Commit-Zeilen. Stopp B
   wurde bereits bei Schritt 4 zurückgestellt, **ohne** dass dies Schritt 4 am Committen gehindert
   hätte. Stopp C wurde nach Schritt 8 ebenfalls nicht bestanden, **ohne** dass dies den
   Schritt-8-Commit oder die Freigabe für Schritt 9 blockiert hätte. Dieses bereits zweimal angewandte
   Muster – Commit des automatisierbaren Teils, Geräteprüfung bleibt dokumentiert offen – wird für
   Schritt 11 unverändert fortgeführt.
3. Stopp E ist ausdrücklich „**nach** Schritt 11" verortet, nicht „vor dem Schritt-11-Commit" – der
   Review setzt einen bereits abgeschlossenen, committeten Stand voraus, gegen den er prüft
   („Prüfung gegen genau diese Matrix", Abschnitt 14).

**Praktische Konsequenz:**

```
Phase 1 (automatisierbar) → Commit „P9.1 Schritt 11: Abschlussmessung und Dokumentation“
        ↓
Phase 2 (Geräteprüfungen, zustandsorientierte Reihenfolge, Abschnitt 2.1)
        ↓
Stopp E (unabhängiger Opus-Review gegen den gesamten committeten P9.1-Stand
         einschließlich aller Phase-2-Nachweise)
        ↓
ggf. gebündelter Fix-Commit + eine Nachprüfung
```

Ein zusätzlicher Commit für die in Phase 2 entstehenden Geräteprotokolle/Dokumentationsergänzungen
(analog den bereits existierenden `*-nachtrag-logs`-Verzeichnissen und den Nachtragsvermerken in
`docs/testing/README.md`) ist zu erwarten, sobald Phase 2 tatsächlich durchgeführt wird – dieser Commit
ist nicht Teil der heutigen Planungssitzung und wird erst nach ausdrücklicher Freigabe des
Gerätebuilds vorbereitet.

### Umgang mit dem aktuellen Wunsch, keine Aufgabe mit angeschlossenem iPhone zu beginnen

- Phase 1 dieses Plans ist vollständig ohne Gerät ausführbar und kann **separat freigegeben** und
  begonnen werden, sobald der Benutzer zustimmt.
- **Vor dem ersten Gerätebuild dieses Pakets (Beginn von Phase 2) wird zwingend gestoppt** und auf eine
  ausdrückliche, gesonderte Freigabe gewartet – unabhängig davon, ob Phase 1 bereits committet ist.
- Diese Reihenfolge wird durch Abschnitt 4 zusätzlich gestützt: Da der Schritt-11-Commit ohnehin nicht
  von den Geräteprüfungen abhängt, entsteht durch das Aufschieben von Phase 2 kein Rückstau – Phase 1
  kann vollständig abgeschlossen werden, ohne dass irgendwann rückwirkend ein Gerät hätte früher
  angeschlossen werden müssen.

---

## 5. Offene Folgearbeit (nur Liste, nichts davon Teil von Schritt 11)

Diese Punkte werden in Schritt 11 **nicht** umgesetzt, da sie nach der Akzeptanzmatrix nicht zwingend
für den P9.1-Abschluss erforderlich sind (in keinem Fall Datenverlust, Sicherheitsrisiko,
Architekturbruch oder eine unerfüllte explizite Anforderung):

- **N-1** (Schritt-8-Nachprüfung): Im Zweig `abgleichNichtMoeglich` des Wiederherstellungsberichts
  fehlen die Händlernamen.
- **N-3** (Schritt-8-Nachprüfung): Theoretische Berichtsinkonsistenz bei einem doppelten Eintrag mit
  identischen Bytes.
- **N-4** (Schritt-8-Nachprüfung): Der Startlauf liest und hasht bei jedem App-Start jede Logodatei
  (bis zu ~77 MB Last am weichen E-5-Budget); naheliegende Gegenmaßnahme wäre ein Dateigrößenvergleich
  vor dem Hashen.
- **Der dritte Kollisionsfall aus N-5** (Schritt-8-Nachprüfung): Eine Live-Logodatei, deren
  Händlerzeile weiterexistiert, aber keinen Logo-Deskriptor mehr trägt, wird von der
  Verwaisten-Bereinigung nicht erkannt und bleibt liegen (folgenlos, da kein Codepfad eine
  deskriptorlose Datei liest).
- **E-8**: Keine Bildvorschau im Import-Konfliktdialog bei unterschiedlichen Logo-Prüfsummen zweier
  Fassungen desselben Händlers.
- **Aufbewahrungsfrage angehefteter Vor-Import-Stände**: ADR-007 §4.6b nennt einen konkreten
  Auslöser für eine erneute Bewertung (mehr als fünf angeheftete Vor-Import-Stände **oder**
  Sicherungsordner über 500 MB); bis dahin bleibt die bestehende Ausnahme unverändert gültig.
- Bereits zuvor dokumentierte, unverändert gültige Folgearbeit: Vereinheitlichung der
  Deployment-Ziele (D-H), ein geteiltes `*.xcscheme`, Paket P9.2 (App-Icon/Design), die in
  `docs/reviews/p9-review.md` zurückgestellten P9-Befunde N-3 bis N-10 sowie die I-2-Optimierung
  (Akzeptanzmatrix Abschnitt 15, „Dokumentierte Folgearbeit").
- **Variante C** (gemeinsamer Kategorien-/Händler-Fetch) aus `p9-1-schritt-10-replan.md` Abschnitt 6:
  ausdrücklich als eigene, hier nicht getroffene Architekturentscheidung zurückgestellt, falls das
  Schritt-10-Bündel je an seine Grenze käme.
- Die in `p9-1-schritt-10-replan.md` Abschnitt 3.3.1 offen gelassene, nicht diagnostizierte Ursache
  der Sortierungskosten in `HaendlerRepository.alle(...)`.

---

## 6. Verbleibender Entscheidungspunkt

Alle in der ersten Fassung dieses Plans vorgelegten Entscheidungspunkte sind mit dieser Fassung
verbindlich entschieden (G-6/G-8 als Pflicht, vollständige Gerätephase vor Stopp E mit G-9 als
unmittelbarer Voraussetzung, keine Statusänderung der Akzeptanzmatrix, zustandsorientierte
Reihenfolge). **Es verbleibt genau ein Entscheidungspunkt**, der nicht durch Planung, sondern nur
durch den tatsächlichen Gerätezustand auflösbar ist:

> **Ist Stopp B, abhängig vom in Abschnitt 2.2 ermittelten tatsächlichen Gerätestand, noch als echter
> Update-/Migrationsnachweis nachholbar (Fall A, Abschnitt 2.3), oder ist der dafür nötige
> Ausgangszustand bereits nicht mehr vorhanden (Fall B) – und falls Fall B eintritt, wie wird Stopp B
> dann eingeordnet (ersatzweise Deckung durch T-18/T-18a/T-44/T-45/T-46 und G-9, oder eine andere,
> noch zu bestimmende Nachweisform)?**

Diese Entscheidung wird erst getroffen, wenn der Benutzer den tatsächlichen, aktuell installierten
Gerätestand mitteilt (Abschnitt 2.2). Sie ist nicht Gegenstand dieser Planungssitzung.

---

## 7. Stand dieser Planungsphase

**Nachtrag nach Abschluss von Phase 1 (diese Sitzung):** Der ursprünglich hier geplante Ablauf
(Gegenprüfung → gesonderte Freigabe → Umsetzung) wurde bereits vollzogen. Der erste Prüfkettenlauf
verfehlte T-34 knapp (siehe `docs/reviews/p9-1-schritt-11-replan.md`); die dort in Abschnitt 7.4
festgelegte, unabhängig Opus-geprüfte Gegenmaßnahme wurde implementiert, getestet (D-1 bis D-7, P-1
bis P-5, L-1 bis L-5) und mit genau einem isolierten T-34-Lauf (Median 210,277 ms) sowie genau einem
isolierten T-35-Lauf (Median 12,796 ms) abgeschlossen. Details: `docs/testing/README.md`, Abschnitt
„Testgruppen in P9.1 Schritt 11 (Abschlussmessung)". Phase 1 ist damit committet
(`P9.1 Schritt 11: Abschlussmessung und Dokumentation`).

Ursprünglicher Stand dieses Abschnitts (vor der Implementierung, zur Nachvollziehbarkeit erhalten):

- Kein Produktivcode geändert, kein Test ausgeführt, keine Messung durchgeführt, kein Gerätebuild
  vorgenommen, kein Reviewer beauftragt, kein Commit erstellt.
- Verändert wurde ausschließlich diese Datei.
- Kein Worker, kein Subagent eingesetzt.
- Kein Push.
- **Nächster Schritt:** unabhängige Gegenprüfung dieser zweiten Fassung, danach gesonderte Freigabe
  von Phase 1, danach – zu einem späteren, ausdrücklich freigegebenen Zeitpunkt mit angeschlossenem
  iPhone – Mitteilung des tatsächlichen Gerätestands durch den Benutzer (löst den Entscheidungspunkt
  in Abschnitt 6) und anschließende Freigabe von Phase 2.

**Tatsächlicher nächster Schritt (nach diesem Nachtrag):** Phase 2 (Geräteprüfungen) und Phase 3
(abschließender Opus-Gesamtreview, Stopp E) bleiben offen, wie in diesem Dokument geplant, und
erfordern weiterhin eine gesonderte Freigabe mit angeschlossenem Gerät. Kein Push, kein Gerätebuild in
dieser Sitzung.

---

## 8. Phase-2-Nachtrag: Auflösung des Entscheidungspunkts aus Abschnitt 6 (Stopp B, Fall B)

**Auslöser:** Freigabe von Phase 2 durch den Benutzer mit der ausdrücklichen Mitteilung, dass die App
zum jetzigen Zeitpunkt nicht auf dem Testgerät installiert ist und bereits nach früheren Tests gelöscht
wurde. Damit ist die in Abschnitt 2.2 vorgesehene Ermittlung des Gerätestands im Ergebnis eindeutig:
**es existiert kein installierter Bestand, insbesondere keiner mit einem Schema vor `SchemaV6`.**

**Einordnung nach Abschnitt 2.3, Fall B (wörtlich zutreffend, keine neue Bewertung):**

- Der für Stopp B ursprünglich vorgesehene Update-/Migrationsnachweis (Fall A) ist **nicht mehr
  praktisch nachholbar**, da kein alter, noch migrationsfähiger Ausgangsbestand mehr vorhanden ist,
  auf dem ein Update ausgeführt werden könnte.
- Diese Feststellung behauptet **keinen bestandenen Migrationstest**. Stopp B gilt nicht als
  „bestanden" – er gilt als **nicht mehr nachholbar**, weil die dafür nötige Gerätevoraussetzung
  (ein alter, geeigneter Bestand) nicht mehr existiert.
- Die bereits vor dieser Sitzung erfolgte Löschung (im Rahmen früherer, informeller Tests) gilt
  **ausdrücklich weder** als bestandener Stopp B **noch** als die für G-7 vorgesehene, innerhalb
  dieser Phase einmal bewusst erlaubte Löschung (Abschnitt 2.7). Sie fand außerhalb dieses Plans statt,
  ohne vorherige G-10-Sicherung und ohne Wiederherstellungsnachweis, und erfüllt damit keines der
  beiden Kriterien. Die für G-7 vorgesehene bewusste Löschung, Neuinstallation und Wiederherstellung
  bleibt innerhalb der jetzt beginnenden Gerätephase **genau einmal** erforderlich (Abschnitt 2.7),
  unverändert nach der G-10-Sicherung (Abschnitt 2.6).
- **Ersatzabdeckung (ausdrücklich als solche gekennzeichnet, kein gleichwertiger Ersatz für einen
  echten Gerätenachweis):** die bereits bestehenden automatisierten Migrationstests T-18, T-18a, T-44,
  T-45, T-46 sowie der nachfolgende, am Gerät durchzuführende G-9-Update-Nachweis (Abschnitt 2.8). Diese
  Ersatzabdeckung war bereits in Abschnitt 2.3, Fall B, als Option vorgesehen und wird hiermit für
  diesen konkreten Fall bestätigt angewendet.
- **Die endgültige Bewertung, ob diese Ersatzabdeckung für den P9.1-Abschluss ausreicht, bleibt dem
  späteren Stopp-E-Gesamtreview vorbehalten** (Abschnitt 3) und wird hier nicht vorweggenommen.

**Konsequenz für die Reihenfolge in Abschnitt 2.1:** Abschnitt 2.3 (Stopp B) entfällt inhaltlich für
diese Sitzung (Fall B, kein Update-Nachweis möglich). Die Gerätephase beginnt stattdessen direkt mit
einer frischen Installation des aktuellen, committeten Stands (`main`, `57d6e3f`) und setzt sich gemäß
Abschnitt 2.1 mit G-0, G-3–G-5, G-1, G-2, G-6, G-8, der G-10-Vorbereitung, Stopp C/G-7 und G-9 fort.

**Nicht Gegenstand dieses Nachtrags:** keine Produktivcodeänderung, kein Gerätebuild, kein Commit.
Diese Einordnung wird zusammen mit den übrigen Phase-2-Nachweisen im für Phase 2 vorgesehenen
Dokumentationscommit festgehalten (Abschnitt 4).
