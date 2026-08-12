# ADR-009: Konflikt- und Zusammenführungsstrategie

- Status: Angenommen
- Datum: 12. August 2026
- Bezug: Produktspezifikation F-10, F-21, UC-08, UC-10, Kapitel 8 („Spätere Synchronisation")

## 1. Kontext und Problem

Zwei Vorgänge müssen entscheiden, welche von zwei Fassungen derselben Entität gilt: der Merge-Import einer JSON-Sicherung (F-21, bereits im MVP) und später die CloudKit-Synchronisation zwischen mehreren Geräten (ADR-004). Beide stehen vor derselben Frage, und beide dürfen Daten weder still verlieren noch still wiederauferstehen lassen.

Die Prüfung der Spezifikation hat drei Lücken ergeben: Die Zusammenführungsregeln waren nicht definiert, das Verhältnis von Papierkorb und Löschmarkierung war unklar, und für gleichzeitige Änderungen fehlte ein tragfähiges Ordnungskriterium.

## 2. Anforderungen

- Offline auf mehreren Geräten erstellte unterschiedliche Ausgaben bleiben beide erhalten.
- Konflikte an derselben Entität werden nach einer klar definierten Regel behandelt; was die Regel nicht eindeutig auflöst, wird sichtbar vorgelegt statt still entschieden.
- Löschungen dürfen nicht durch verspätete ältere Kopien wiederauferstehen.
- Eine Wiederherstellung aus dem Papierkorb darf nicht durch eine ältere Löschung wieder rückgängig gemacht werden.
- Das Verfahren muss unter wiederholtem gegenseitigem Import konvergieren, statt immer neue Fassungen zu erzeugen.
- Kein Teilimport; die Wirkung ist vor dem Import sichtbar.

## 3. Betrachtete Alternativen

**Ordnungskriterium:** reiner Zeitstempel · nur eine entitätslokale Revisionsnummer · **installationsweiter logischer Zähler nach Lamport, ergänzt um die Geräte-Kennung**.

**Auflösung eines Gleichstands:** die größere Geräte-Kennung gewinnt still · **beide Fassungen erhalten und zur Entscheidung vorlegen** · jeden Fall vorlegen, auch die eindeutigen.

**Zusammenführung selbst:** feldweises Mischen · **datensatzweise, eine Fassung gewinnt vollständig**.

## 4. Entscheidung

### 4.1 Identität

Die einzige Identität einer Entität ist ihre UUID. Es findet kein Abgleich über Namen, Beträge oder andere Inhalte statt. Zwei Datensätze mit verschiedenen UUIDs sind zwei Datensätze — auch wenn sie identisch aussehen.

### 4.2 Installationszustand: `geraeteID` und logischer Zähler

Jede Installation hält zwei Werte, die zum Installationszustand und nicht zum Nutzerinhalt gehören. Beide liegen außerhalb des exportierten Bestands und werden von keinem Import überschrieben:

| Wert | Bedeutung |
|---|---|
| `geraeteID` | stabile UUID, beim ersten Start erzeugt |
| `lokalerZaehler` | persistenter logischer Zähler dieser Installation (Lamport-Uhr) |

Jede Entität trägt eine **Änderungskennung** aus `(revision, geraeteID)` — der logischen Revision und der Installation, die diese Änderung geschrieben hat. Zusätzlich bleibt `geaendertAm` erhalten; dieser Zeitstempel dient **ausschließlich Anzeige und Diagnose** und geht in keine Vorrangentscheidung ein.

### 4.3 Vergabe einer neuen Änderungskennung

Eine neue Änderungskennung entsteht **ausschließlich bei einer lokalen fachlichen Änderung** — Anlegen, Bearbeiten, Wiederherstellen aus dem Papierkorb oder endgültiges Löschen:

```
neueRevision       = max(lokalerZaehler, revision der Entität) + 1
Entität.revision   = neueRevision
Entität.geraeteID  = eigene geraeteID
lokalerZaehler     = neueRevision
```

### 4.4 Empfangen fremder Fassungen

Beim Import und später bei der Synchronisation gilt für **jede gesehene** fremde Fassung — auch für die, die den Vergleich verliert:

```
lokalerZaehler = max(lokalerZaehler, empfangene revision)
```

Wird eine fremde Fassung übernommen, **behält sie ihre Änderungskennung unverändert**. Es entsteht keine neue Revision, und die `geraeteID` des Ursprungsgeräts bleibt stehen. Das Übernehmen ist keine fachliche Änderung, sondern das Nachvollziehen einer fremden Änderung.

Die Vergleichsregeln dieser ADR gelten ausschließlich für den Modus „zusammenführen" und später für die Synchronisation. Der Modus „vollständig wiederherstellen" ersetzt den Bestand bewusst und vergleicht keine Fassungen (ADR-007, 4.6) — die Zählerregel gilt aber auch dort: Nach **jedem** Import muss `lokalerZaehler` mindestens der höchsten im Bestand vorkommenden Revision entsprechen.

### 4.5 Vergleichsregel

Bei gleicher UUID gewinnt genau eine Fassung **vollständig**; es wird nie feldweise gemischt.

| Fall | Ergebnis |
|---|---|
| unterschiedliche `revision` | die höhere gewinnt |
| gleiche `revision`, gleiche `geraeteID` | dieselbe Änderung, kein Konflikt |
| gleiche `revision`, unterschiedliche `geraeteID` | **echte parallele Änderung — Konflikt** |

Eine parallele Änderung wird **nicht** automatisch aufgelöst. Beide Fassungen bleiben erhalten und werden zur Entscheidung vorgelegt.

Weichen bei gleicher `revision` und gleicher `geraeteID` die Inhalte ab, liegt ein Datenfehler vor; dieser Fall wird ebenfalls als Konflikt behandelt, statt eine Fassung zu raten.

### 4.6 Behandlung von Konflikten

- Konflikte werden während des Abgleichs gesammelt und **vor** dem Schreiben in der Wirkungsübersicht ausgewiesen.
- Bis zur Entscheidung bleibt die lokale Fassung unverändert. Es gibt keine stille Voreinstellung zugunsten der Datei.
- Je Konflikt stehen zur Wahl: **lokale Fassung behalten**, **Fassung aus der Datei übernehmen** oder **beide behalten**. „Beide behalten" legt die eingehende Fassung als neue Entität mit neuer UUID und sichtbarer Markierung an, damit keine Daten verloren gehen.
- Sammelaktionen für alle Konflikte sind möglich, aber nie voreingestellt.
- Eine Löschung gegen eine Änderung bei gleicher Revision ist ebenfalls ein Konflikt und wird nie still zugunsten der Löschung entschieden.
- Der Import bleibt ein einziger Speichervorgang: Geschrieben wird erst, wenn alle Entscheidungen getroffen sind.

### 4.7 Papierkorb und Grabstein sind zwei verschiedene Dinge

- `geloeschtAm` markiert eine Entität als im Papierkorb: wiederherstellbar, 30 Tage sichtbar, weiterhin vollständig vorhanden.
- Ein **Grabstein** (UUID, Entitätstyp, Änderungskennung) entsteht erst bei der endgültigen Bereinigung nach 30 Tagen. Er überdauert den Inhalt, wird exportiert und nimmt am Vergleich aus 4.5 teil wie jede andere Fassung.

### 4.8 Wiederherstellung gegen Grabstein

Eine Wiederherstellung aus dem Papierkorb ist eine lokale fachliche Änderung und erhält damit nach 4.3 eine höhere Revision. Daraus folgt:

- Ein vorhandener Grabstein mit **niedrigerer** Revision wird überstimmt und entfernt.
- Ein später eintreffender **älterer** Grabstein darf eine wiederhergestellte Entität nicht erneut löschen.
- Treffen Wiederherstellung und Grabstein mit **gleicher** Revision aus unterschiedlichen Installationen aufeinander, ist das ein Konflikt nach 4.6 und wird vorgelegt.

## 5. Begründung

**Zu 4.2 und 4.5 — warum ein logischer Zähler und kein Zeitstempel.** Geräteuhren weichen ab, werden manuell gestellt und springen bei Zeitzonenwechseln. Eine Änderung kann dadurch scheinbar vor einer früheren liegen, und der Vorrang würde von einer Größe abhängen, die niemand kontrolliert. Eine rein entitätslokale Revisionsnummer hilft ebenso wenig, weil sie pro Installation vergeben wird: Zwei Geräte schreiben unabhängig voneinander die Revision 5. Ein installationsweiter Lamport-Zähler löst genau dieses Problem — er bildet die kausale Reihenfolge ab, denn er wird beim Empfang angehoben und liegt bei der nächsten lokalen Änderung garantiert über allem, was diese Installation gesehen hat.

**Zu 4.4 — warum das Übernehmen keine neue Revision erzeugen darf.** Würde eine übernommene Fassung eine neue Revision mit der eigenen `geraeteID` erhalten, entstünde bei jedem gegenseitigen Import eine neue Fassung: Gerät A importiert von B und schreibt Revision 12, Gerät B importiert das und schreibt Revision 13, und so fort. Der Abgleich würde nie einen stabilen Zustand erreichen, obwohl fachlich niemand etwas geändert hat. Zusätzlich ginge die Herkunft verloren — die Änderungskennung würde behaupten, diese Installation habe die Änderung vorgenommen. Das Anheben des Zählers ohne Neuvergabe einer Entitätsrevision trennt beides sauber: Die Installation merkt sich, was sie gesehen hat, ohne die fremde Änderung zu verfälschen.

Deshalb ist der Zähler installationsweit und nicht pro Entität geführt. Eine spätere lokale Änderung an einer beliebigen Entität gewinnt dadurch verlässlich gegen alles zuvor Empfangene, auch wenn diese Entität selbst nie an einem Abgleich beteiligt war.

**Zu 4.5 und 4.6 — warum ein Gleichstand nicht still aufgelöst wird.** Gleiche logische Revision bei unterschiedlicher `geraeteID` bedeutet: Zwei Installationen haben unabhängig voneinander geändert, ohne die Änderung der jeweils anderen gesehen zu haben. Das ist keine Formalie, sondern der einzige Fall, in dem tatsächlich zwei gleichberechtigte Wahrheiten existieren. Ein Schiedsrichter über die größere `geraeteID` würde eine davon verwerfen — und zwar willkürlich, ohne dass die Person je erfährt, dass sie etwas verloren hat. Die Anforderung „Konflikte transparent behandeln, statt Daten still zu verlieren" ist genau hier zu erfüllen und nirgends sonst.

Der Fall bleibt selten: Er setzt voraus, dass dieselbe Entität auf zwei Installationen geändert wurde, ohne dass eine die andere gesehen hat. Im MVP mit einem einzigen Gerät tritt er praktisch nur beim Import aus einer zweiten Installation auf. Eine Vorlage pro Konflikt ist damit bedienbar; Sammelaktionen fangen den Ausnahmefall vieler Konflikte ab.

**Zu 4.5 — kein feldweises Mischen.** Ein feldweiser Merge könnte einen Betrag aus der einen und ein Datum aus der anderen Fassung übernehmen und so eine Ausgabe erzeugen, die es nie gegeben hat. Bei Finanzdaten ist eine nachvollziehbar verlorene Änderung besser als ein still erfundener Datensatz.

**Zu 4.7 — warum Grabsteine nötig sind.** Die Spezifikation verlangt an einer Stelle die endgültige Bereinigung nach 30 Tagen und an anderer Stelle synchronisierbare Löschmarkierungen. Beides zugleich geht nur, wenn nach der Bereinigung ein kleiner Rest zurückbleibt. Ohne Grabstein bringt der Merge-Import einer älteren Sicherung sämtliche gelöschten Ausgaben zurück — lautlos, weil sie im Zielbestand fehlen und deshalb wie Neuanlagen wirken.

**Zu 4.8.** Der Fall ist real: Ein Bestand wird importiert, in dem eine Ausgabe bereits endgültig bereinigt war, während sie lokal noch im Papierkorb liegt und wiederhergestellt wird. Ohne ausdrückliche Regel entscheidet die Verarbeitungsreihenfolge darüber, ob die Wiederherstellung Bestand hat.

## 6. Konsequenzen

- Die Zusammenführungslogik wird als eigenständige, testbare Einheit im Fachdomänen-Paket gebaut — ohne CloudKit- und ohne SwiftData-Typen — und in P6 vom Import, später in P13 von der Synchronisation genutzt. Sie liefert ein Ergebnis mit drei Teilen: zu übernehmende Fassungen, unveränderte Fassungen und **Konflikte**, über die noch entschieden werden muss.
- `geraeteID` und `lokalerZaehler` gehören zum Installationszustand, liegen außerhalb des exportierten Bestands (ADR-007) und werden von keinem Import überschrieben. Nach jedem Import ist der Zähler anzuheben — auch nach „vollständig wiederherstellen", da spätere lokale Änderungen sonst gegen wiederhergestellte Fassungen verlieren würden.
- Jede schreibende Operation der Repository-Schicht vergibt die Änderungskennung nach 4.3. Das ist eine Zusicherung dieser Schicht, nicht der Aufrufer.
- Die Wirkungsübersicht vor einem Import weist Konflikte gesondert aus (ADR-007, 4.6).
- Pflichttestfälle:
  - Übernehmen einer fremden Gewinnerfassung erzeugt **keine** neue Revision und ändert die `geraeteID` nicht.
  - Wechselseitiger Import zweier Bestände konvergiert; ein zweiter Durchlauf bewirkt keine Änderung mehr.
  - Eine lokale Änderung nach einem Import erhält eine Revision oberhalb aller importierten.
  - Gleiche Revision bei unterschiedlicher `geraeteID` wird als Konflikt gemeldet, in **beiden** Vergleichsrichtungen mit identischem Ergebnis; keine Fassung wird still verworfen.
  - Löschung gegen Änderung bei gleicher Revision: Konflikt, keine stille Löschung.
  - Grabstein gegen ältere Änderung, Grabstein gegen neuere Wiederherstellung, Grabstein gegen gleichrangige Wiederherstellung.
  - „Vollständig wiederherstellen" hebt den lokalen Zähler an; eine anschließende lokale Änderung gewinnt.

## 7. Spätere Änderungsmöglichkeiten

Bei Einführung von CloudKit (P13) wird diese ADR um das Verhalten bei Teilübertragungen, Netzfehlern und Wiederholungen ergänzt; das Zähler- und Konfliktmodell bleibt davon unberührt. Eine feinere, feldweise Auflösung für ausgewählte Felder bleibt möglich, erfordert aber eine bewusste Entscheidung und eine Oberfläche, die das Ergebnis sichtbar macht.
