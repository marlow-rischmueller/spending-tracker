import Foundation

/// Die alleinige, app-weite Laufsperre aus ADR-005 §4.5/K9 (Entscheidung 8 der P7-Akzeptanzmatrix).
/// Genau eine Instanz je Prozess wird sowohl von der schmalen App-Integration als auch von
/// `WiederholungsRegelverwaltung` verwendet – ansonsten wäre die Serialisierung wirkungslos.
///
/// **Bloße Aktor-Isolation genügt hier NICHT:** Ein Actor ist an jedem `await` innerhalb einer
/// isolierten Methode reentrant. Ein direktes `try await erzeugung.vollstaendigenLaufDurchfuehren
/// (heute:)` als Methodenrumpf würde einem zweiten, gleichzeitigen Aufruf erlauben, genau während
/// dieser Unterbrechung ebenfalls einzutreten und einen eigenständigen zweiten Lauf zu starten –
/// exakt die Duplizierung, die ADR-005 §4.5/K9 ausschließt.
///
/// **Kettenspitzen-Modell (P8-Akzeptanzmatrix Abschnitt 3.4, Punkt 2 – ersetzt sowohl die frühere, auf
/// `Task.yield()` gestützte Schleifen-Fassung als auch eine zwischenzeitliche Fassung mit einem
/// koaleszierenden `ausstehendesHeute`, die einen echten Snapshot-Fall bei mehreren dicht
/// aufeinanderfolgenden Anforderungen nicht schloss – siehe unten).** Jeder tatsächlich registrierte
/// Lauf ist ein „Segment" mit einer eindeutigen, monoton steigenden `spitzenKennung`. Reicht die
/// aktuelle Kettenspitze einem Aufrufer nicht (weder `heute` noch die angeforderte Generation, siehe
/// unten, sind abgedeckt), verkettet er **synchron, ohne Suspendierungspunkt, genau EIN eigenes neues
/// Segment an die dann aktuelle Kettenspitze** – nicht an einen bereits als „verkettet" markierten
/// Zwischenzustand. Jeder Aufrufer, dessen Anforderung von der Kette zum Zeitpunkt seines Aufrufs
/// nicht erfüllt wird, erhält dadurch garantiert ein Segment, dessen Kennung über der Kennung liegt,
/// die die Kette zu diesem Zeitpunkt trug – strukturell durch die Verkettung selbst, nicht durch eine
/// Annahme über die tatsächliche Lese-Reihenfolge innerhalb eines fremden Segments. Ein Segment, dessen
/// Vorgänger noch läuft, wartet zunächst auf dessen Abschluss (`await vorheriger.value`, Ergebnis/Fehler
/// bewusst ignoriert) und führt danach seinen eigenen Lauf mit dem bei seiner Erzeugung festgelegten
/// `heute` durch. Prüfung und Verkettung bleiben dabei vollständig schleifenfrei und stützen sich nicht
/// auf `Task.yield()`/Executor-Fairness. Jedes Segment räumt seinen eigenen Zustand **innerhalb seines
/// eigenen Rumpfs** auf, bevor es zurückkehrt oder wirft – dadurch sieht jeder Aufrufer, der
/// `segment.value` abwartet (ob Vorgänger-Await eines Nachfolgesegments oder ein regulärer Aufrufer),
/// die aufgeräumte Sperre garantiert schon, sobald `value` sich auflöst; ein separates, an eine
/// bestimmte Aufrufer-Stackframe gebundenes `defer` wäre hierfür nicht robust genug (ein Segment kann
/// durch ein bereits verkettetes Nachfolgesegment „überholt" werden, bevor sein eigener Rumpf fertig
/// ist) – der Zustand wird deshalb nur zurückgesetzt, wenn das abschließende Segment noch die aktuelle
/// Kettenspitze ist.
///
/// **Generationskennung als Schutz gegen den Snapshot-Fall (P8-Akzeptanzmatrix Abschnitt 3.4, Punkt
/// 1).** `WiederholungsRegelverwaltung.serieAnlegen(...)`/`regelAendern(...)` benötigen nach ihrem
/// eigenen Schreibvorgang einen Lauf, der diesen Schreibvorgang garantiert sieht – ein reiner
/// `heute`-Vergleich reicht dafür nicht: Ein bereits laufendes Segment mit identischem `heute` kann
/// seinen Lesevorgang vor dem Commit des Schreibers begonnen haben und würde die soeben angelegte
/// Serie/Version dann fälschlich nicht sehen, obwohl `heute` übereinstimmt. `generationNachSchreibenErmitteln()`
/// liefert dafür **nach** dem eigenen Schreibvorgang die Kennung, die ein danach registriertes Segment
/// mindestens tragen wird; `durchfuehren(heute:mindestensGeneration:)` erzwingt bei Bedarf ein neu
/// registriertes Segment, selbst wenn die aktuelle Kettenspitze `heute` bereits abdeckt. Die Lesung
/// muss zwingend **nach** dem Schreibvorgang erfolgen: Ein vor dem Schreibvorgang gelesener Wert könnte
/// ein zeitgleich von einem unabhängigen Aufrufer registriertes, aber noch mit dem alten Datenstand
/// lesendes Segment fälschlich als „ausreichend" durchwinken.
///
/// **Frühere Fassung unzureichend (gefunden vor Implementierung der P8-UI-Bildschirme, kein
/// Produktivfehler in freier Wildbahn):** Eine Zwischenfassung verwaltete für ein bereits verkettetes,
/// aber noch nicht gestartetes Nachfolgesegment ein gemeinsames `ausstehendesHeute` und ließ jeden
/// weiteren, ebenfalls zu spät kommenden Aufrufer daran anhängen (`nachlaufVerkettet`-Flag), statt ein
/// eigenes Segment zu verketten. Trifft während eines laufenden Segments 1 zunächst Aufrufer A mit
/// `mindestensGeneration = 2` ein (verkettet Segment 2, Kennung 2) und **bevor Segment 2 startet**
/// zusätzlich Aufrufer B mit `mindestensGeneration = 3`, hängte B sich an Segment 2 – das aber nur
/// Kennung 2 trägt und dessen Ausführung damit keine strukturelle Garantie mehr trug, den (späteren)
/// Schreibvorgang von B zu sehen; die Korrektheit hing an diesem Punkt wieder von einer Argumentation
/// über tatsächliche Lese-/Schreib-Reihenfolge ab statt an einer direkt nachweisbaren Kettenkennung –
/// exakt die Art Annahme, die an dieser Stelle bereits einmal (`Task.yield()`) nicht robust genug war.
/// Das Kettenspitzen-Modell oben schließt das strukturell: B hätte statt anzuhängen ein eigenes Segment
/// 3 an Segment 2 verkettet und wäre erst nach dessen Abschluss zurückgekehrt.
public actor WiederholungsErzeugungsLauf {
    private let erzeugung: any WiederholungsErzeugung

    /// Die aktuelle Kettenspitze – das zuletzt verkettete Segment, gleich ob es bereits läuft oder
    /// noch auf seinen Vorgänger wartet.
    private var kettenspitze: Task<WiederholungsErzeugungsErgebnis, Error>?
    /// Das `heute`, das die Kettenspitze abdeckt.
    private var spitzenHeute: Kalendertag?
    /// Die Kennung der Kettenspitze – zugleich die Schreib-Generation für `mindestensGeneration` unten.
    private var spitzenKennung: Int?
    private var naechsteSegmentKennung = 1

    /// Testhaken: wird synchron als Teil der Registrierung eines neuen Segments aufgerufen – direkt
    /// nachdem `kettenspitze`/`spitzenHeute`/`spitzenKennung` gesetzt wurden, aber bevor auf dessen
    /// Abschluss gewartet wird. Nur über `@testable import` sichtbar, analog
    /// `SwiftDataSpeicher.naechsterTestFehlerBeimSpeichern` (`docs/testing/README.md`). Erlaubt einem
    /// Test, deterministisch auf den exakten Moment einer Registrierung zu warten – etwa um zu
    /// belegen, dass ein Aufrufer A sein Segment tatsächlich registriert hat, bevor ein Aufrufer B
    /// seine Generation liest –, ohne sich auf `Task.yield()`/Timing zu verlassen. Vorgabewert `nil`,
    /// keinerlei Wirkung außerhalb von Tests.
    var testHakenNachRegistrierung: (@Sendable (Int) async -> Void)?

    public init(erzeugung: any WiederholungsErzeugung) {
        self.erzeugung = erzeugung
    }

    /// Setzt `testHakenNachRegistrierung` von außerhalb des Actors – eine reine Eigenschaftszuweisung
    /// ist von außen nicht aktor-isoliert möglich, siehe Dokumentation der Eigenschaft.
    func testHakenSetzen(_ haken: @escaping @Sendable (Int) async -> Void) {
        testHakenNachRegistrierung = haken
    }

    /// Reine Lesefunktion ohne Seiteneffekt: die Kennung, die ein **danach** verkettetes Segment
    /// mindestens tragen wird. Aufrufer, die einen Lauf benötigen, der ihren eigenen, bereits
    /// abgeschlossenen Schreibvorgang garantiert sieht, lesen diesen Wert **nach** dem Schreibvorgang
    /// und übergeben ihn als `mindestensGeneration` an `durchfuehren(...)` (siehe Typdokumentation).
    public func generationNachSchreibenErmitteln() -> Int {
        naechsteSegmentKennung
    }

    /// Führt den vollständigen Erzeugungslauf aus oder hängt sich an eine bereits ausreichende
    /// Kettenspitze an. „Ausreichend" heißt: die Kettenspitze deckt mindestens `heute` ab **und** trägt
    /// mindestens `mindestensGeneration` (Vorgabewert `0`, von jeder Kettenspitze erfüllt). Reicht die
    /// aktuelle Kettenspitze nicht, verkettet dieser Aufrufer synchron ein eigenes neues Segment an sie
    /// – und kehrt garantiert erst zurück, sobald ein Segment mit einer Kennung mindestens
    /// `mindestensGeneration` abgeschlossen ist. Zu jedem Zeitpunkt läuft trotzdem höchstens eine
    /// tatsächliche Ausführung von `vollstaendigenLaufDurchfuehren(...)` (Invariante 15 der P7-Matrix
    /// bleibt gewahrt) – Segmente einer Kette laufen strikt nacheinander, nie parallel.
    public func durchfuehren(
        heute: Kalendertag, mindestensGeneration: Int = 0
    ) async throws -> WiederholungsErzeugungsErgebnis {
        if let kettenspitze, let spitzenHeute, let spitzenKennung,
            heute <= spitzenHeute, spitzenKennung >= mindestensGeneration
        {
            return try await kettenspitze.value
        }
        return try await naechstesSegmentVerketten(heute: heute)
    }

    /// Verkettet synchron, ohne Suspendierungspunkt, genau ein neues Segment an die aktuelle
    /// Kettenspitze (oder startet das allererste Segment, falls noch keine existiert). Die neue
    /// Kettenspitze-Kennung ist per Konstruktion höher als jede zuvor über
    /// `generationNachSchreibenErmitteln()` gelesene Kennung (der Zähler steigt monoton und wurde zum
    /// Zeitpunkt jener Lesung noch nicht über den hier vergebenen Wert hinaus erhöht) – das neue
    /// Segment erfüllt deshalb strukturell jede `mindestensGeneration`, die einen Aufrufer hierher
    /// geführt hat, unabhängig davon, wessen Schreibvorgang tatsächlich zuletzt committet wurde.
    private func naechstesSegmentVerketten(heute: Kalendertag) async throws -> WiederholungsErzeugungsErgebnis {
        let vorheriger = kettenspitze
        let kennung = naechsteSegmentKennung
        naechsteSegmentKennung += 1
        // Die Kette deckt nie ein früheres Datum ab als bereits zugesagt.
        let zielHeute = max(heute, spitzenHeute ?? heute)
        let neuerTask = Task { [weak self] () -> WiederholungsErzeugungsErgebnis in
            guard let self else { throw WiederholungsErzeugungsLaufFehler.interneInkonsistenz }
            if let vorheriger {
                _ = try? await vorheriger.value
            }
            return try await self.segmentAusfuehren(heute: zielHeute, kennung: kennung)
        }
        kettenspitze = neuerTask
        spitzenHeute = zielHeute
        spitzenKennung = kennung
        await testHakenNachRegistrierung?(kennung)
        return try await neuerTask.value
    }

    /// Führt den eigentlichen Erzeugungslauf aus und räumt **innerhalb dieses Rumpfs** den Zustand auf,
    /// bevor der Rumpf zurückkehrt oder wirft – siehe Typdokumentation, warum das robuster ist als ein
    /// an eine Aufrufer-Stackframe gebundenes `defer`. Setzt `kettenspitze`/`spitzenHeute`/
    /// `spitzenKennung` nur zurück, wenn dieses Segment noch die aktuelle Kettenspitze ist (nicht
    /// bereits durch ein verkettetes Nachfolgesegment ersetzt wurde).
    private func segmentAusfuehren(heute: Kalendertag, kennung: Int) async throws -> WiederholungsErzeugungsErgebnis {
        do {
            let ergebnis = try await erzeugung.vollstaendigenLaufDurchfuehren(heute: heute)
            segmentAbgeschlossen(kennung: kennung)
            return ergebnis
        } catch {
            segmentAbgeschlossen(kennung: kennung)
            throw error
        }
    }

    private func segmentAbgeschlossen(kennung: Int) {
        guard spitzenKennung == kennung else { return }
        kettenspitze = nil
        spitzenHeute = nil
        spitzenKennung = nil
    }
}

/// Interner, praktisch unerreichbarer Fehler (kein Force-Unwrap/-Try): tritt nur ein, wenn der Actor
/// bereits deallokiert wurde, während ein verkettetes Segment noch auf seinen Vorgänger wartete.
public enum WiederholungsErzeugungsLaufFehler: Error, Equatable, Sendable {
    case interneInkonsistenz
}
