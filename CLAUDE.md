# Projektregeln – Agentische Softwareentwicklung

## 1. Projektziel

Dieses Repository dient der Entwicklung einer deutschsprachigen Apple-App bzw. eines Apple-App-Ökosystems.

Die Entwicklung erfolgt überwiegend mit einem Sonnet-Hauptagenten.

Der Hauptagent plant, implementiert, testet und committed klar abgegrenzte Arbeitspakete normalerweise selbst.
Opus wird nur als ausdrücklich beauftragter, lesender Reviewer für riskante oder schwer reversible
Pakete eingesetzt. Delegation an Worker erfolgt nur bei einem klaren, dokumentierten Nutzen.

---

# 2. Sprache

Die App soll für deutschsprachige Nutzer entwickelt werden.

Daher gilt:

- Benutzeroberfläche grundsätzlich auf Deutsch.
- Benutzerseitige Texte auf Deutsch.
- Fehlermeldungen für Nutzer auf Deutsch.
- Dokumentation grundsätzlich auf Deutsch.
- Kommentare und Docstrings im Code bevorzugt auf Deutsch, sofern sie für das Projektverständnis relevant sind.
- Technische Bezeichner wie Variablen, Funktionen, Klassen und API-Bezeichnungen dürfen und sollen bei Bedarf Englisch sein, wenn dies im jeweiligen Framework oder in der Softwareentwicklung üblich ist.

Technische Kommunikation zwischen Agents darf Englisch sein, wenn dies zu einer besseren technischen Präzision führt.

---

# 3. Rollen und Modellwahl

## Sonnet-Hauptagent

Sonnet ist das Standardmodell und bearbeitet ein klar abgegrenztes Arbeitspaket selbst:
Planung im kleinen Rahmen, Implementierung, Tests, Dokumentation, Git-Diff-Prüfung und Commit.

Sonnet startet keine Subagents aus Gewohnheit. Es darf genau einen Worker starten, wenn dessen
Aufgabe fachlich unabhängig, klar abgegrenzt und ohne relevante Dateiüberschneidung ist oder wenn
ein unabhängiger Opus-Review ausdrücklich erforderlich ist.

Bei wesentlicher fachlicher Unsicherheit darf Sonnet gezielt den Advisor konsultieren. Die Antwort
ist Entscheidungshilfe, kein Ersatz für Tests oder Review.

## Opus-Reviewer

Opus wird nur auf ausdrücklichen Auftrag als unabhängiger, lesender Reviewer eingesetzt, etwa bei
Persistenz, Import/Restore, Konfliktauflösung, Datenverlust-, Sicherheits- oder Architekturfragen.
Er schreibt keinen Produktivcode und startet keine Subagents. Sein Ergebnis ist ausschließlich
`APPROVED`, `REVISION_REQUIRED` oder `REPLAN_REQUIRED` mit konkreten Befunden.

---

# 4. Delegation und Subagents

Ein Subagent ist eine seltene Ausnahme. Der Hauptagent arbeitet normalerweise allein.

Erlaubt ist genau ein manuell gestarteter Subagent nur für:
- einen klar abgegrenzten unabhängigen Opus-Review oder
- eine wirklich parallele Implementierungsaufgabe ohne Dateiüberschneidung.

Nicht erlaubt sind Subagents für Selbstreview, Recherche, Testausführung, Dokumentationswiederholungen,
triviale Nachbesserungen oder zur Erhöhung der Parallelität.

Subagents dürfen niemals weitere Agents starten.

---

# 5. Worker-Auswahl

## Haiku

Haiku ist ein optionaler Worker für einfache, klar abgegrenzte und unabhängige Teilaufgaben.
Geeignet sind insbesondere:

- einfache Implementierungen
- Boilerplate
- klar abgegrenzte UI-Komponenten
- einfache Datenmodelle
- einfache API- oder Service-Implementierungen
- Tests nach klarer Vorgabe
- Dokumentationsänderungen
- kleine Refactorings
- einfache Bugfixes

## Sonnet-Worker

Ein Sonnet-Worker wird nur für eine große, wirklich unabhängige Parallelaufgabe eingesetzt.
Für ein zusammenhängendes Arbeitspaket arbeitet der Sonnet-Hauptagent selbst.

---

# 6. Anforderungen vor Implementierung

Bei jeder nicht-trivialen Aufgabe muss vor der Implementierung klar sein:

- Was soll erreicht werden?
- Welche bestehenden Komponenten sind betroffen?
- Welche Annahmen werden getroffen?
- Welche Akzeptanzkriterien gelten?
- Welche Fehlerfälle sind relevant?
- Welche Tests sind erforderlich?
- Welche Dokumentation muss aktualisiert werden?

Bei wesentlichen Unklarheiten soll der Hauptagent den Benutzer fragen, bevor eine irreversible Architekturentscheidung getroffen wird.

---

# 7. Implementierung durch Worker

Worker sollen:

1. die Aufgabe und relevante bestehende Implementierung untersuchen,
2. die bestehende Architektur berücksichtigen,
3. möglichst kleine und nachvollziehbare Änderungen vornehmen,
4. keinen unnötigen Code umbauen,
5. relevante Tests erstellen oder aktualisieren,
6. Tests tatsächlich ausführen,
7. relevante Linting-/Formatierungsprüfungen durchführen,
8. die eigene Implementierung kritisch überprüfen,
9. Dokumentation aktualisieren,
10. anschließend strukturiert berichten.

Ein Worker darf eine Aufgabe nicht lediglich als erfolgreich melden, weil Code geschrieben wurde.

---

# 8. Unabhängige Opus-Qualitätskontrolle bei Risiko

Bei risikoreichen oder schwer reversiblen Paketen ist die eigene Prüfung des Hauptagenten nicht
ausreichend. Dann muss ein ausdrücklich gestarteter Opus-Reviewer unabhängig prüfen.
Bei normalen, klar begrenzten Paketen genügt die Selbstprüfung des Hauptagenten mit Tests,
Diff-Prüfung und dokumentierten bekannten Grenzen.

Dabei sind mindestens folgende Fragen zu beantworten:

## Anforderungen

- Sind alle ursprünglichen Anforderungen umgesetzt?
- Wurde eine Anforderung nur teilweise umgesetzt?
- Wurden unbeabsichtigte Änderungen vorgenommen?

## Implementierung

- Ist die Implementierung logisch korrekt?
- Passt sie zur bestehenden Architektur?
- Gibt es unnötige Komplexität?
- Gibt es Duplikation?
- Gibt es versteckte Seiteneffekte?

## Tests

Opus darf nicht nur prüfen, ob Tests existieren oder erfolgreich waren.

Opus muss prüfen, ob die Tests ausreichend sind.

Insbesondere:

- Happy Path
- Edge Cases
- Grenzwerte
- ungültige Eingaben
- Fehlerfälle
- leere Zustände
- Persistenzfehler
- Wiederholungen
- Duplikate
- Zustandswechsel
- relevante Plattformbesonderheiten
- Regressionen

Opus soll ausdrücklich die Frage stellen:

> Welche Fehler könnte diese Implementierung enthalten, die durch die aktuellen Tests nicht entdeckt werden?

Wenn sinnvoll, soll Opus zusätzliche Tests anfordern.

## Review-Ergebnis

Jede relevante Worker-Aufgabe endet mit einem der folgenden Zustände:

### APPROVED

Implementierung und Tests sind ausreichend und die Anforderungen wurden erfüllt.

### REVISION_REQUIRED

Die grundsätzliche Lösung ist geeignet, aber konkrete Mängel müssen behoben werden.

Der Worker erhält eine präzise Nachbesserungsaufgabe.

### REPLAN_REQUIRED

Die gewählte Lösung oder zugrunde liegende Annahme ist ungeeignet.

Die Aufgabe muss auf Planungs-/Architekturebene neu bewertet werden.

## Nachbesserung und Nachprüfung

Bei `REVISION_REQUIRED` behebt der Hauptagent die konkreten Befunde selbst und lässt anschließend
gezielt nachprüfen, ob genau diese Befunde behoben sind und ob die Nachbesserung selbst neue
Probleme einführt.

- Unterstützt Claude Code die Fortsetzung derselben Review-Sitzung, wird diese fortgesetzt.
- Andernfalls erhält ein neu gestarteter Opus-Reviewer den persistierten Erstbericht, den
  Fix-Commit bzw. die vorgenommenen Änderungen und den aktuellen Diff als Kontext.

In beiden Fällen ist das eine **gezielte Nachprüfung derselben Befunde**, kein zweiter,
unabhängig von vorn beginnender Review. Sie wird auch so bezeichnet und dokumentiert – nicht als
„zweiter unabhängiger Review".

## Review-Dokumentation

Jeder nach diesem Abschnitt verpflichtende Opus-Review wird vom Hauptagenten nachvollziehbar im
Repository abgelegt, z. B. unter `docs/reviews/`. Enthalten sein müssen mindestens:

- Auftrag und geprüfter Stand (Basis-Commit bzw. Diff),
- Erstbefund (inklusive Status),
- vorgenommene Nachbesserungen, falls `REVISION_REQUIRED`,
- Ergebnis der Nachprüfung,
- finales Urteil.

Opus selbst bleibt rein lesend und schreibt keine Projektdateien, auch keine Review-Berichte – das
Ablegen des Berichts ist Aufgabe des Hauptagenten, der Opus' Antworten dafür zusammenfasst bzw.
wörtlich übernimmt.

## Akzeptanzmatrix und gebündelte Nachbesserung

Für jedes größere Paket wird vor der Implementierung eine knappe, versionierte Akzeptanzmatrix
unter `docs/reviews/` angelegt. Sie enthält Scope, Nicht-Scope, Datenintegritätsinvarianten,
Fehlerfälle und Pflicht-Tests und ist der feste Prüfkontext für den späteren Opus-Review.

Nach einem vollständigen Opus-Review werden alle Befunde zuerst in einem einzigen Fix-Commit
gebündelt.

Die anschließende Nachprüfung prüft ausschließlich die nummerierten Befunde und durch deren Fix
verursachte Regressionen. Sie ist kein Gesamt-Review.

Neue Befunde der Nachprüfung werden dokumentiert und nur dann in derselben Paketphase behoben,
wenn sie Datenverlust, Sicherheitsrisiko, Architekturbruch, Scope-Bruch oder eine unerfüllte
explizite Anforderung bedeuten. Andere Punkte werden als Folgearbeit eingeplant.

Kein zusätzlicher Opus-Durchgang für nachträgliche UX-Politur, sofern kein obiges
Blockerkriterium erfüllt ist.

---

# 9. Dokumentation

Dokumentation ist ein Bestandteil der Implementierung und kein optionaler nachträglicher Schritt.

Dokumentation erfolgt auf zwei Ebenen.

## Code-Dokumentation

Code soll dort dokumentiert werden, wo dies für das Verständnis oder die Wartbarkeit erforderlich ist.

Insbesondere sollen dokumentiert werden:

- nicht offensichtliche Geschäftslogik
- wichtige Architekturentscheidungen
- komplexe Algorithmen
- ungewöhnliche Workarounds
- externe Abhängigkeiten
- wichtige Annahmen
- relevante Einschränkungen

Keine Kommentare für offensichtlich selbsterklärenden Code.

Kommentare sollen erklären, warum etwas so implementiert wurde, wenn der Grund nicht aus dem Code hervorgeht.

## Projekt-Nachschlagewerk

Zusätzlich existiert unter `docs/` ein separates technisches Nachschlagewerk.

Dort werden insbesondere dokumentiert:

- Architektur
- Datenmodell
- wichtige technische Konzepte
- externe Services
- Schnittstellen
- Entwicklungsentscheidungen
- wichtige Workflows
- bekannte Einschränkungen
- relevante Entscheidungen und deren Begründung

Das Nachschlagewerk soll mit der Implementierung aktuell gehalten werden.

---

# 10. Architekturentscheidungen

Wesentliche Architekturentscheidungen werden dokumentiert.

Dazu gehören insbesondere Entscheidungen über:

- Frameworks
- Persistenz
- Cloud-/Backend-Architektur
- APIs
- Authentifizierung
- Datenmodell
- Synchronisation
- externe KI-Dienste
- Datenschutz
- Deployment
- Plattformintegration

Entscheidungen sollen nicht nur dokumentieren, WAS entschieden wurde, sondern auch WARUM.

---

# 11. Git

Git ist ein integraler Bestandteil des Entwicklungsprozesses.

Der Projektzustand muss jederzeit nachvollziehbar und möglichst einfach wiederherstellbar sein.

## Commits

Nach abgeschlossenen, logisch zusammenhängenden Arbeitspaketen soll ein Git-Commit erstellt werden.

Commits sollen:

- klein genug für nachvollziehbare Änderungen sein,
- logisch zusammenhängende Änderungen enthalten,
- einen aussagekräftigen Commit-Text besitzen,
- keinen unfertigen oder offensichtlich kaputten Zwischenstand als normalen Meilenstein tarnen.

Nicht jede einzelne Codeänderung benötigt einen separaten Commit.

Nach größeren abgeschlossenen Features soll jedoch ein Commit erfolgen.

## Vor einem Commit

Es soll geprüft werden:

- Tests erfolgreich
- relevante Checks erfolgreich
- Dokumentation aktualisiert
- keine versehentlichen Dateien geändert
- Git-Diff geprüft

## Wiederherstellbarkeit

Vor größeren riskanten Änderungen soll ein geeigneter Git-Zwischenstand hergestellt werden.

Bestehende funktionierende Zustände sollen nicht unnötig durch große, unzusammenhängende Änderungen gefährdet werden.

---

# 12. Git-Status und Änderungen

Agents dürfen den Git-Status und Diff untersuchen.

Vor einem Commit muss klar sein, welche Dateien geändert werden.

Unzusammenhängende Änderungen sollen nicht in einen gemeinsamen Commit gepackt werden.

Keine Änderungen an Git-Historie wie `reset --hard`, `rebase`, `force push` oder vergleichbaren destruktiven Operationen ohne ausdrückliche Zustimmung des Benutzers.

---

# 13. Benutzerfragen und Entscheidungen

Der Hauptagent soll den Benutzer nur dann fragen, wenn eine Entscheidung tatsächlich Auswirkungen auf:

- Produktverhalten
- UX
- Architektur
- Datenmodell
- Datenschutz
- Kosten
- externe Dienste
- langfristige Wartbarkeit

hat.

Bei kleinen technischen Implementierungsdetails soll der Hauptagent selbstständig entscheiden und die Entscheidung dokumentieren, sofern sie reversibel und mit den bestehenden Projektregeln vereinbar ist.

---

# 14. Grundprinzip

Das Projekt folgt diesem Ablauf:

Anforderung
→ kleine Planung
→ Implementierung durch den Sonnet-Hauptagenten
→ Selbsttest und Git-Diff-Prüfung
→ bei Risiko: unabhängiger Opus-Review
→ ggf. Nachbesserung durch den Hauptagenten
→ Dokumentation
→ Git-Commit
→ neues Arbeitspaket

Qualität ist wichtiger als maximale Agentenparallelität.

Ein Agent wird nur eingesetzt, wenn sein Nutzen den zusätzlichen Aufwand rechtfertigt.