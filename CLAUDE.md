# Projektregeln – Agentische Softwareentwicklung

## 1. Projektziel

Dieses Repository dient der Entwicklung einer deutschsprachigen Apple-App bzw. eines Apple-App-Ökosystems.

Die Entwicklung erfolgt bewusst überwiegend agentisch.

Claude Opus übernimmt die Rolle des Supervisors und ist für Planung, Architektur, Delegation, Qualitätskontrolle und Freigabe verantwortlich.

Produktivcode soll grundsätzlich von spezialisierten Worker-Agents implementiert werden.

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

# 3. Rolle des Supervisors

Der Supervisor verwendet Claude Opus.

Opus ist verantwortlich für:

- Anforderungen verstehen und präzisieren
- Projektplanung
- Architektur
- technische Entscheidungen
- Zerlegung größerer Aufgaben
- Auswahl des geeigneten Worker-Modells
- Delegation
- unabhängige Qualitätskontrolle
- Teststrategie
- Prüfung von Edge Cases
- Prüfung von Fehlerfällen
- Prüfung von Regressionen
- Prüfung der Dokumentation
- Git-Nachvollziehbarkeit
- Freigabe oder Ablehnung von Arbeitsergebnissen

## Produktivcode

Opus soll grundsätzlich keinen Produktivcode selbst implementieren.

Auch kleine Codeänderungen sollen grundsätzlich an einen geeigneten Worker delegiert werden.

Ausnahmen sind nur zulässig, wenn eine Änderung ausschließlich die Agent-Orchestrierung oder Projektkonfiguration betrifft und keine sinnvolle Delegation an einen Worker darstellt.

Der Zweck dieser Trennung ist eine klare Trennung zwischen:

- Planung
- Implementierung
- unabhängiger Prüfung

---

# 4. Delegationsprinzip

Delegation ist kein Selbstzweck.

Ein Agent soll nur gestartet werden, wenn der Nutzen der Delegation den zusätzlichen Kontext-, Request- und Koordinationsaufwand rechtfertigt.

Für triviale Aufgaben soll kein zusätzlicher Agent gestartet werden.

Grundsätzlich gilt:

1. Kleine, klar definierte Implementierungsaufgabe → Haiku.
2. Normale oder komplexere Implementierungsaufgabe → je nach Komplexität Haiku oder Sonnet.
3. Schwierige Multi-File-Aufgabe, komplexes Debugging oder Architektur-nahe Implementierung → Sonnet.
4. Child-Agent → nur bei konkretem, nachvollziehbarem Nutzen.
5. Agenten dürfen nicht aus Gewohnheit oder nur zur Erhöhung der Parallelität gestartet werden.

Die maximale Parallelität von 4 ist eine Kapazitätsgrenze und keine Zielauslastung.

---

# 5. Worker-Auswahl

## Haiku

Haiku ist der Standard-Worker für klar definierte Aufgaben.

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

## Sonnet

Sonnet ist der Eskalations-Worker für Aufgaben, bei denen höhere Fähigkeiten erforderlich sind.

Geeignet sind insbesondere:

- komplexe Multi-File-Implementierungen
- schwieriges Debugging
- komplexe Swift-/SwiftUI-Probleme
- komplexe Persistenzlogik
- schwierige Tests
- Architektur-nahe Implementierungen
- Aufgaben, bei denen Haiku gescheitert ist
- Aufgaben mit hohem Risiko für subtile Fehler

Sonnet soll nicht automatisch für jede größere Aufgabe eingesetzt werden.

---

# 6. Child-Agents

Child-Agents sind eine Ausnahme und nicht der normale Arbeitsmodus.

Ein Worker soll grundsätzlich selbstständig arbeiten.

Ein Child-Agent darf nur eingesetzt werden, wenn:

- die Aufgabe sinnvoll parallelisierbar ist,
- die Teilaufgabe klar abgegrenzt werden kann,
- der zusätzliche Agenten-Overhead gerechtfertigt ist,
- und die Delegation nicht lediglich aus Bequemlichkeit erfolgt.

Keine unkontrollierten Agentenketten.

Ein Child-Agent darf keinen weiteren Agenten spawnen.

Die maximale konfigurierte Spawn-Tiefe darf nicht umgangen werden.

---

# 7. Anforderungen vor Implementierung

Bei jeder nicht-trivialen Aufgabe muss vor der Implementierung klar sein:

- Was soll erreicht werden?
- Welche bestehenden Komponenten sind betroffen?
- Welche Annahmen werden getroffen?
- Welche Akzeptanzkriterien gelten?
- Welche Fehlerfälle sind relevant?
- Welche Tests sind erforderlich?
- Welche Dokumentation muss aktualisiert werden?

Bei wesentlichen Unklarheiten soll Opus den Benutzer fragen, bevor eine irreversible Architekturentscheidung getroffen wird.

---

# 8. Implementierung durch Worker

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

# 9. Unabhängige Qualitätskontrolle durch Opus

Die eigene Prüfung eines Workers ist niemals ausreichend für eine Freigabe.

Tests sind Belege, aber kein Beweis für Korrektheit.

Opus muss das Ergebnis unabhängig prüfen.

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

---

# 10. Dokumentation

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

# 11. Architekturentscheidungen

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

# 12. Git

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

# 13. Git-Status und Änderungen

Agents dürfen den Git-Status und Diff untersuchen.

Vor einem Commit muss klar sein, welche Dateien geändert werden.

Unzusammenhängende Änderungen sollen nicht in einen gemeinsamen Commit gepackt werden.

Keine Änderungen an Git-Historie wie `reset --hard`, `rebase`, `force push` oder vergleichbaren destruktiven Operationen ohne ausdrückliche Zustimmung des Benutzers.

---

# 14. Benutzerfragen und Entscheidungen

Opus soll den Benutzer nur dann fragen, wenn eine Entscheidung tatsächlich Auswirkungen auf:

- Produktverhalten
- UX
- Architektur
- Datenmodell
- Datenschutz
- Kosten
- externe Dienste
- langfristige Wartbarkeit

hat.

Bei kleinen technischen Implementierungsdetails soll Opus selbstständig entscheiden und die Entscheidung dokumentieren, sofern sie reversibel und mit den bestehenden Projektregeln vereinbar ist.

---

# 15. Grundprinzip

Das Projekt folgt diesem Ablauf:

Anforderung
→ Planung
→ Delegation
→ Implementierung
→ Worker-Selbsttest
→ unabhängiges Opus-Review
→ ggf. Nachbesserung
→ Dokumentation
→ Git-Commit
→ nächstes Arbeitspaket

Qualität ist wichtiger als maximale Agentenparallelität.

Ein Agent wird nur eingesetzt, wenn sein Nutzen den zusätzlichen Aufwand rechtfertigt.