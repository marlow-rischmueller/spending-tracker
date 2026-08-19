import Foundation

/// Die Entscheidung einer Person über einen einzelnen Konflikt beim Zusammenführen-Import
/// (ADR-009 §4.6). Nie vorbelegt – es gibt keinen Vorgabewert dieser Aufzählung, jede Konflikt-ID
/// muss ausdrücklich vor dem Schreibplan entschieden sein (`ImportOrchestrierung`).
public enum KonfliktEntscheidung: Equatable, Sendable {
    case lokaleBehalten
    case eingehendeUebernehmen
    case beideBehalten
}
