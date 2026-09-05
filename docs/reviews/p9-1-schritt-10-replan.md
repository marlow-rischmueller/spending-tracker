# P9.1 Schritt 10 – Replan: T-34 verfehlt den 250-ms-Zielwert (Stopp D)

- Status: **REPLAN_REQUIRED**. Kein Commit für Schritt 10. Der Arbeitsstand bleibt uncommittet im
  Arbeitsverzeichnis liegen, bis eine Entscheidung über den weiteren Weg getroffen ist. Dieses
  Dokument hebt `REPLAN_REQUIRED` nicht auf – es liefert die kontrollierte Diagnose, auf deren
  Grundlage die eigentliche Gegenmaßnahme separat geplant, umgesetzt und mit **genau einem** neuen
  T-34-Entscheidungslauf geprüft wird.
- Bezug: `docs/reviews/p9-1-akzeptanzmatrix.md` Abschnitt 10.3 (T-34, Stopp D, R-1), Abschnitt 12
  (Stopp D: „Überschreitet der Median 250 ms, gilt sofort REPLAN_REQUIRED"),
  `docs/reviews/p9-1-schritt-10-kurzplan.md` Abschnitt 9 (Testerweiterung, Risikobewertung,
  Diagnose-/Replan-Pfad).
- Anlass: T-34 (`AuswertungsPerformanceTests.testAuswertungsaggregat`), unmittelbar nach vollständiger
  Integration der Händlerverteilung isoliert auf ruhigem System gemessen, liegt bei **261,275 ms**
  Median – über dem unveränderten Zielwert von 250 ms.

---

## 1. Messwert (T-34, unverändert seit dem ersten Fehlschlag)

**Umgebung:** macOS 26.6 (Build 25G72), Darwin 25.6.0 arm64, Swift 6.3.3, `swift test --filter
testAuswertungsaggregat --no-parallel`, kein Simulator, keine parallele UI-Last. Vollständiger Log:
`docs/reviews/p9-1-schritt-10-nachtrag-logs/t34-stopp-d-fehlschlag.log`. **Dieser Wert wurde für die
Diagnose unten nicht erneut gemessen** (Auftragsvorgabe: kein zweiter T-34-Lauf).

| Messung | Median | Minimum | Maximum |
|---|---|---|---|
| Auswertungsaggregat (Kalenderjahr), historischer Schritt-9-Wert, **anderer Lauf/Zeitpunkt**, ohne Händlerverteilung | 234,61 ms | – | – |
| T-34, aktueller Schritt-10-Stand, **inklusive** Händler-Fetch + Händlerverteilung | **261,275 ms** | 259,233 ms | 267,062 ms |

**Korrektur gegenüber der ersten Fassung dieses Dokuments:** Die rohe Differenz zum historischen
Schritt-9-Wert (261,275 − 234,61 ≈ 26,7 ms) ist eine **historische, nicht kontrollierte Differenz**
zwischen zwei verschiedenen Läufen zu verschiedenen Zeitpunkten – nicht derselbe Lauf, nicht dieselbe
Systemlast, nicht dieselbe Messsitzung. Sie darf nicht als „eindeutig durch die Händlerverteilung
verursacht" bezeichnet werden, so lange sie nicht durch eine kontrollierte Messung auf demselben
Arbeitsstand gestützt ist. Abschnitt 3 liefert diese kontrollierte Stützung.

**Verbindliche Regel (Akzeptanzmatrix Abschnitt 10.3, Kurzplan Abschnitt 9.1/10):** Der Zielwert wird
nicht angepasst, T-34 wird nicht wiederholt, in der Hoffnung, dass er zufällig grün wird, und es
erfolgt keine spontane Optimierung außerhalb einer neu bewerteten Planung.

---

## 2. Korrektheit der Händlerverteilung – unabhängig vom Fehlschlag bestätigt

Phase 1 des T-34-Tests (Korrektheitsprüfung vor der Messung, über den echten Repository-Pfad, mit
unabhängig aus dem Referenzbestand berechneter Erwartung) ist **grün** durchlaufen, bevor die
Zeitmessung selbst fehlschlug – die Händlerverteilung selbst ist also fachlich korrekt:

- jede Händlersumme entspricht der unabhängig berechneten Erwartung,
- „Ohne Händler" ist nachweislich vorhanden und korrekt eingerechnet,
- die Summe aller Top-8-+-„Weitere"-Posten entspricht exakt `gesamtsummeCent`,
- die geladene Händleranzahl entspricht dem Referenzbestand.

Der Fehlschlag ist **ausschließlich** ein Performance-, kein Korrektheitsproblem. T-09, T-10, T-26,
T-27 (Domäne), T-28 (`AuswertungenLadezustand`, `AusgabenTests`) und T-35 sind unabhängig davon
bereits grün.

---

## 3. Kontrollierte Diagnose (D-1 bis D-5)

**Methodik:** derselbe dateibasierte K14-Fixture-Store (`Fixtures/Referenzbestand/`), derselbe
Jahresfilter, dieselbe Messhilfe `gemesseneDauern` (ein Warm-up, fünf Messungen, Median/Minimum/
Maximum), ruhiges System, kein Simulator, keine parallele UI-Last, keine Assertions oder
Protokollierung innerhalb der Mess-Closures. Durchgeführt über einen temporären, nach dem Lauf wieder
entfernten Diagnosetest (`Tests/AusgabenPersistenzTests/AuswertungsPerformanceDiagnoseTests.swift`,
siehe Abschnitt 5). Vollständiger Rohlog:
`docs/reviews/p9-1-schritt-10-nachtrag-logs/stopp-d-diagnose-d1-d5.log`.

| ID | Messung | Median | Minimum | Maximum |
|---|---|---|---|---|
| D-1 | Bisheriges Aggregat auf dem aktuellen Arbeitsstand (Ausgaben-Fetch + `gesamtsummeCent`/`anzahl`/`verteilungNachKategorie`/`monatsverlauf`/`tagesansicht`/`herkunftAufteilung`), **kein** Händler-Fetch, **keine** Händlerverteilung | 234,335 ms | 232,241 ms | 238,931 ms |
| D-2 | `HaendlerRepository.alle(einschliesslichArchivierter: true)` allein, gegen den K14-Fixture-Store (300 Händler) | 26,962 ms | 26,692 ms | 27,182 ms |
| D-3 | `verteilungNachHaendler` + `topNMitRest(n: 8)` allein, Jahresausgaben vorab geladen, kein Repository-Aufruf in der Messung | 2,531 ms | 2,528 ms | 2,537 ms |
| D-4 | `KategorieRepository.alle(einschliesslichArchivierter: true)` allein, gegen denselben Fixture-Store | 2,628 ms | 2,586 ms | 2,747 ms |
| D-5 | Kategorien- + Händler-Fetch im heutigen Aufbau (zwei `async let`, gemeinsam gestartet, nacheinander abgewartet) | 29,522 ms | 29,297 ms | 29,839 ms |

### 3.1 Beobachtungen (deskriptiv, keine Kausalitätsbehauptung)

- **D-1 liegt praktisch auf dem historischen Schritt-9-Wert** (234,335 ms vs. 234,61 ms, Δ ≈ 0,275 ms
  – innerhalb der üblichen Messstreuung). D-1 ist damit eine belastbare, kontrollierte
  Vergleichsbasis für die folgenden Beobachtungen, auch wenn sie den historischen Wert nicht ersetzt.
- **D-1 + D-2 + D-3 = 263,828 ms** liegt nahe am tatsächlich gemessenen T-34-Wert (261,275 ms, Δ ≈
  2,55 ms). Diese Nähe wird hier **ausdrücklich nicht als Beweis einer additiven Kostenzerlegung**
  gewertet – `gemesseneDauern` misst fünf unabhängige Durchläufe mit eigenem Warm-up je Teilmessung,
  Cache-Zustand (Datei-Seiten-Cache, SwiftData-`ModelContext`-interner Zustand) und
  Actor-Scheduling unterscheiden sich zwischen einer isolierten Teilmessung und dem tatsächlichen
  T-34-Gesamtdurchlauf. Die Nähe ist eine Beobachtung, kein Kausalitätsnachweis.
- **D-2 (26,962 ms) ist um mehr als das Achtzehnfache größer als D-3 (2,531 ms).** Von den beiden in
  Schritt 10 neu hinzugekommenen Kostenpunkten (Händler-Fetch, Händleraggregation) trägt der Fetch
  auf diesem Fixture-Store den weitaus größeren Anteil.
- **D-2 (26,962 ms, dateibasierter K14-Fixture-Store) liegt deutlich über T-35 (14,782 ms,
  frisch angelegter In-Memory-Store über `neuerSpeicher()`)** für dieselbe Anzahl Händler (300) mit
  vollständigen Logo-Deskriptoren. T-35 belegt die Abwesenheit von Bild-I/O strukturell korrekt,
  unterschätzt aber die tatsächliche Fetch-Kosten auf einem größeren, dateibasierten, bereits mit
  25.000 Ausgaben befüllten Store spürbar. Dieser Unterschied ist eine dokumentierte Messgrenze von
  T-35, keine Inkonsistenz der beiden Tests – beide messen bewusst unterschiedliche Szenarien.
- **D-5 (29,522 ms) liegt nur 0,068 ms über der Summe D-2 + D-4 (29,590 ms).** Die beiden `async
  let`s im heutigen Ladeaufbau zeigen damit keinen messbaren Parallelitätsvorteil und keinen
  messbaren zusätzlichen Koordinations-Overhead gegenüber den beiden isoliert gemessenen Einzelkosten
  – konsistent mit der bereits dokumentierten Architekturbeobachtung, dass `SwiftDataSpeicher` ein
  einzelner, seriell arbeitender Actor ist (`docs/architecture/persistenz-schema.md`, Opus-Review-
  Befund I-2(ii), P9).

### 3.2 Grenzen dieser Diagnose

- Fünf unabhängige Teilmessungen sind keine Zerlegung einer einzelnen Gesamtmessung – Messrauschen
  (typischerweise ± 1–3 ms je Teilmessung, siehe Minimum/Maximum-Spannen oben), unterschiedlicher
  Cache-Zustand zwischen den Läufen und die serielle Actor-Isolation von `SwiftDataSpeicher` bedeuten,
  dass sich Einzelmediane nicht zwingend exakt zur Gesamtdifferenz addieren müssen und ihre
  ungefähre Übereinstimmung hier keine Kausalität belegt.
- Alle fünf Diagnosemessungen liefen in **derselben Sitzung, unmittelbar nacheinander**, nicht als
  über mehrere Prozessstarts wiederholte, gemittelte Serie – ein einzelner Systemhintergrundeffekt
  könnte mehrere der fünf Werte gleichzeitig verschoben haben, ohne dass diese Diagnose das erkennen
  könnte.
- D-2/D-4/D-5 wurden gegen denselben, bereits geöffneten `SwiftDataSpeicher` pro Testfunktion neu
  erzeugt (`fixtureSpeicher()` je Test) – ein produktionsnäherer, über die gesamte App-Laufzeit
  offener Container könnte durch SwiftData-interne Aufwärmeffekte (Metadaten-Cache) abweichende Werte
  zeigen.

### 3.3 Zweite Diagnoserunde – D-1 und D-2 weiter zerlegt

**Anlass:** Die in Abschnitt 6 (ursprüngliche Fassung) empfohlene Gruppierungsoptimierung
(`monatsverlauf`/`tagesansicht`) unterstellte, D-1 werde von diesen beiden Funktionen dominiert –
ohne das isoliert gemessen zu haben. Diese zweite Runde schließt genau diese Lücke, sowie die
entsprechende Zerlegung von D-2.

**Methodik unverändert** (Warm-up + fünf Messungen, Median/Minimum/Maximum, `swift test
--no-parallel`, ruhiges System, kein Simulator, keine Assertions/Protokollierung im gemessenen
Block), über einen zweiten temporären Diagnosetest
(`Tests/AusgabenPersistenzTests/StoppDDiagnoseRunde2Tests.swift`, seither entfernt). Vollständiger
Rohlog: `docs/reviews/p9-1-schritt-10-nachtrag-logs/stopp-d-diagnose-runde2-d1-d2-zerlegung.log`.

**D-1-Zerlegung** (je Teilschritt ein eigener Testaufruf, eigener `fixtureSpeicher()`, eigener
Warm-up):

| ID | Messung | Median | Minimum | Maximum |
|---|---|---|---|---|
| D1-a | Jahresabruf allein (`AusgabeRepository.suchen(...)`) | **226,617 ms** | 218,446 ms | 232,466 ms |
| D1-b | `gesamtsummeCent` + `anzahl` gemeinsam | 1,135 ms | 1,113 ms | 1,190 ms |
| D1-c | `verteilungNachKategorie` allein | 1,919 ms | 1,759 ms | 2,107 ms |
| D1-d | `monatsverlauf` allein | 16,701 ms | 16,667 ms | 17,069 ms |
| D1-e | Juni-Filterung + `tagesansicht` (exakt wie im T-34-Block) | 4,126 ms | 4,079 ms | 4,166 ms |
| D1-f | `herkunftAufteilung` allein | 1,224 ms | 1,207 ms | 1,289 ms |
| Σ | Summe D1-a bis D1-f | 251,722 ms | – | – |

**D-2-Zerlegung** (alle vier Teilschritte in einer Testfunktion, innerhalb derselben
Actor-isolierten Methode gemessen – `[SDHaendler]`, ein SwiftData-`@Model`, ist nicht `Sendable` und
kann die Actor-Grenze nicht verlassen; Fetch/Filterung/Sortierung/Mapping mussten deshalb **innerhalb**
von `SwiftDataSpeicher` selbst gemessen werden, ohne zusätzlichen Actor-Hop je Wiederholung):

| ID | Messung | Median | Minimum | Maximum |
|---|---|---|---|---|
| D2-voll | vollständiges `HaendlerRepository.alle(...)`, erneut gemessen (Vergleichswert) | 27,587 ms | 27,302 ms | 27,841 ms |
| D2-a | roher SwiftData-Fetch der `SDHaendler`-Zeilen | 6,431 ms | 6,337 ms | 6,869 ms |
| D2-b | Filterung allein (`einschliesslichArchivierter: true` ⇒ Prädikat immer `true`) | 0,050 ms | 0,050 ms | 0,052 ms |
| D2-c | Sortierung allein (`anzeigename`, dann `id.uuidString`) | **16,905 ms** | 16,872 ms | 17,093 ms |
| D2-d | Domain-Mapping allein (`.map(domaene)`) | 2,966 ms | 2,914 ms | 3,020 ms |
| Σ | Summe D2-a bis D2-d | 26,352 ms | – | – |

#### 3.3.1 Beobachtungen und Schlussfolgerungen, klar getrennt

**Beobachtung 1 – D-1 wird nicht von `monatsverlauf`/`tagesansicht` dominiert, sondern vom
Jahresabruf selbst.** D1-a (Jahresabruf allein) liegt bei 226,617 ms – das sind rund **90 % von
D-1** (234,335 ms aus Runde 1), nicht die sechs Aggregationsfunktionen zusammen. `monatsverlauf`
(D1-d, 16,701 ms) und die Juni-Filterung+`tagesansicht` (D1-e, 4,126 ms) zusammen liegen bei nur
**20,827 ms – rund 9 % von D-1**, nicht 90 %, wie in der ersten Fassung dieses Dokuments
unbelegt angenommen. **Schlussfolgerung:** Die ursprüngliche Annahme hinter Variante B war falsch
kalibriert; sie bleibt ein plausibler, aber deutlich kleinerer Hebel als zunächst behauptet.

**Beobachtung 2 – die D-1-Zerlegung ist intern nicht additiv-konsistent.** Summe D1-a bis D1-f =
251,722 ms liegt 17,387 ms **über** der als ein Block gemessenen D-1 (234,335 ms, Runde 1) – obwohl
dieselben Funktionen auf denselben Daten gemessen werden. **Schlussfolgerung:** Getrennte
Testaufrufe (je eigener `fixtureSpeicher()`, eigener Warm-up) sind hier spürbar teurer als ein
zusammenhängender Messblock; die Differenz wird nicht ursächlich erklärt (siehe Grenzen unten). Die
**relativen** Größenordnungen innerhalb der D-1-Zerlegung (Jahresabruf ≫ Einzelfunktionen) werden davon
nicht in Frage gestellt, die **absoluten** Werte sind mit entsprechender Vorsicht zu lesen.

**Beobachtung 3 – innerhalb von D-2 dominiert die Sortierung, nicht der Fetch.** D2-a (roher Fetch,
6,431 ms) ist deutlich kleiner als D2-c (Sortierung, 16,905 ms) – die In-Swift-Sortierung von 300
`SDHaendler`-Zeilen nach `anzeigename`/`id.uuidString` kostet mehr als doppelt so viel wie der Fetch
selbst. **Schlussfolgerung:** Der teuerste Teilschritt von `HaendlerRepository.alle(...)` ist die
Sortierung, nicht der Datenbankzugriff – eine bislang unbeachtete Kostenstelle, die keine der drei
ursprünglich skizzierten Varianten A/B/C adressiert.

**Beobachtung 4 – die D-2-Zerlegung ist additiv deutlich konsistenter als D-1.** Summe D2-a bis D2-d
(26,352 ms) liegt nur 1,235 ms unter D2-voll (27,587 ms) – Fetch/Filterung/Sortierung/Mapping wurden
hier in **einer** Actor-Methode ohne erneuten Verbindungsaufbau gemessen. **Schlussfolgerung:** Diese
Zerlegung ist methodisch belastbarer als die D-1-Zerlegung; die genannte Ursache (getrennte
Testaufrufe mit je eigenem `fixtureSpeicher()`) für Beobachtung 2 wird dadurch plausibler, aber nicht
bewiesen.

**Ursache der Sortierungskosten nicht diagnostiziert.** Ob die ~16,9 ms auf String-Vergleichskosten
(`anzeigename < anzeigename`, Unicode-bewusste Kollation), auf SwiftData-Property-Materialisierung bei
erstem Zugriff je `@Model`-Objekt während der Vergleiche, oder auf beides zurückgehen, wurde hier
nicht weiter zerlegt – das wäre eine weitere, nicht beauftragte Diagnoseebene. Die gemessene Größe
allein genügt für die Entscheidungsvorlage unten.

#### 3.3.2 Zusätzliche Grenzen dieser zweiten Runde

- Die 17,387-ms-Diskrepanz in der D-1-Zerlegung (Beobachtung 2) bleibt ausdrücklich ungeklärt. Sie
  könnte auf OS-Dateicache-Effekten zwischen sechs nacheinander geöffneten `fixtureSpeicher()`-
  Instanzen, auf SwiftData-`ModelContext`-internem Zustand oder auf Systemhintergrundlast während
  der Messreihe beruhen. Keine dieser Erklärungen wurde geprüft.
- D1-a bis D1-f liefen als sechs getrennte Testfunktionen nacheinander in einem Prozess – dieselbe
  Einschränkung wie in Abschnitt 3.2 (keine über mehrere Prozessstarts gemittelte Serie).
- Die Sortierungskosten (D2-c) wurden nicht gegen eine alternative Implementierung (z. B. SQL-seitige
  Sortierung über `FetchDescriptor.sortBy`) verglichen – eine solche Änderung wäre bereits eine
  Produktivcodeänderung und damit außerhalb des Auftrags dieser Diagnose.

---

## 4. Messgrenze von T-34 – eine bereits bestehende, jetzt relevante Lücke

T-34 misst (unverändert seit P9, jetzt um S-9 erweitert):

- den Jahresausgaben-Fetch (`AusgabeRepository.suchen(...)`),
- die Auswertungsaggregate `gesamtsummeCent`, `anzahl`, `verteilungNachKategorie`, `monatsverlauf`,
  `tagesansicht`, `herkunftAufteilung` – **rein aus dem bereits geladenen `ausgaben`-Array**, ohne
  eigenen Repository-Aufruf (`verteilungNachKategorie` gruppiert nur nach der bereits vorhandenen
  `kategorieID`, sie löst keinen Namen auf und braucht dafür keinen Fetch),
- seit Schritt 10 zusätzlich den Händler-Fetch (`HaendlerRepository.alle(...)`) und die
  Händlerverteilung (`verteilungNachHaendler`/`topNMitRest`).

**T-34 misst dagegen zu keinem Zeitpunkt – weder vor noch seit Schritt 10 – den
`KategorieRepository.alle(...)`-Fetch**, obwohl `AuswertungenLadezustand.laden(...)` ihn bei jedem
tatsächlichen Ladezyklus der Ansicht ausführt (für `kategorienNachID`, zur Namensauflösung im
Kreisdiagramm). Diese Lücke zwischen T-34 und der realen Ladezeit der Ansicht bestand bereits vor
Schritt 10 und ist keine neue Einführung dieses Schritts – sie wird jetzt relevant, weil eine der
naheliegenden Gegenmaßnahmen (Abschnitt 6, Variante C) genau an dieser Stelle ansetzen würde.

---

## 5. Kritische Bewertung: gemeinsamer Kategorien-/Händler-Fetch (Variante C)

Die im ersten Entwurf dieses Dokuments vorgeschlagene erste Gegenmaßnahme – Kategorien und Händler in
einem gemeinsamen Aufruf laden – wird anhand der Diagnose kritisch neu bewertet, nicht mehr
unkommentiert an erster Stelle empfohlen:

- **Sie kann die reale Ladezeit der Ansicht verbessern** (jeder eingesparte Actor-Hop ist beim
  tatsächlichen App-Start bzw. Zeitraumwechsel real spürbar), aber:
- **T-34 kann diesen Nutzen in seiner aktuellen Messgrenze nicht fair zeigen**, weil der
  Kategorien-Fetch dort überhaupt nicht enthalten ist (Abschnitt 4) – eine Zusammenlegung mit dem
  Händler-Fetch würde T-34s gemessene Zeit nicht spürbar senken, da T-34 die eingesparte
  Kategorien-Fetch-Zeit nie mitgezählt hat.
- **D-5 ≈ D-2 + D-4 (Abschnitt 3.1)** zeigt zusätzlich, dass zwischen zwei getrennten `async let`-
  Aufrufen auf demselben Actor kein messbarer Koordinations-Overhead liegt, den eine Zusammenlegung
  einsparen könnte – der ganz überwiegende Teil von D-5 ist die reine Fetch-Arbeit selbst (v. a.
  D-2), nicht der Overhead getrennter Aufrufe.
- **Eine Erweiterung der T-34-Messgrenze um den Kategorien-Fetch** wäre technisch einfach, würde aber
  die historische Vergleichsbasis verändern (der Zielwert 250 ms wurde nie gegen eine Messung mit
  Kategorien-Fetch kalibriert) und muss deshalb als eigene, bewusste Replan-Entscheidung behandelt
  werden – nicht als Nebeneffekt einer Optimierungsentscheidung.

**Schlussfolgerung:** Variante C ist für T-34 selbst aktuell kein wirksamer Hebel. Ihr eigentlicher
Nutzen (reale Ladezeit) ist mit den heutigen Mitteln nicht messbar belegt und würde eine eigene,
bewusst neu abgegrenzte Messung erfordern.

---

## 6. Entscheidungsvorlage

Erforderliche Marge: Median muss um mindestens **11,275 ms** sinken, um den Zielwert zu unterschreiten;
angestrebt werden **rund 12 ms belastbare Marge**, um nicht erneut knapp am Zielwert zu liegen.

**Korrigiert gegenüber der ersten Fassung dieses Abschnitts:** Die dort unterstellte Dominanz von
`monatsverlauf`/`tagesansicht` innerhalb von D-1 ist durch Abschnitt 3.3 widerlegt (D1-a, der reine
Jahresabruf, trägt ~90 % von D-1, nicht die Aggregationsfunktionen). Variante B wird deshalb **nicht
mehr automatisch bevorzugt** – die Bewertung unten stützt sich auf die tatsächlich gemessenen
Teilkosten aus Abschnitt 3.3, ergänzt um einen in dieser Runde neu entdeckten Kandidaten.

### Variante A – zusätzliche lineare Aggregationen zusammenführen

D-3 (Händleraggregation allein) liegt bei **2,531 ms** – selbst bei vollständigem Wegfall dieser
Kosten wäre die erzielbare Marge deutlich kleiner als die geforderten ~12 ms. **Nicht als alleinige
oder erste Maßnahme ausreichend**, unverändert gegenüber der ersten Fassung.

### Variante B – `monatsverlauf`/`tagesansicht` auf einen Gruppierungsdurchlauf umstellen

Tatsächlich gemessener Anteil an D-1: `monatsverlauf` (D1-d, 16,701 ms) + Juni-Filterung/
`tagesansicht` (D1-e, 4,126 ms) = **20,827 ms**, nicht 90 % von D-1 wie ursprünglich unterstellt,
sondern rund 9 %. Eine Umstellung auf einen einzigen `Dictionary(grouping:)`-Durchlauf (weiterhin die
in `docs/architecture/persistenz-schema.md` dokumentierte, zurückgestellte Optimierung) könnte diese
20,827 ms konservativ geschätzt auf eine Größenordnung senken, wie sie `verteilungNachKategorie`
(D1-c, 1,919 ms für eine vergleichbare Gruppierung über dieselbe Datenmenge) bereits zeigt – d. h.
eine geschätzte Einsparung in der Größenordnung von **~15–17 ms**, sofern die Analogie zu
`verteilungNachKategorie` zutrifft. **Diese Schätzung ist nicht gemessen, sondern aus einer
vergleichbaren Funktion auf derselben Datenmenge extrapoliert** – die tatsächliche Einsparung ist erst
nach Implementierung und einem neuen T-34-Lauf bekannt. Rein interne Umstellung zweier bestehender,
reiner `Auswertung`-Funktionen ohne Protokoll-, Repository- oder Verhaltensänderung.

### Variante C – Kategorien und Händler gemeinsam laden

Siehe Abschnitt 5: **nicht für T-34 empfohlen**, so lange T-34s Messgrenze unverändert bleibt – ihr
Nutzen liegt außerhalb dessen, was T-34 heute zeigen kann.

### Neuer Kandidat (Abschnitt 3.3, nicht Teil der ursprünglichen A/B/C-Rahmung): Sortierung in `HaendlerRepository.alle(...)`

D2-c (Sortierung der 300 `SDHaendler`-Zeilen nach `anzeigename`/`id.uuidString`) liegt bei
**16,905 ms** – mehr als das Doppelte des rohen Fetches selbst (D2-a, 6,431 ms) und für sich allein
bereits über der geforderten ~12-ms-Marge. Die Änderung wäre auf **eine einzelne Methode**
(`HaendlerRepository+SwiftDataSpeicher.swift`, `alle(einschliesslichArchivierter:)`) begrenzt, ändert
weder den Rückgabevertrag (gleiche Sortierung im Ergebnis) noch berührt sie `AppRepositories`,
`Auswertung` oder ein Repository-Protokoll – kleiner im architektonischen Eingriff als Variante B, da
sie nur eine Implementierungsdetail-Ebene innerhalb einer bereits bestehenden Methode betrifft, keine
zwei `Auswertung`-Funktionen. **Die Ursache der 16,905 ms ist nicht diagnostiziert** (String-
Vergleichskosten vs. SwiftData-Property-Materialisierung, siehe Abschnitt 3.3.1) – das schränkt nicht
ein, *dass* hier Zeit liegt, wohl aber die Vorhersagbarkeit, *wie viel* eine konkrete Umsetzung davon
tatsächlich einspart.

### Konservative Abschätzung

| Maßnahme | Gemessener/geschätzter Kostenanteil | Realistisch erwartbare Einsparung (konservativ) |
|---|---|---|
| Variante A allein | 2,531 ms | < 2 ms – **nicht ausreichend** |
| Variante B allein | 20,827 ms Rohkosten | ~10–15 ms (Extrapolation, ungemessen) – **möglicherweise ausreichend, nicht belastbar bestätigt** |
| Sortierung allein | 16,905 ms Rohkosten | ~8–14 ms (Ursache ungeklärt, daher weite Spanne) – **möglicherweise ausreichend, nicht belastbar bestätigt** |

Keine der Einzelmaßnahmen ist mit den vorliegenden Daten **belastbar** auf ≥ 12 ms abgesichert – beide
vielversprechendsten Kandidaten (Variante B, Sortierung) beruhen auf Extrapolation, nicht auf einer
gemessenen Vorher-/Nachher-Differenz. Die Entscheidungsregel verlangt für diesen Fall ein eng
abgegrenztes Bündel aus höchstens zwei zusammengehörigen Optimierungen.

### Empfehlung

**Bündel aus zwei Maßnahmen, beide kleine, in sich abgeschlossene, fachlich unveränderte Eingriffe:**

1. **Sortierung in `HaendlerRepository.alle(...)`** (neuer Kandidat, Persistenzschicht) – größter
   einzeln gemessener Rohkostenanteil (16,905 ms) bei kleinstem architektonischem Eingriff (eine
   Methode, kein Domänenfunktions-Redesign).
2. **Variante B, `monatsverlauf`/`tagesansicht`-Gruppierung** (Domänenschicht) – zweitgrößter
   Rohkostenanteil (20,827 ms), bereits als Folgearbeit dokumentiert, ergänzt Maßnahme 1 aus einer
   anderen Schicht (Persistenz vs. Domäne), sodass beide zusammen einen deutlich größeren
   kombinierten Rohkostenanteil (37,7 ms) abdecken als jede für sich – auch wenn beide realistisch
   nur einen Teil davon tatsächlich einsparen werden.

**Variante A** kann bei Gelegenheit ergänzt werden (geringer Aufwand), trägt aber nicht
entscheidend zur Marge bei. **Variante C bleibt zurückgestellt** (Abschnitt 5).

**Ausdrücklicher Vorbehalt:** Dieses Bündel ist eine Empfehlung auf Basis von Rohkosten und einer
Analogieschätzung, **keine belastbare Zusage von ≥ 12 ms**. Erst die tatsächliche Implementierung
beider Maßnahmen und **ein** neuer T-34-Lauf zeigen, ob die Marge ausreicht. Sollte auch das Bündel
nicht ausreichen, ist eine größere Maßnahme (z. B. eine gemeinsame Kategorien-/Händler-Ladefunktion,
Variante C, mit bewusst erweiterter T-34-Messgrenze) eine eigene Architekturentscheidung, die nicht in
dieser Diagnose getroffen wird.

---

## 7. Arbeitsstand (uncommittet)

Der vollständige, aber nicht committete Zwischenstand aus der vorherigen Sitzung bleibt unverändert im
Arbeitsverzeichnis erhalten:

- `Sources/AusgabenDomain/Auswertung/Auswertung.swift` – `HaendlerAnteil`, `verteilungNachHaendler(_:)`,
  `topNMitRest(_:n:summeCent:)` (T-09, T-10, T-26, T-27 grün).
- `Tests/AusgabenDomainTests/Auswertung/AuswertungTests.swift` – zugehörige Domain-Tests.
- `Ausgaben/Auswertungen/AuswertungenLadezustand.swift` (neu) – vollständige Ladezustands-Extraktion
  (Option A).
- `Ausgaben/Auswertungen/AuswertungenAnsicht.swift` – Umschaltung „Kategorien | Händler", Integration
  von `AuswertungenLadezustand`.
- `AusgabenTests/AuswertungenLadezustandTests.swift` (neu) – T-28, beide Fälle grün.
- `Ausgaben/Uebersicht/UebersichtAnsicht.swift` – Händlername primär/Kategorie sekundär in „Jüngste
  Ausgaben" (S-8, E-14).
- `Ausgaben/Localizable.xcstrings` – acht neue Schlüssel, `pruefen` bestandet.
- `Tests/AusgabenPersistenzTests/AuswertungsPerformanceTests.swift` – T-34-Erweiterung (fehlgeschlagen,
  Abschnitt 1) und T-35 (grün, 14,782 ms Median).
- `docs/reviews/p9-1-schritt-10-kurzplan.md` – die freigegebene, `APPROVED`e Planungsgrundlage.

**Diese Sitzung (erste kontrollierte Diagnoserunde) hat zusätzlich erzeugt und wieder entfernt:**
`Tests/AusgabenPersistenzTests/AuswertungsPerformanceDiagnoseTests.swift` (temporärer Diagnosetest,
D-1 bis D-5) – nach dem Lauf gelöscht.

**Eine zweite, nachfolgende Diagnosesitzung (Abschnitt 3.3) hat zusätzlich erzeugt und wieder
entfernt:** `Tests/AusgabenPersistenzTests/StoppDDiagnoseRunde2Tests.swift` (temporärer Diagnosetest,
D-1- und D-2-Zerlegung) – nach dem Lauf gelöscht. `git status`/`git diff` bestätigen, dass keine Spur
von beiden temporären Dateien im Produktiv- oder Testcode zurückbleibt. Verbleibend: die
sechs Log-Dateien unter `docs/reviews/p9-1-schritt-10-nachtrag-logs/` und dieses aktualisierte
Dokument.

**Nicht begonnen:** T-41/T-42 (UI-Tests), Regressionslauf, `scripts/pruefen.sh`, jede
Implementierung einer der Varianten/des empfohlenen Bündels, jede Dokumentationsaktualisierung
außerhalb dieses Befunddokuments und der Logs.

**Kein Commit.** HEAD bleibt `5c65132fbe6f745473cee6c378f18042370c544e`.

---

## 8. Nächster Schritt

Dieses Dokument liefert die kontrollierte Kostenaufschlüsselung, auf deren Grundlage die eigentliche
Gegenmaßnahme geplant werden kann. Es trifft selbst keine Umsetzungsentscheidung. Schritt 10 bleibt
`REPLAN_REQUIRED`, bis:

1. das in Abschnitt 6 empfohlene Bündel (Sortierung in `HaendlerRepository.alle(...)` +
   `monatsverlauf`/`tagesansicht`-Gruppierung, ggf. mit Variante A ergänzt) separat freigegeben und
   implementiert wurde,
2. anschließend **genau ein** neuer T-34-Entscheidungslauf (kein wiederholtes Messen bis grün)
   isoliert auf ruhigem System durchgeführt wurde,
3. dieser Lauf den 250-ms-Zielwert unterschreitet.

Reicht das Bündel nicht aus, ist die nächste Eskalationsstufe (z. B. eine erweiterte
T-34-Messgrenze oder Variante C) eine eigene, an dieser Stelle nicht getroffene
Architekturentscheidung (Abschnitt 6, „Ausdrücklicher Vorbehalt"). Erst nach bestandenem T-34 kann mit
T-41/T-42, dem Regressionslauf, `scripts/pruefen.sh` und dem Schritt-10-Commit fortgefahren werden.
