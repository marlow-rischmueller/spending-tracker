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
/// **Segmentkette statt Schleife (P8-Akzeptanzmatrix Abschnitt 3.4, Punkt 2 – ersetzt die frühere,
/// auf `Task.yield()` gestützte Fassung).** Jeder tatsächlich registrierte Lauf ist ein „Segment" mit
/// einer eindeutigen, monoton steigenden `segmentKennung`. Braucht ein Aufrufer mehr, als das aktuell
/// registrierte Segment leistet – ein späteres `heute` oder eine höhere angeforderte Generation
/// (siehe unten) –, verkettet er **synchron, ohne Suspendierungspunkt** ein Nachfolgesegment: dessen
/// Rumpf wartet zuerst auf den Abschluss des Vorgängers (`await vorheriger.value`) und übernimmt erst
/// danach das zu diesem Zeitpunkt tatsächlich späteste angeforderte Ziel. Prüfung und Registrierung
/// bleiben dadurch – anders als bei der vorherigen Schleifen-Fassung – vollständig schleifenfrei und
/// stützen sich nicht mehr auf `Task.yield()`/Executor-Fairness. Jedes Segment räumt seinen eigenen
/// Zustand **innerhalb seines eigenen Rumpfs** auf, bevor es zurückkehrt oder wirft – dadurch sieht
/// jeder Aufrufer, der `segment.value` abwartet (ob Vorgänger-Await eines Nachfolgesegments oder ein
/// regulärer Aufrufer), die aufgeräumte Sperre garantiert schon, sobald `value` sich auflöst; ein
/// separates, an eine bestimmte Aufrufer-Stackframe gebundenes `defer` wäre hierfür nicht robust genug
/// (ein Segment kann durch ein bereits verkettetes Nachfolgesegment „überholt" werden, bevor sein
/// eigener Rumpf fertig ist).
///
/// **Generationskennung als Schutz gegen den Snapshot-Fall (P8-Akzeptanzmatrix Abschnitt 3.4, Punkt
/// 1).** `WiederholungsRegelverwaltung.serieAnlegen(...)`/`regelAendern(...)` benötigen nach ihrem
/// eigenen Schreibvorgang einen Lauf, der diesen Schreibvorgang garantiert sieht – ein reiner
/// `heute`-Vergleich reicht dafür nicht: Ein bereits laufendes Segment mit identischem `heute` kann
/// seinen Lesevorgang vor dem Commit des Schreibers begonnen haben und würde die soeben angelegte
/// Serie/Version dann fälschlich nicht sehen, obwohl `heute` übereinstimmt. `generationVorSchreibenErmitteln()`
/// liefert dafür **nach** dem eigenen Schreibvorgang die Kennung, die ein danach registriertes Segment
/// mindestens tragen wird; `durchfuehren(heute:mindestensGeneration:)` erzwingt bei Bedarf ein neu
/// registriertes Segment, selbst wenn das aktuell laufende Segment `heute` bereits abdeckt. Die Lesung
/// muss zwingend **nach** dem Schreibvorgang erfolgen: Ein vor dem Schreibvorgang gelesener Wert könnte
/// ein zeitgleich von einem unabhängigen Aufrufer registriertes, aber noch mit dem alten Datenstand
/// lesendes Segment fälschlich als „ausreichend" durchwinken.
public actor WiederholungsErzeugungsLauf {
    private let erzeugung: any WiederholungsErzeugung

    private var laufenderTask: Task<WiederholungsErzeugungsErgebnis, Error>?
    /// Das `heute`, bis zu dem das aktuell registrierte Segment mindestens erzeugt.
    private var laufendesHeute: Kalendertag?
    /// Eindeutige Kennung des aktuell registrierten Segments. Dient zwei Zwecken: (1) als
    /// Schreib-Generation für `mindestensGeneration` unten, (2) intern, damit ein Segment beim eigenen
    /// Abschluss den Zustand nur zurücksetzt, wenn es noch das aktuell registrierte ist (nicht bereits
    /// durch ein verkettetes Nachfolgesegment ersetzt wurde).
    private var segmentKennung: Int?
    private var naechsteSegmentKennung = 1
    /// Ob für das aktuell registrierte Segment bereits ein Nachfolgesegment verkettet wurde – verhindert,
    /// dass mehrere gleichzeitig eintreffende, zu spät kommende Aufrufer je eine eigene Kette anhängen,
    /// statt sich einen gemeinsamen Nachlauf zu teilen.
    private var nachlaufVerkettet = false
    /// Das zu diesem Zeitpunkt späteste angeforderte `heute` eines bereits verketteten Nachfolgesegments
    /// – wächst, solange weitere zu spät kommende Aufrufer eintreffen, bevor das Nachfolgesegment seinen
    /// eigenen Lauf tatsächlich beginnt.
    private var ausstehendesHeute: Kalendertag?

    public init(erzeugung: any WiederholungsErzeugung) {
        self.erzeugung = erzeugung
    }

    /// Reine Lesefunktion ohne Seiteneffekt: die Kennung, die ein **danach** registriertes Segment
    /// mindestens tragen wird. Aufrufer, die einen Lauf benötigen, der ihren eigenen, bereits
    /// abgeschlossenen Schreibvorgang garantiert sieht, lesen diesen Wert **nach** dem Schreibvorgang
    /// und übergeben ihn als `mindestensGeneration` an `durchfuehren(...)` (siehe Typdokumentation).
    public func generationVorSchreibenErmitteln() -> Int {
        naechsteSegmentKennung
    }

    /// Führt den vollständigen Erzeugungslauf aus oder hängt sich an einen bereits laufenden, dafür
    /// ausreichenden an. „Ausreichend" heißt: das aktuell registrierte Segment deckt mindestens
    /// `heute` ab **und** trägt mindestens `mindestensGeneration` (Vorgabewert `0`, von jedem Segment
    /// erfüllt). Reicht das aktuelle Segment nicht, wird synchron ein Nachfolgesegment verkettet, das
    /// nach Abschluss des Vorgängers das zu diesem Zeitpunkt tatsächlich späteste angeforderte Ziel
    /// übernimmt. Zu jedem Zeitpunkt läuft trotzdem höchstens eine tatsächliche Ausführung von
    /// `vollstaendigenLaufDurchfuehren(...)` (Invariante 15 der P7-Matrix bleibt gewahrt).
    public func durchfuehren(
        heute: Kalendertag, mindestensGeneration: Int = 0
    ) async throws -> WiederholungsErzeugungsErgebnis {
        guard let laufenderTask, let laufendesHeute, let segmentKennung else {
            return try await neuesSegmentStarten(heute: heute)
        }
        if heute <= laufendesHeute && segmentKennung >= mindestensGeneration {
            return try await laufenderTask.value
        }

        // Das aktuell registrierte Segment reicht nicht: Ziel für ein Nachfolgesegment vormerken
        // (koalesziert mit evtl. bereits wartenden späteren Anfragen).
        ausstehendesHeute = max(ausstehendesHeute ?? heute, heute)

        if nachlaufVerkettet {
            // Es ist bereits ein Nachfolgesegment verkettet, das beim tatsächlichen Start das
            // inzwischen späteste Ziel übernimmt (unten, `naechstesSegmentUebernehmen`) – und dessen
            // Kennung ist per Konstruktion höher als jede zuvor gelesene `mindestensGeneration`
            // (Kennungen steigen monoton, ein danach registriertes Segment trägt immer eine höhere).
            // Einfach an das aktuelle (noch laufende oder bereits verkettete) Segment anhängen.
            return try await laufenderTask.value
        }
        nachlaufVerkettet = true

        let vorheriger = laufenderTask
        let neueKennung = naechsteSegmentKennung
        naechsteSegmentKennung += 1
        let neuerTask = Task { [weak self] () -> WiederholungsErzeugungsErgebnis in
            guard let self else { throw WiederholungsErzeugungsLaufFehler.interneInkonsistenz }
            _ = try? await vorheriger.value
            guard let ziel = await self.naechstesSegmentUebernehmen() else {
                throw WiederholungsErzeugungsLaufFehler.interneInkonsistenz
            }
            return try await self.segmentAusfuehren(heute: ziel, kennung: neueKennung)
        }
        self.laufenderTask = neuerTask
        self.laufendesHeute = ausstehendesHeute
        self.segmentKennung = neueKennung
        return try await neuerTask.value
    }

    private func neuesSegmentStarten(heute: Kalendertag) async throws -> WiederholungsErzeugungsErgebnis {
        let kennung = naechsteSegmentKennung
        naechsteSegmentKennung += 1
        laufendesHeute = heute
        segmentKennung = kennung
        let neuerTask = Task { [weak self] () -> WiederholungsErzeugungsErgebnis in
            guard let self else { throw WiederholungsErzeugungsLaufFehler.interneInkonsistenz }
            return try await self.segmentAusfuehren(heute: heute, kennung: kennung)
        }
        laufenderTask = neuerTask
        return try await neuerTask.value
    }

    /// Übernimmt das zu diesem Zeitpunkt tatsächlich späteste angeforderte Ziel für ein gerade
    /// startendes Nachfolgesegment und erlaubt danach wieder das Verketten eines **weiteren**
    /// Nachfolgesegments – falls währenddessen ein noch späterer Aufrufer eintrifft, verkettet dieser
    /// sich an das jetzt startende Segment, nicht an ein bereits abgeschlossenes.
    private func naechstesSegmentUebernehmen() -> Kalendertag? {
        guard let ziel = ausstehendesHeute else { return nil }
        ausstehendesHeute = nil
        nachlaufVerkettet = false
        return ziel
    }

    /// Führt den eigentlichen Erzeugungslauf aus und räumt **innerhalb dieses Rumpfs** den Zustand auf,
    /// bevor der Rumpf zurückkehrt oder wirft – siehe Typdokumentation, warum das robuster ist als ein
    /// an eine Aufrufer-Stackframe gebundenes `defer`. Setzt `laufenderTask`/`laufendesHeute`/
    /// `segmentKennung` nur zurück, wenn dieses Segment noch das aktuell registrierte ist (nicht bereits
    /// durch ein verkettetes Nachfolgesegment ersetzt wurde).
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
        guard segmentKennung == kennung else { return }
        laufenderTask = nil
        laufendesHeute = nil
        segmentKennung = nil
    }
}

/// Interner, praktisch unerreichbarer Fehler (kein Force-Unwrap/-Try): tritt nur ein, wenn eine
/// Invariante dieser Implementierung verletzt wäre (z. B. `ausstehendesHeute` unerwartet `nil` beim
/// Start eines bereits verketteten Nachfolgesegments, oder der Actor wurde bereits deallokiert).
public enum WiederholungsErzeugungsLaufFehler: Error, Equatable, Sendable {
    case interneInkonsistenz
}
