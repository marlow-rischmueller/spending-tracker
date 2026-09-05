# P9.1 Schritt 11 – Replan: T-34 verfehlt den 250-ms-Zielwert in der vollständigen Prüfkette

- Status: **Aufgelöst – die in Abschnitt 7.4 empfohlene Architektur wurde implementiert und
  bestätigt.** Isolierte Abschlussmessung nach der Implementierung: T-34 Median **210,277 ms**
  (< 250 ms), T-35 Median **12,796 ms** (< 20 ms). Details, vollständiger Testumfang und Rohlogs:
  `docs/testing/README.md` Abschnitt „Testgruppen in P9.1 Schritt 11 (Abschlussmessung)"; Commit
  `P9.1 Schritt 11: Abschlussmessung und Dokumentation`. Der ursprüngliche `REPLAN_REQUIRED`-Zustand
  und die vollständige Diagnose unten bleiben zur Nachvollziehbarkeit unverändert erhalten.

  Dieses Dokument liefert die kontrollierte Diagnose des dominierenden Jahresabrufs (Abschnitte 1–6),
  eine zunächst zu optimistische Erstbewertung der Gegenmaßnahme „Option A", deren Korrektur
  (Abschnitt 7.0) und einen dazu eingeholten, rein lesenden Opus-Architektur-Review (Abschnitt 7.3)
  samt der daraus abgeleiteten Empfehlung des Hauptagenten (Abschnitt 7.4). Diese Empfehlung wurde
  inzwischen (siehe oben) umgesetzt und mit genau einem isolierten T-34- sowie einem isolierten
  T-35-Lauf bestätigt.
- Bezug: `docs/reviews/p9-1-schritt-11-kurzplan.md` Abschnitt 1.1 (Reihenfolge/Isolation der
  Pflichtmessungen), `docs/reviews/p9-1-akzeptanzmatrix.md` Abschnitt 10.3 (T-34, R-1),
  `docs/reviews/p9-1-schritt-10-replan.md` (Vorgänger-Diagnose desselben Befunds, Methodik
  übernommen), `Sources/AusgabenPersistenz/AusgabeRepository+SwiftDataSpeicher.swift`.
- Anlass: Die für Schritt 11 einmalig ausgeführte vollständige Prüfkette (`scripts/pruefen.sh`) ist
  fehlgeschlagen – T-34 (`AuswertungsPerformanceTests.testAuswertungsaggregat`) maß darin einen Median
  von 251,603 ms, oberhalb des unveränderten 250-ms-Zielwerts. Weder die vollständige Prüfkette noch
  T-34 oder T-35 wurden im Rahmen dieser Diagnose erneut ausgeführt.

---

## 1. Fehlgeschlagener Prüfkettenlauf (unverändert übernommen)

**Lauf:** `bash scripts/pruefen.sh`, einmalig, ruhiges System, kein Simulator, keine parallele
UI-/Build-Last. Exit-Code 1. Vollständiges Rohprotokoll (2.046 Zeilen, 813 Tests in 98 Suiten, 1
Issue):
`docs/reviews/p9-1-schritt-11-nachtrag-logs/pruefen-vollstaendig.log`.

| Test | Median | Minimum | Maximum | Ergebnis |
|---|---|---|---|---|
| **T-34** – Auswertungsaggregat (Kalenderjahr, inkl. Händlerverteilung) | **251,603 ms** | 245,837 ms | 253,017 ms | **fehlgeschlagen** (Ziel < 250 ms) |
| T-35 – `HaendlerRepository.alle` (300, mit Logo-Deskriptoren) | 13,023 ms | 12,951 ms | 14,138 ms | bestanden (Ziel < 20 ms) |

Dieser Lauf ist die in der Prüfkette enthaltene, nicht isoliert protokollierte Ausführung
(Kurzplan Abschnitt 1.1) – kein zweiter Lauf wurde durchgeführt. Die isolierten
Abschlussmessungen aus Kurzplan-Schritt 3 waren dadurch nicht mehr zulässig und wurden nicht
ausgeführt.

---

## 2. Diagnosemethode

**Ziel:** den in T-34 verwendeten Jahresabruf (`AusgabeRepository.suchen(...)` für den vollen
Kalenderjahr-Zeitraum 2029, ohne weitere Filterfelder) kontrolliert in seine Teilschritte zerlegen, um
die nächste Gegenmaßnahme auf gemessenen statt vermuteten Kosten zu stützen.

**Temporärer Diagnosetest** (vollständig entfernt nach dem Lauf, keine dauerhafte Testcode- oder
Produktcodeänderung): `Tests/AusgabenPersistenzTests/Schritt11K14DiagnoseTests.swift`. Über
`@testable import AusgabenPersistenz` wurden zwei temporäre Methoden als `extension SwiftDataSpeicher`
**innerhalb der Testdatei selbst** ergänzt (keine Änderung an
`AusgabeRepository+SwiftDataSpeicher.swift`):

- `schritt11DiagnoseZerlegung(vonUTC:bisUTC:)` – misst alle sechs angeforderten Phasen **innerhalb
  einer einzigen Actor-isolierten Methode** (kein zusätzlicher Actor-Hop je Wiederholung), analog der
  D-2-Zerlegung aus `docs/reviews/p9-1-schritt-10-replan.md` Abschnitt 3.3, die dort deutlich additiv
  konsistentere Ergebnisse lieferte als getrennte Testaufrufe mit je eigenem `fixtureSpeicher()`.
- `schritt11DiagnoseUnsortiert(vonUTC:bisUTC:)` – rein diagnostischer Vergleichspfad: identischer
  Fetch, identische (No-op-)Filterung, identisches Domain-Mapping, aber **ohne** Sortierschlüssel,
  Sortierung oder Permutation.

Grund für die Actor-interne Bündelung: `[SDAusgabe]` (ein SwiftData-`@Model`) ist nicht `Sendable` und
kann die Actor-Grenze nicht verlassen – eine Zerlegung mit einem separaten Actor-Aufruf je Phase wäre
zwar möglich gewesen, hätte aber laut der bereits in Schritt 10 dokumentierten Beobachtung (dort:
17,4 ms unerklärte Diskrepanz zwischen Einzel- und Blockmessung) eine schlechtere additive Konsistenz
erwarten lassen.

**Messmethode** (identisch zur bestehenden `gemesseneDauern`-Konvention): ein ungestoppter
Warm-up-Durchlauf, danach fünf gestoppte Wiederholungen je Pfad; Median/Minimum/Maximum. Keine
`#expect`- oder Protokollierungsaufrufe innerhalb eines gemessenen Blocks. Korrektheitsprüfung
(Trefferzahl, ID-Menge, Gesamtsumme) ausschließlich am Warm-up-Ergebnis, außerhalb jeder Zeitmessung.
Ruhiges System, kein Simulator, keine UI-Tests, kein paralleler Build-/Testprozess,
`swift test --filter Schritt11K14DiagnoseTests --no-parallel` (Exit-Code 0, 1 Test, 1 Suite,
bestanden). Vollständiges Rohprotokoll:
`docs/reviews/p9-1-schritt-11-nachtrag-logs/schritt11-k14-diagnose-zerlegung.log`.

**Weder T-34 noch T-35 noch die vollständige Prüfkette wurden im Rahmen dieser Diagnose erneut
ausgeführt.**

---

## 3. Messergebnisse

Alle Werte aus fünf Wiederholungen nach einem Warm-up, auf demselben dateibasierten
K14-Referenzbestand (`Fixtures/Referenzbestand/`), demselben Jahreszeitraum (2029) wie T-34.

### 3.1 Zerlegung in sechs Phasen (eine Actor-Methode, ein Aufruf je Wiederholung)

| Phase | Median | Minimum | Maximum |
|---|---|---|---|
| Roher SwiftData-Fetch (Zeitraum-/Papierkorb-Prädikat) | **125,109 ms** | 123,829 ms | 127,707 ms |
| Verbleibende Swift-Filterung | 0,000042 ms | 0,000041 ms | 0,000042 ms |
| Sortierschlüssel-Extraktion | 8,231 ms | 8,081 ms | 8,285 ms |
| Sortierung (`.datumAbsteigend`) | 9,929 ms | 9,910 ms | 9,954 ms |
| Permutation der ursprünglichen Zeilen | 0,679 ms | 0,643 ms | 0,773 ms |
| Domain-Mapping nach `[Ausgabe]` | 57,396 ms | 57,180 ms | 57,526 ms |
| **Summe der sechs Phasenmediane** | **201,344 ms** | – | – |

**Dokumentierte Grenze zur Swift-Filterung (keine Lücke, kein Messfehler):** T-34s `AusgabenFilter`
setzt für den Jahresabruf ausschließlich `zeitraum`; `kategorieID`, `unterkategorieID`, `haendlerID`,
`zahlungsquelleID`, `herkunft` und `volltext` sind alle `nil`. Dieselbe Kette wie in
`suchen(...)` durchläuft für dieses konkrete Szenario deshalb keine einzige zusätzliche
`.filter { ... }`-Anwendung – die gemessenen ~42 Nanosekunden sind der reine Messoverhead zweier
`ContinuousClock.now`-Aufrufe ohne Arbeit dazwischen, kein erfundener Ersatzwert. Alle sechs Phasen
waren wie gefordert einzeln messbar; keine Phase musste wegen Sichtbarkeit oder Actor-Isolation
zusammengelegt werden.

### 3.2 Vergleichspfade (bündelte A/B-Messung, ebenfalls fünf Wiederholungen nach Warm-up)

| Pfad | Median | Minimum | Maximum |
|---|---|---|---|
| **Unsortierter Vergleichspfad** (Fetch + Mapping, **ohne** Sortierschlüssel/Sortierung/Permutation) | **186,710 ms** | 184,315 ms | 188,707 ms |
| **Vollständiger Jahresabruf über `suchen(...)`** (echter, unveränderter Produktionspfad, Vergleichswert) | **213,048 ms** | 207,786 ms | 220,676 ms |

**Korrektheit des unsortierten Vergleichspfads** (außerhalb der Messung geprüft, am
Warm-up-Ergebnis): Trefferzahl identisch zur unabhängig aus dem Referenzbestand berechneten
Erwartung; Ergebnis als **ID-Menge** identisch zur sortierten Referenz (`Set<UUID>`-Vergleich);
Gesamtsumme (`betrag.cent`, aufsummiert) identisch. **Keine Reihenfolgegleichheit wurde geprüft oder
behauptet** – der unsortierte Pfad ist ausdrücklich keine freigegebene Produktlösung, sondern zeigt
nur den Kostenanteil der Ergebnisreihenfolge.

---

## 4. Beobachtungen (deskriptiv, von Schlussfolgerungen getrennt)

- **Der rohe Fetch (125,109 ms) ist die mit Abstand größte Einzelphase** – rund 62 % der Summe der
  sechs Phasenmediane (201,344 ms) und rund 59 % des vollständigen `suchen(...)`-Vergleichswerts
  (213,048 ms).
- **Domain-Mapping (57,396 ms) ist die zweitgrößte Einzelphase** – rund 29 % der Phasensumme, mehr als
  das Dreifache der gesamten Sortiermaschinerie (Schlüssel-Extraktion + Sortierung + Permutation =
  18,839 ms, rund 9 % der Phasensumme).
- **Die Sortiermaschinerie ist nach der bereits in P9 durchgeführten Optimierung (Wertetyp-Extraktion
  statt direktem `@Model`-Komparator) klein, nicht dominant.** Der damalige Befund
  (`docs/reviews/p9-k14-variante-b-befund.md`: Sortierung war ~230 von ~443 ms, also der dominante
  Anteil) gilt für die **alte**, bereits ersetzte Implementierung und ist auf den heutigen Code nicht
  übertragbar.
- **Direkter A/B-Vergleich (Abschnitt 3.2) zeigt eine größere Differenz (26,338 ms) als die Summe der
  drei Einzelphasen der Sortiermaschinerie (18,839 ms).** Dieselbe Art von additiver Inkonsistenz wie
  bereits in `docs/reviews/p9-1-schritt-10-replan.md` Abschnitt 3.3.1 (Beobachtung 2) dokumentiert –
  getrennt gemessene Einzelphasen innerhalb derselben Actor-Methode addieren sich hier nicht exakt zur
  bündig gemessenen Differenz zweier vollständiger Pfade.
- **Der vollständige `suchen(...)`-Vergleichswert (213,048 ms) liegt 11,704 ms über der Summe der
  sechs Phasenmediane (201,344 ms).** Diese Differenz ist nicht ursächlich erklärt (siehe Grenzen,
  Abschnitt 5) – möglich sind Cache-Zustand, Systemhintergrundlast zwischen den nacheinander
  gemessenen Blöcken, oder ein realer, hier nicht weiter zerlegter Zusatzaufwand beim Durchlaufen der
  privaten `sortiereMitTieBreak(_:nach:)`-Funktion selbst (die Diagnose reimplementiert deren Logik
  identisch, ruft aber nicht dieselbe `private` Funktion auf, da diese außerhalb ihrer Datei nicht
  sichtbar ist – siehe Abschnitt 5).
- **Referenzbestand für das geprüfte Jahr 2029:** laut Testaufbau-Prüfung (bestanden) exakt die aus dem
  Referenzbestand unabhängig berechnete Trefferzahl; laut Dokumentation
  (`docs/architecture/persistenz-schema.md`) sind die 25.000 Ausgaben auf 5 Jahre verteilt, also rund
  5.000 Ausgaben für das geprüfte Jahr – der genaue Zahlenwert wurde nicht separat protokolliert, war
  aber Gegenstand der bestandenen Korrektheitsprüfung.

---

## 5. Messgrenzen

- **`sortiereMitTieBreak(_:nach:)` selbst ist `private` an ihre Datei gebunden** und daher außerhalb
  von `AusgabeRepository+SwiftDataSpeicher.swift` – auch über `@testable import` – nicht aufrufbar
  (`private` wird von `@testable` nicht auf `internal` angehoben). Die Diagnose reimplementiert
  deshalb identische Sortierschlüssel-Extraktion, Sortierlogik (`.datumAbsteigend`-Fall) und
  Permutation eigenständig in der temporären Testdatei, statt die Produktionsfunktion direkt
  aufzurufen. Beide Fassungen sind Zeile für Zeile identisch mit dem Produktionscode zum Zeitpunkt
  dieser Diagnose; eine künftige, unbemerkte Abweichung zwischen beiden ist eine strukturelle Grenze
  dieses Vorgehens, kein beobachteter Fehler.
- **Alle sechs Phasen liefen in einer Sitzung, unmittelbar nacheinander**, nicht als über mehrere
  Prozessstarts gemittelte Serie – ein einzelner Systemhintergrundeffekt könnte mehrere Werte
  gleichzeitig verschoben haben, ohne dass diese Diagnose das erkennen könnte (dieselbe Einschränkung
  wie in `p9-1-schritt-10-replan.md` Abschnitt 3.2).
- **Die 11,704-ms-Diskrepanz zwischen Phasensumme und vollständigem Vergleichswert (Abschnitt 4) bleibt
  ausdrücklich ungeklärt**, ebenso die 7,499-ms-Diskrepanz zwischen der A/B-Sortierdifferenz
  (26,338 ms) und der Phasensumme der Sortiermaschinerie (18,839 ms). Keine der beiden Differenzen
  wird hier ursächlich erklärt oder durch einen erfundenen Wert geschlossen.
- **Domain-Mapping wurde nicht weiter zerlegt** (z. B. in `leseMetadaten`, `Geldbetrag`-Konstruktion,
  `Kalendertag`-Konstruktion je Zeile) – das war nicht Gegenstand dieses Auftrags, der ausdrücklich nur
  den Jahresabruf inklusive seiner Sortiermaschinerie zerlegt. Domain-Mapping bleibt mit 57,396 ms ein
  dokumentierter, aber hier nicht weiter untersuchter Kostenblock.
- **Der rohe Fetch (125,109 ms) wurde nicht weiter zerlegt** (SQL-Prädikatauswertung vs.
  Objektmaterialisierung je Zeile) – ebenfalls außerhalb des mit diesem Auftrag abgegrenzten Umfangs.

---

## 6. Vergleich sortiert/unsortiert – Einordnung

| Größe | Wert |
|---|---|
| Vollständiger `suchen(...)`-Pfad (sortiert, Produktionscode) | 213,048 ms |
| Unsortierter Vergleichspfad (Fetch + Mapping, kein Sortieraufwand) | 186,710 ms |
| **Differenz – Kostenanteil der Ergebnisreihenfolge (A/B, bündig gemessen)** | **26,338 ms** |
| Zum Vergleich: Summe der drei Einzelphasen Schlüssel/Sortierung/Permutation | 18,839 ms |

Die Ergebnisreihenfolge (Sortierschlüssel-Extraktion, Sortierung, Permutation zusammen) trägt je nach
Messverfahren **rund 19 bis 26 ms** zum Jahresabruf bei – ein greifbarer, aber nicht der dominante
Anteil (Fetch und Domain-Mapping zusammen tragen rund 182 ms, also den weit überwiegenden Rest).

**Bezug zur benötigten Marge:** T-34 verfehlte den Zielwert in der Prüfkette um 1,603 ms
(251,603 ms gegen 250 ms). Selbst eine vorsichtige, nur teilweise Reduktion der gemessenen
19–26 ms der Sortiermaschinerie liegt komfortabel über dieser sehr kleinen erforderlichen Marge.

---

## 7. Empfehlung

### 7.0 Korrektur der ursprünglichen Option-A-Bewertung (vor der Opus-Konsultation)

Die erste Fassung dieses Abschnitts empfahl Option A als „gemessen ausreichend“ und unterließ auf
dieser Grundlage die Opus-Konsultation. Diese Einschätzung war **nicht ausreichend belegt** und wird
hiermit korrigiert, bevor irgendeine Empfehlung erneuert wird:

1. **Die Messung weist nicht aus, welcher Anteil der 8,231 ms Sortierschlüssel-Extraktion allein auf
   `id.uuidString` entfällt.** Es wurde nie eine separate Messung mit und ohne `idString`-Berechnung
   durchgeführt – die genannte „Einsparung“ war eine unbelegte Vermutung, keine Ableitung aus
   Abschnitt 3.
2. **Der Referenzbestand verteilt rund 5.000 Jahresausgaben auf rund 365 Tage** – im Mittel rund 14
   Ausgaben je Kalendertag. Bei `.datumAbsteigend` ist ein Datumsgleichstand damit **der Normalfall,
   nicht die Ausnahme**. Die ursprüngliche Aussage, der Tie-Break werde „nur selten“ ausgewertet, ist
   für diese Fixture-Struktur unplausibel und durch nichts belegt.
3. **Eine naive „verzögerte“ Berechnung direkt im Sortier-Comparator wäre riskant.** Würde
   `id.uuidString` erst innerhalb der `sort { ... }`-Vergleichsfunktion bei jedem tatsächlichen
   Gleichstand neu berechnet, könnte dieselbe Zeile bei `O(n log n)` Vergleichen **mehrfach** neu
   formatiert werden – bei einem Gleichstand als Normalfall (Punkt 2) potenziell **öfter** als die
   heutige, einmalige Vorab-Extraktion. Das brächte genau das bereits in P9 behobene
   Comparator-/Modellzugriffsproblem in neuer Form zurück (siehe Kommentar in
   `AusgabeRepository+SwiftDataSpeicher.swift`: „ein wiederholter @Model-Zugriff während der
   `O(n log n)`-Vergleiche … die mit Abstand dominante Kostenstelle“).
4. **`reserveCapacity` vor einem direkt durch `.map` erzeugten Array ist kein konkret beschriebener
   Fix.** `urspruenglich.enumerated().map { ... }` erzeugt das Zielarray bereits mit aus der
   Eingabegröße abgeleiteter Kapazität; ein vorheriges `reserveCapacity` auf einem so konstruierten
   Array setzt einen alternativen, nicht-`.map`-basierten Aufbau voraus, der hier nicht beschrieben
   wurde. Der Kandidat entfällt ersatzlos.
5. **Option A wird deshalb nicht mehr als „gemessen ausreichend“ bezeichnet und nicht mehr zur
   unmittelbaren Implementierung freigegeben empfohlen.**

**Option A – bestehende Suche lokal weiter optimieren, ohne Vertrag oder Reihenfolge zu ändern –
korrigierter Status: unbewiesener Prototyp, keine Empfehlung**

- **Erwartete Einsparung:** **nicht bekannt.** Weder der Anteil der `idString`-Formatierung an den
  8,231 ms noch eine tatsächliche Einsparung durch eine konkrete Änderung wurde gemessen. Jeder
  konkrete Vorschlag (z. B. eine güns­tigere, formatierungsfreie Tie-Break-Darstellung, die weiterhin
  **einmalig vor** der Sortierung statt im Comparator berechnet wird, um Punkt 3 nicht zu wiederholen)
  bleibt ein **unbewiesener Prototyp**, der vor jeder Integration eigenständig gegen die aktuelle
  Schlüsselbildung gemessen **und** fachlich auf identische Ergebnisreihenfolge geprüft werden müsste
  – mit dem vollständigen, unten (Punkt 7 der Korrektur) benannten Regressionsumfang, nicht nur einer
  Plausibilitätsannahme.
- **Vertrags-/Architekturauswirkung:** keine, sofern die Ergebnisreihenfolge tatsächlich identisch
  bleibt – das ist aber eine zu beweisende Eigenschaft eines konkreten Prototyps, keine automatische
  Folge „interner“ Änderungen.
- **Betroffene Aufrufer:** keiner, sofern das Ergebnis nachweislich unverändert bleibt.
- **Benötigte Regressionstests, falls ein Prototyp überhaupt verfolgt wird** (korrigiert – die
  ursprüngliche Aussage „keine neuen Tests nötig“ war falsch, da eine Änderung der internen
  Sortierlogik das beobachtbare Verhalten treffen **könnte** und deshalb bewiesen, nicht angenommen
  werden muss): mindestens
  - alle vier Sortierungsarten (`.datumAbsteigend`, `.datumAufsteigend`, `.betragAbsteigend`,
    `.betragAufsteigend`);
  - feste, kontrollierte UUIDs bei identischem Primärschlüssel (analog dem bestehenden Muster
    `festeIDNiedriger`/`festeIDHoeher`);
  - mehrere unterschiedliche Gleichstandsgruppen im selben Testbestand, nicht nur ein einzelnes Paar;
  - `limit` exakt an einer Tie-Grenze;
  - vollständige Ergebnisgleichheit (Reihenfolge, nicht nur Menge) gegen die bisherige Implementierung
    über einen unabhängig aufgebauten Vergleichsbestand.
- **Risiko:** ohne diesen Testumfang **nicht als gering einzustufen** – die ursprüngliche
  Risikobewertung „gering“ war eine Folge der unbelegten Annahme aus Punkt 2 und wird hiermit
  zurückgenommen.

**Option B – ausdrücklich sortierungsfreier Leseweg für Auswertungsaggregate**

- **Erwartete Einsparung:** **gemessen**, direkt über den A/B-Vergleich in Abschnitt 3.2/6:
  **26,338 ms** (kompletter Wegfall von Sortierschlüssel-Extraktion, Sortierung und Permutation).
- **Vertrags-/Architekturauswirkung:** **erheblich.** Erfordert eine neue Methode oder einen neuen
  Parameter am `AusgabeRepository`-Protokoll (`AusgabenDomain`), z. B. einen expliziten
  sortierungsfreien Lesepfad für aggregierende Aufrufer. Berührt das zentrale, in
  `docs/architecture/repository-vertraege.md` dokumentierte Repository-Protokoll sowie jede
  konforme Implementierung (`SwiftDataSpeicher`, Test-Doppelgänger `SpeicherFake`).
- **Betroffene Aufrufer:** Nur `AuswertungenLadezustand`/`AuswertungenAnsicht` dürften den neuen Pfad
  legitim verwenden. **Konkretes Risiko:** `UebersichtAnsicht` („Jüngste Ausgaben") und
  `AusgabenListeFilterleiste`/`AusgabenListeFilterUITests` verlassen sich auf `.datumAbsteigend` **in
  Kombination mit `limit`** – ein versehentlich unsortiert kombinierter `limit`-Aufruf lieferte eine
  beliebige, nicht die tatsächlich jüngsten/größten Ausgaben. Dieses Risiko ist real und nicht
  hypothetisch, da „jüngste N“ ohne Sortierung fachlich bedeutungslos wird.
- **Benötigte Regressionstests:** ein neuer Vertragstest für den sortierungsfreien Pfad (Ergebnis als
  Menge/Summe korrekt, keine Reihenfolgegleichheit behauptet); ein expliziter Test, der eine
  Kombination aus sortierungsfreiem Pfad und `limit` entweder verhindert (Typ-/API-Ebene) oder
  nachweislich ablehnt; volle Regression der bestehenden Sortier-, Limit- und Volltextsuche-Tests.
- **Risiko:** höher als Option A – Protokolländerung an einem zentralen, bereits in mehreren ADRs
  referenzierten Vertrag, mit einem konkreten Fehlnutzungspfad (`limit` + sortierungsfrei), der bei
  unzureichender Kapselung eine fachlich falsche „jüngste Ausgaben“-Anzeige erzeugen könnte.

### 7.2 Korrigierte Zwischenbewertung: keine der beiden Optionen ist ohne Weiteres freigebbar

Mit der Korrektur in Abschnitt 7.0 entfällt die Grundlage der ursprünglichen Empfehlung „Option A,
keine Opus-Konsultation nötig“:

- **Option A** ist kein „gemessen ausreichender“, kleinster Eingriff mehr, sondern ein unbewiesener
  Prototyp mit einem konkreten Rückfallrisiko (Punkt 3 aus 7.0: erneuter wiederholter Modellzugriff im
  Comparator) und einem nicht quantifizierten Einsparpotenzial.
- **Option B** bleibt die einzige Option mit einer **gemessenen** Einsparung (26,338 ms), trägt aber
  weiterhin die in Abschnitt 7.1 (ursprünglich) benannte Protokolländerung und das `limit`-Fehlnutzungsrisiko.

Da damit keine der beiden Optionen als eindeutig kleinster, hinreichend abgesicherter Schritt gelten
kann, ist dies exakt der im Auftrag vorgesehene Fall für eine gezielte, rein lesende Opus-Konsultation
zur Architekturfrage (Abschnitt 7.3).

### 7.3 Fremdnachweis: Opus-Architektur-Review (rein lesend, wörtlich/zusammengefasst übernommen)

**Auftrag:** genau ein frischer, rein lesender Opus-Reviewer, ausschließlich zur Architekturfrage der
K14-Gegenmaßnahme, gegen den tatsächlichen Code, die Repository-Verträge, `AuswertungenLadezustand`,
die P9.1-Akzeptanzmatrix und dieses Dokument. Kein Schreibzugriff, keine Testausführung, keine
weiteren Agents. Der Reviewer hat ausschließlich gelesen (Dateiliste am Ende dieses Abschnitts) und
`git status --short` sowie eine Aufzählung aller `suchen(...)`-Aufrufstellen und aller
`AusgabeRepository`-Konformitäten ausgeführt (beides rein lesende Shell-Kommandos).

**Terminologie-Hinweis des Reviewers (wichtig, im Folgenden übernommen):** Die Bezeichner
„Option A/B" (dieses Dokument) und „Variante A/B/C" (Konsultationsauftrag) sind gegenläufig belegt.
Der Reviewer verwendet ausschließlich die Auftragsbezeichnungen:

| Auftrag | Bezug zu diesem Dokument | Inhalt |
|---|---|---|
| **Variante A** | neue, engere Ausprägung von „Option B" | Neue, eng benannte, sortierungsfreie Repository-Methode ohne `limit` |
| **Variante B** | andere Ausprägung von „Option B" | Optionaler/nullbarer Sortierungsparameter am bestehenden `suchen(...)` |
| **Variante C** | „Option A" | Interne Optimierung in `sortiereMitTieBreak`, Vertrag unverändert |

**Antworten des Reviewers (zusammengefasst, Kernaussagen und Begründungen erhalten):**

1. **Passende Variante: A.** Präzedenzfall bereits im Projekt dokumentiert –
   `AusgabeRepository.gibtEsAktiveAusgabe()` löste dieselbe Problemklasse (leistungskritischer
   Sonderfall von `suchen(...)`) bereits durch eine eigene, engere Methode statt eines Parameters
   (`docs/architecture/repository-vertraege.md` Zeilen 127–147: „ist deshalb ein eigener, engerer
   Vertrag: … es wird nicht sortiert"). Änderungsradius klein und vollständig bekannt: genau drei
   `AusgabeRepository`-Konformitäten (`SwiftDataSpeicher`, `SpeicherFake`, `ZaehlenderAusgabenFake`).
   Reihenfolgeunabhängigkeit des Auswertungspfads **vollständig belegt, nicht angenommen**: alle acht
   Verbraucher von `ladezustand.ausgaben`/`vorperiodeAusgaben` geprüft – ausschließlich Summation,
   Zählung oder Dictionary-Akkumulation mit eigenem, bereits in P9 eingeführtem Tie-Break
   (`Auswertung.swift`); `Geldbetrag` ist strikt positiv (1–9.999.999.999 Cent), Teilsummen also
   monoton, kein reihenfolgeabhängiges Überlaufrisiko. Variante B abgelehnt: macht die fachlich
   sinnlose Kombination `sortierung: nil` + `limit` **darstellbar**, nur zur Laufzeit abfangbar –
   tauscht einen Compilerfehler gegen einen Laufzeitfehler bei gleichem Umsetzungsaufwand. Variante C
   allein unzureichend: die tatsächlich benötigte Marge ist nicht nur der Fehlbetrag (1,603 ms),
   sondern muss den empirisch belegten Kontextunterschied zwischen isoliertem Schritt-10-Lauf
   (235,974 ms) und Prüfkettenlauf (251,603 ms, ≈ 15,6 ms, nicht überlappende Wertebereiche) mit
   abdecken – Variante C hat eine absolute Obergrenze von 18,839 ms und entfernt die Kosten nur
   teilweise, Variante A entfernt die gesamten 18,8–26,3 ms strukturell.
2. **API-Absicherung:** die neue Methode trägt **weder `sortierung` noch `limit`** in der Signatur
   (`func ausgabenOhneReihenfolge(_ filter: AusgabenFilter) async throws -> [Ausgabe]`) – die
   Fehlnutzung `limit` + unsortiert ist damit **nicht formulierbar**, nicht nur unerwünscht. Zusätzlich:
   sprechender Name als Vertragsträger, Docstring mit expliziter Warnung. Ehrlich benannte Grenze:
   `[Ausgabe]` bleibt indizierbar (`.first`, `.prefix`), eine vollständig kapselnde Rückgabeform hält
   der Reviewer für unverhältnismäßig. Empfohlener Ausgleich: `SpeicherFake`/`ZaehlenderAusgabenFake`
   liefern für die neue Methode eine **absichtlich abweichende, aber deterministische** Reihenfolge
   (z. B. aufsteigend nach `id.uuidString`), damit eine versehentliche Reihenfolgeabhängigkeit eines
   Verbrauchers sofort einen Test rot macht.
3. **Eigene Methode statt Parameter: ja, eindeutig** – Begründung deckt sich mit Punkt 1/2.
4. **Filtersemantik: ausnahmslos alle sieben Felder wiederverwenden**, über eine **gemeinsame** private
   Extraktion (`gefilterteZeilen(_:) -> [SDAusgabe]`), die sowohl `suchen(...)` als auch die neue
   Methode aufrufen. Zwei getrennte Filterimplementierungen wären laut Reviewer „die wahrscheinlichste
   Fehlerquelle dieser gesamten Änderung" (stilles Auseinanderlaufen, Bruch von Invariante I-13/UC-09 –
   ein Posten könnte in „Größte Ausgaben" erscheinen, der in der Gesamtsumme fehlt). `nurPapierkorb`
   ausdrücklich nicht weglassen. Nicht wiederverwendet werden `validiertesLimit`, `sortiereMitTieBreak`
   und die `prefix`-Kürzung – genau diese Auslassungen sind die Gegenmaßnahme.
5. **Minimaler Testumfang** (vom Reviewer konkret benannt, hier vollständig übernommen):
   - **Vertragstests** (`AusgabeRepositoryVertragsTests`, gegen `SpeicherFake`): D-1 (jedes Filterfeld
     einzeln, ID-Menge/Anzahl identisch zu `suchen(...)`, **keine Reihenfolgegleichheit behauptet**),
     D-2 (mehrere Filterfelder kombiniert), D-3 (`nurPapierkorb` beide Richtungen), D-4
     (Whitespace-Volltext), D-5 (leeres Ergebnis/leerer Bestand), D-6 (Gesamtsumme neuer Pfad ==
     Gesamtsumme `suchen(...)`, I-13 als Test), D-7 (Fake liefert bewusst andere Reihenfolge als
     `.datumAbsteigend`, als eigener Test festgehalten).
   - **Persistenztests** (`AusgabeRepositoryPersistenzTests`, echtes SwiftData): P-1 (D-1/D-2 gegen
     echten Store), P-2 (Zeitraumgrenzen exakt auf `start`/`ende`, je einen Tag davor/danach), P-3
     (Papierkorb beide Richtungen), P-4 (Volltext inkl. Händlername), P-5 (**Regression:** alle
     bestehenden `suchen(...)`-Sortier-/`limit`-/Tie-Break-/Volltexttests laufen unverändert grün –
     Nachweis, dass die Extraktion `suchen(...)` nicht verändert hat).
   - **Ladezustandstests** (`AuswertungenLadezustandTests`): **L-1 (zwingend, siehe Befund B-2
     unten):** `ZaehlenderAusgabenFake` muss künftig beide Methoden zählen, die bestehenden
     T-28-Zusicherungen (`anzahlSuchenAufrufe == 3`/`== 6`) müssen auf die Gesamtzahl aller
     Lesezugriffe umgestellt werden, aufgeschlüsselt nach Methode. L-2 (Fake liefert für beide Methoden
     unterschiedliche Inhalte; `ausgaben`/`vorperiodeAusgaben` aus dem neuen, `groessteAusgaben`
     weiterhin aus dem sortierten Pfad in dessen Reihenfolge). L-3 (Fehlerpfad der neuen Methode landet
     im selben `catch`, bestehende Daten bleiben sichtbar). L-4 (Ladekoordinator: älterer, später
     abgeschlossener Durchlauf überschreibt keinen neueren – jetzt über zwei Methoden hinweg). L-5
     (`geladenerZeitraum` weiterhin aus `aktuellerFilter.zeitraum`).
6. **T-34 muss zwingend den neuen Pfad messen** – sonst bleibt T-34 bei ~251 ms, obwohl das Produkt
   schneller wäre; Präzedenz: `gibtEsAktiveAusgabe()` hat ebenfalls einen eigenen Performance-Test
   gegen den neuen Pfad. Phase 1 (Korrektheit) muss mitwandern und mengenbasiert formuliert werden.
   **Ausdrücklich keine weitere Strukturänderung an T-34**, insbesondere nicht das Entfernen der
   `tagesansicht`-Berechnung für Juni – das wäre Testabschwächung. Zwei dokumentierte, hier bewusst
   nicht zu behebende Messrealitäts-Lücken: T-34 berechnet eine `tagesansicht`, die das Produkt bei
   Jahreszeitraum gar nicht aufruft (misst zu viel); `AuswertungenLadezustand.laden(...)` setzt drei
   serialisierte Lesezugriffe ab (SwiftDataSpeicher ist ein `actor`, keine echte Parallelität), T-34
   misst nur einen davon (misst zu wenig) – als bekannte Grenze zu dokumentieren, nicht zu beheben.
7. **Keine kleinere, vertragsfreie Lösung empfohlen.** Fetch (125,109 ms) und Domain-Mapping
   (57,396 ms) wurden bewusst nicht zerlegt (Abschnitt 5 dieses Dokuments) – jeder Vorschlag dort wäre
   eine Vermutung. Variante C ist der einzige verhaltensgleich beweisbare vertragsfreie Kandidat (ein
   Vergleich der 16 UUID-Bytes als zwei Big-Endian-`UInt64` erzeugt dieselbe Totalordnung wie
   `id.uuidString`-Vergleich, da Bindestrichpositionen und ASCII-Ordnung übereinstimmen – entschärft
   Abschnitt 7.0 Punkt 3 bezüglich der Verhaltensgleichheit, **nicht** bezüglich der Einsparung), aber
   seine Obergrenze liegt in derselben Größenordnung wie der Messkontext-Unterschied selbst. Variante A
   bleibt die einzige Maßnahme mit einer gemessenen Einsparung, die Fehlbetrag, Messkontext-Unterschied
   und Streuung gemeinsam deutlich übersteigt.
8. **Urteil: `APPROVED`** – ausschließlich für die Architekturentscheidung (Variante A: eigene, eng
   benannte, sortierungsfreie Methode in `AusgabenDomain`, über eine mit `suchen(...)` geteilte
   Filterfunktion implementiert, ausschließlich für `AuswertungenLadezustand`s `hauptErgebnis`/
   `vorperiodeErgebnis`). **Keine Freigabe einer Implementierung, kein Abschluss von Schritt 11, hebt
   `REPLAN_REQUIRED` nicht auf.** Fünf benannte Bedingungen, ohne die die geprüfte Architektur nicht
   vorliegt: (1) gemeinsame Filterfunktion, keine zweite Implementierung; (2) kein `limit`-, kein
   `sortierung`-Parameter an der neuen Methode; (3) T-28 zählt beide Methoden; (4) T-34 misst **und**
   prüft den neuen Pfad ohne sonstige Strukturänderung; (5) `groessteAusgaben`, „Jüngste Ausgaben",
   Ausgabenliste, Papierkorb, Export/Import bleiben auf `suchen(...)`.

**Blockierende Befunde des Reviewers (vor jeder Umsetzung zu berücksichtigen):**

- **B-1** – Widerspruch im damaligen Entwurf dieses Dokuments: Abschnitt 8/9 verwiesen wörtlich auf
  „Option A (idString-Optimierung) … freigegeben und implementiert" – das widerspricht der Rücknahme
  in Abschnitt 7.0/7.2. **In dieser Fassung korrigiert (Abschnitt 8/9 unten).**
- **B-2** – `AuswertungenLadezustandTests` (T-28) zählt heute ausschließlich `suchen(...)`-Aufrufe;
  ohne Anpassung (L-1) würde die Umstellung zweier von drei Lesezugriffen die Pflichtzusicherung
  „Umschaltung löst keinen neuen Repository-Aufruf aus" (I-13/UC-09) stillschweigend auf ein Drittel
  ihrer Aussagekraft reduzieren, ohne dass ein Test rot würde.
- **B-3** – Zwei getrennte Filterimplementierungen sind zu vermeiden (siehe Punkt 4); die Extraktion
  einer gemeinsamen `gefilterteZeilen(_:)`-Funktion ist verpflichtend, nicht optional.

**Nachrangige, zu dokumentierende Befunde:** N-1 (Rückgabetyp bleibt indizierbar, Kapselung wäre
unverhältnismäßig, Ausgleich über absichtlich abweichende Fake-Reihenfolge); N-2 (T-34 bildet den
realen Bildschirmaufbau – drei serialisierte Lesezugriffe – nicht ab, siehe Punkt 6); N-3 (Variante C
bleibt sinnvolle Folgearbeit für die weiterhin sortierten Aufrufer, mit eigener Messung); N-4
(`UebersichtAnsicht` bleibt bewusst unverändert, obwohl fachlich zulässig – als Folgearbeit
vormerken); N-5 (Fetch + Domain-Mapping bleiben nach Variante A ~182 von ~213 ms – der Zielwert bleibt
dauerhaft knapp, eine spätere Zerlegung dieser beiden Blöcke ist die naheliegende nächste Diagnose,
ausdrücklich nicht Teil dieser Paketphase).

**Verbleibendes Risiko nach `APPROVED` (vom Reviewer benannt):** (1) T-34 kann trotz Variante A rot
bleiben – die erwarteten ~225 ms sind eine Ableitung aus zwei getrennten Messsitzungen, keine Messung
des kombinierten Zustands; tritt der Fehlschlag ein, ist die nächste Stufe die Zerlegung von Fetch und
Domain-Mapping, nicht Variante C. (2) Der K14-Zielwert bleibt dauerhaft knapp (N-5). (3) Zwei
Lesepfade sind dauerhaft zu pflegen; die gemeinsame Filterfunktion begrenzt, beseitigt aber nicht
vollständig das Drift-Risiko. (4) Ein grünes T-34 bleibt ein Nachweis über Repository-Abfrage plus
Aggregation, nicht über die tatsächliche Ladezeit der Auswertungsansicht (N-2) – als Grenze in
`docs/testing/README.md` festzuhalten. (5) G-6 (Kaltstart < 1,5 s) bleibt unabhängig davon offen.

**Geprüfte/ungeprüfte Risikofälle laut Reviewer:** durch den vorgeschlagenen Testumfang abgedeckt sind
Happy Path, alle Filterfelder einzeln/kombiniert, Zeitraumgrenzen inkl. UTC-Umrechnung, leere Zustände,
ungültige Volltext-Eingabe, Papierkorb-Zustandswechsel, Fehlerpfad im Ladezustand, Nebenläufigkeit auf
Ladezustandsebene, Regression der bestehenden `suchen(...)`-Semantik, Reihenfolgeabhängigkeit eines
Verbrauchers, Datenintegrität zwischen beiden Pfaden derselben Ansicht. Ausdrücklich **nicht**
abgedeckt und offen: Reihenfolgestabilität des SwiftData-Fetches ohne `SortDescriptor` über künftige
Verbraucher hinweg; Indizierung des Rückgabewerts durch künftigen Code (nur durch Namen/Konvention
abgesichert); reale Ladezeit der Auswertungsansicht; Speicherverbrauch; Verhalten jenseits von 25.000
Ausgaben; Persistenzfehler während der Abfrage (gleichbleibendes, kein neues Risiko gegenüber
`suchen(...)`).

**Vom Reviewer gelesene/geprüfte Quellen (Auszug, vollständige Liste im Agentenprotokoll):**
`AusgabeRepository+SwiftDataSpeicher.swift`, `AusgabeRepository.swift`, `AusgabenFilter.swift`,
`AusgabenSortierung.swift`, `AusgabenSuchfehler.swift`, `Auswertung.swift`,
`AuswertungsFilterkontext.swift`, `AuswertungenLadezustand.swift`, `repository-vertraege.md`,
`AuswertungsPerformanceTests.swift`, `AuswertungenLadezustandTests.swift`, `SpeicherFake.swift`,
`UebersichtAnsicht.swift`, `AusgabenListeAnsicht.swift`, `SwiftDataSpeicher.swift`,
`AusgabeMapping.swift`, `Geldbetrag.swift`, `p9-1-akzeptanzmatrix.md`, `docs/testing/README.md`,
`p9-1-schritt-11-kurzplan.md`; `git status --short`; vollständige Aufzählung aller
`suchen(`-Aufrufstellen und aller `AusgabeRepository`-Konformitäten. Ausdrücklich nicht geprüft:
UI-Tests, `scripts/pruefen.sh`, Migration/Schema, Logo-Import, sonstige P9.1-Schritte – kein
Gesamt-Review.

### 7.4 Empfehlung des Hauptagenten nach Opus-Konsultation (nicht implementiert)

Der Hauptagent übernimmt die Architekturempfehlung des Reviewers (Variante A) als Grundlage der
nächsten Umsetzungsphase, mit folgenden Präzisierungen gegenüber den Anforderungen dieser Sitzung:

**Gewählte Architektur:** eine neue, eng benannte Methode am `AusgabeRepository`-Protokoll
(`AusgabenDomain`), z. B. `ausgabenOhneReihenfolge(_ filter: AusgabenFilter) async throws -> [Ausgabe]`
– **ohne** `sortierung`- und **ohne** `limit`-Parameter, damit die Kombination „unsortiert + `limit`"
strukturell nicht darstellbar ist (erfüllt die Vorgabe „API bevorzugen, die `limit` + unsortiert
strukturell unmöglich macht"). Implementiert in `AusgabeRepository+SwiftDataSpeicher.swift` über eine
mit `suchen(...)` geteilte, neu zu extrahierende private Funktion `gefilterteZeilen(_:)`, die exakt die
bestehende Fetch-/Filterkette (SQL-Prädikat + alle Swift-`.filter`-Anwendungen) kapselt. **Der
bestehende `suchen(_:sortierung:limit:)`-Vertrag und sein Verhalten bleiben für alle bisherigen
Aufrufer unverändert** – der Reviewer nennt keinen Grund, der dagegen spräche; die Extraktion ist eine
reine interne Umstrukturierung ohne Signatur- oder Verhaltensänderung von `suchen(...)` selbst.

**Ausschließliche Verwendung:** `AuswertungenLadezustand.laden(...)`, die beiden Aufrufe für
`hauptErgebnis` und `vorperiodeErgebnis` (Zeilen 69/70 laut Reviewer). **Nicht** umzustellen:
`groessteErgebnis` (benötigt `.betragAbsteigend` + `limit`), `UebersichtAnsicht` (bewusst als
Folgearbeit zurückgestellt, N-4), `AusgabenListeAnsicht`, `PapierkorbAnsicht`, `ErfassungAnsicht`,
`ImportAnsicht`, `ExportErzeugung`, `PapierkorbBereinigung` – alle bleiben unverändert auf
`suchen(...)`.

**T-34-Anpassung (verpflichtend vor jedem neuen Entscheidungslauf):** Der Messblock in
`testAuswertungsaggregat` ruft für `jahresausgaben`/`ausgaben` künftig `ausgabenOhneReihenfolge(filter)`
statt `suchen(filter, sortierung: .datumAbsteigend)` auf – **das ist der tatsächlich im Produkt
verwendete Pfad, den T-34 messen muss.** Die vorgelagerte Phase-1-Korrektheitsprüfung wandert mit und
wird mengenbasiert (mit `Set<UUID>` statt Reihenfolge) neu formuliert. **Keine sonstige
Strukturänderung an T-34** – insbesondere bleibt die `tagesansicht`-Berechnung für Juni erhalten, auch
wenn sie laut Reviewer (N-2) im Produkt bei Jahreszeitraum nicht ausgeführt wird; ein Entfernen wäre
Testabschwächung, keine Gegenmaßnahme.

**Keine garantierte Einsparung.** Die vorliegende unsortierte Diagnosemessung (Abschnitt 3.2/6,
26,338 ms) ist ein **begrenzter Prototypnachweis** auf einem separat konstruierten Diagnosepfad, keine
Messung des tatsächlich integrierten neuen Produktionspfads. Der Reviewer leitet daraus einen
plausiblen Zielwert von ca. 225 ms im Prüfkettenkontext ab – **das ist eine Ableitung aus zwei
getrennten Messsitzungen, kein gemessener kombinierter Wert.** Erst die tatsächliche Implementierung
und **ein** neuer, isoliert protokollierter T-34-Lauf zeigen, ob der 250-ms-Zielwert unterschritten
wird. **Keine Grenzwertänderung.**

**Erforderlicher Testumfang (konkret, unverändert von Abschnitt 7.3 Punkt 5 übernommen):**
Vertragstests D-1 bis D-7 (`AusgabeRepositoryVertragsTests`, gegen `SpeicherFake`), Persistenztests
P-1 bis P-5 (`AusgabeRepositoryPersistenzTests`, echtes SwiftData), Ladezustandstests L-1 bis L-5
(`AuswertungenLadezustandTests`) – **L-1 ist verpflichtend** und behebt zugleich Befund B-2 (T-28 muss
beide Methoden zählen).

**Implementierungs- und Stopp-Punkte für das spätere Sonnet-Paket** (dieses Dokument trifft keine
dieser Handlungen selbst):

1. `AusgabeRepository`-Protokoll um `ausgabenOhneReihenfolge(_:)` erweitern (`AusgabenDomain`).
2. `gefilterteZeilen(_:)` aus `suchen(...)` extrahieren; `suchen(...)` und die neue Methode rufen
   beide dieselbe Funktion auf. **Stopp**, falls sich dabei am Verhalten von `suchen(...)` irgendetwas
   ändert (Regressionstests P-5 müssen unverändert grün bleiben) – dann `REVISION_REQUIRED` für die
   Extraktion selbst, keine Weiterarbeit an der neuen Methode.
3. `SpeicherFake` und `ZaehlenderAusgabenFake` um die neue Methode ergänzen, mit absichtlich
   abweichender, deterministischer Reihenfolge (Reviewer-Empfehlung 2.4).
4. `AuswertungenLadezustand.swift` umstellen (nur `hauptErgebnis`/`vorperiodeErgebnis`).
5. T-28 (`AuswertungenLadezustandTests`) korrigieren: beide Methoden zählen, Zusicherung auf die
   Gesamtzahl aller Lesezugriffe (weiterhin `== 3`/`== 6`) plus Aufschlüsselung nach Methode (L-1/B-2).
   **Stopp**, falls diese Zusicherung nicht sauber auf beide Methoden aufgeteilt werden kann, ohne die
   ursprüngliche I-13/UC-09-Aussage abzuschwächen – dann `REVISION_REQUIRED`.
6. D-1 bis D-7, P-1 bis P-5, L-2 bis L-5 schreiben und grün bekommen.
7. T-34 anpassen (siehe oben). **Stopp**, falls Phase 1 (Korrektheit) nach der Umstellung nicht
   mengenbasiert grün wird – kein Weiterarbeiten an der Zeitmessung, solange die Korrektheit des neuen
   Pfads nicht bewiesen ist.
8. `docs/testing/README.md` aktualisieren: neue Tests dokumentieren, N-1/N-2/N-4/N-5 als bekannte
   Grenzen festhalten (insbesondere die in Punkt 6.2 des Reviewers benannte Lücke zwischen T-34 und der
   realen dreifachen Ladezeit der Auswertungsansicht).
9. Vollständige Prüfkette genau einmal; danach genau ein neuer isolierter T-34-Lauf, danach genau ein
   neuer isolierter T-35-Lauf (Kurzplan Abschnitt 1.1). **Stopp mit `REPLAN_REQUIRED`**, falls der
   isolierte T-34-Lauf den 250-ms-Zielwert weiterhin verfehlt – die nächste Eskalationsstufe ist dann
   laut Reviewer die Zerlegung von Fetch und Domain-Mapping (N-5), **nicht** Variante C/Option A
   (idString-Optimierung).
10. Erst wenn Schritt 9 grün ist: Akzeptanzabgleich, Abschlussdokumentation und
    Schritt-11-Commit gemäß Kurzplan Abschnitt 1.2–1.3.

Diese zehn Punkte sind eine Planung für eine **spätere, separat freizugebende** Implementierungssitzung
– in der vorliegenden Sitzung wurde keiner davon ausgeführt.

---

## 8. Nächster Schritt

**Korrigiert (behebt Opus-Befund B-1):** Die ursprüngliche Fassung dieses Abschnitts verwies noch auf
„Option A" (die verzögerte `idString`-Berechnung) als nächste Umsetzung – diese Einschätzung wurde in
Abschnitt 7.0 zurückgenommen. Maßgeblich ist ausschließlich die in Abschnitt 7.4 festgelegte, durch den
Opus-Review (Abschnitt 7.3) geprüfte Architektur.

Dieses Dokument liefert die kontrollierte Kostenzerlegung (Abschnitte 1–6), die korrigierte Bewertung
der ursprünglichen Optionen (Abschnitt 7.0–7.2), den Opus-Architektur-Review (Abschnitt 7.3) und die
daraus abgeleitete Empfehlung mit Implementierungs-/Stopp-Punkten (Abschnitt 7.4). Es trifft selbst
keine Umsetzungsentscheidung und ändert keinen Produktivcode. Schritt 11 bleibt `REPLAN_REQUIRED`, bis
die zehn Punkte aus Abschnitt 7.4 durchlaufen sind, insbesondere:

1. die neue, sortierungsfreie Repository-Methode (Abschnitt 7.4, Punkte 1–6) separat freigegeben und
   implementiert wurde, einschließlich der verpflichtenden T-28-Korrektur (Befund B-2/L-1),
2. T-34 auf den tatsächlich verwendeten neuen Pfad umgestellt wurde (Punkt 7), ohne sonstige
   Strukturänderung,
3. anschließend die vollständige Prüfkette erneut genau einmal durchläuft,
4. danach **genau ein** neuer, isoliert protokollierter T-34-Lauf (kein wiederholtes Messen bis grün)
   den 250-ms-Zielwert unterschreitet, gefolgt von genau einem isolierten T-35-Lauf (Kurzplan
   Abschnitt 1.1).

Reicht die neue Methode nicht aus, ist laut Reviewer die nächste Eskalationsstufe die Zerlegung von
Fetch und Domain-Mapping (Befund N-5) – **nicht** die frühere „Option A" (idString-Optimierung,
Variante C in der Opus-Terminologie), die der Reviewer als unzureichend bewertet hat. Keine neue, an
dieser Stelle nicht getroffene Architekturentscheidung wird vorweggenommen.

---

## 9. Aufräumen und Stand dieser Diagnose- und Review-Sitzung

**Nachtrag nach Umsetzung (separate, spätere Sitzung):** Die zehn Implementierungs-/Stopp-Punkte aus
Abschnitt 7.4 wurden vollständig durchlaufen. `ausgabenOhneReihenfolge(...)` ist implementiert
(`AusgabeRepository`-Protokoll, `SwiftDataSpeicher` über die geteilte `gefilterteZeilen(_:)`,
`SpeicherFake`, `ZaehlenderAusgabenFake`), `AuswertungenLadezustand.laden(...)` verwendet sie für
`hauptErgebnis`/`vorperiodeErgebnis`, der vollständige Testumfang (D-1 bis D-7, P-1 bis P-5, L-1 bis
L-5) ist grün, T-34 misst und prüft den neuen Pfad. Nach einem vollständigen `pruefen.sh`-Lauf (833
Tests, 98 Suiten, grün) bestand ein isolierter T-34-Lauf mit Median 210,277 ms (< 250 ms) und ein
isolierter T-35-Lauf mit Median 12,796 ms (< 20 ms) – jeweils genau einmal, keine Wiederholung.
Details: `docs/testing/README.md`. Committet als
`P9.1 Schritt 11: Abschlussmessung und Dokumentation`. Der ursprüngliche Sitzungsstand dieses
Abschnitts (reine Diagnose- und Review-Sitzung, vor der Umsetzung) bleibt unten zur Nachvollziehbarkeit
erhalten.

- Temporäre Diagnosequelle (`Tests/AusgabenPersistenzTests/Schritt11K14DiagnoseTests.swift`)
  vollständig entfernt. `git status` bestätigt keine Spur davon im Arbeitsbaum.
- Kein Produktivcode geändert. Keine dauerhafte Testcodeänderung. Keine weitere
  Performance-/Diagnosemessung nach dem in Abschnitt 2–3 dokumentierten Lauf.
- Keine isolierten T-34-/T-35-Abschlussläufe, keine UI-Tests, keine erneute vollständige Prüfkette,
  kein Gerätebuild, kein Akzeptanzabgleich, kein Schritt-11-Abschluss.
- **Genau ein frischer, rein lesender Opus-Reviewer wurde konsultiert** (Abschnitt 7.3) – ausschließlich
  zur Architekturfrage der K14-Gegenmaßnahme, kein Gesamt-Review, kein weiterer Agent. Ergebnis:
  `APPROVED` für die in Abschnitt 7.4 übernommene Architektur, mit drei blockierenden
  Umsetzungsauflagen (B-1 bis B-3), von denen B-1 (Widerspruch in den Abschnitten 8/9) in dieser
  Fassung bereits korrigiert ist.
- Kein Commit, kein Amend, kein Push.
- Kein P10, P11, CloudKit, Design oder P9.2.
- **Nächster Schritt:** Freigabe der in Abschnitt 7.4 festgelegten Architektur und ihrer zehn
  Implementierungs-/Stopp-Punkte durch den Benutzer, danach Umsetzung in einer separaten Sitzung,
  vollständige Prüfkette einmal, genau ein neuer isolierter T-34-Lauf (gegen den dann tatsächlich
  verwendeten neuen Pfad), genau ein neuer isolierter T-35-Lauf (Kurzplan Abschnitt 1.1) – erst danach
  erneute Bewertung von Akzeptanzabgleich, Dokumentation und Commit für Schritt 11.
