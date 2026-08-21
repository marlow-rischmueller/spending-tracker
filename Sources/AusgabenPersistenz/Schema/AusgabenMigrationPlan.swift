import AusgabenDomain
import Foundation
import SwiftData

/// Expliziter Migrationsplan von `SchemaV1` über `SchemaV2` nach `SchemaV3` (ADR-003:
/// „Migrationsschritte werden in einem `SchemaMigrationPlan` explizit deklariert, auch wenn sie
/// automatisch möglich wären").
public enum AusgabenMigrationPlan: SchemaMigrationPlan {
    public static var schemas: [any VersionedSchema.Type] {
        [SchemaV1.self, SchemaV2.self, SchemaV3.self, SchemaV4.self, SchemaV5.self]
    }

    public static var stages: [MigrationStage] {
        [migrationV1ZuV2, migrationV2ZuV3, migrationV3ZuV4, migrationV4ZuV5]
    }

    /// Die Stufe ist bewusst `.custom` statt `.lightweight`, obwohl das neue Attribut
    /// `SDAusgabe.waehrungscode` einen Vorgabewert trägt und rein strukturell auch leichtgewichtig
    /// migrierbar wäre: `didMigrate` setzt `waehrungscode` zusätzlich ausdrücklich auf
    /// `Geldbetrag.waehrung` (statt sich auf den Attribut-Vorgabewert zu verlassen) und normalisiert
    /// leere bzw. nur aus Leerraum bestehende `notiz`-Werte auf `nil`. Letzteres ist eine echte
    /// Datenwert-Transformation, kein reines Strukturmapping – genau das, was ein Migrationstest gegen
    /// den Fixture-Store prüfen muss, um mehr als „der Store öffnet sich" zu belegen (ADR-003).
    static let migrationV1ZuV2 = MigrationStage.custom(
        fromVersion: SchemaV1.self,
        toVersion: SchemaV2.self,
        willMigrate: nil,
        didMigrate: { context in
            let ausgaben = try context.fetch(FetchDescriptor<SchemaV2.SDAusgabe>())
            for ausgabe in ausgaben {
                ausgabe.waehrungscode = Geldbetrag.waehrung
                if let notiz = ausgabe.notiz, notiz.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    ausgabe.notiz = nil
                }
            }
            try context.save()
        }
    )

    /// Diese Stufe ist – anders als `migrationV1ZuV2` – bewusst `.lightweight`: Das neue Attribut
    /// `SDKategorie.istAngeheftet` benötigt keine Datenwert-Transformation, nur seinen
    /// CloudKit-tauglichen Vorgabewert `false` für jede bereits bestehende Zeile. `.lightweight`
    /// bildet das rein strukturell ab, ohne dass ein `didMigrate`-Block etwas zu tun hätte.
    static let migrationV2ZuV3 = MigrationStage.lightweight(
        fromVersion: SchemaV2.self,
        toVersion: SchemaV3.self
    )

    /// `SchemaV3` → `SchemaV4` (P6): rein additiv – die neue Tabelle `SDGrabstein` entsteht leer, keine
    /// bestehende Zeile wird verändert. `.lightweight` genügt, weil kein `didMigrate`-Block etwas zu
    /// tun hätte (anders als `migrationV1ZuV2`, das echte Datenwert-Transformationen vornimmt).
    static let migrationV3ZuV4 = MigrationStage.lightweight(
        fromVersion: SchemaV3.self,
        toVersion: SchemaV4.self
    )

    /// `SchemaV4` → `SchemaV5` (P7): rein additiv – die vier neuen Wiederholungs-Tabellen entstehen
    /// leer, keine bestehende Zeile wird verändert. `.lightweight` genügt aus demselben Grund wie
    /// `migrationV3ZuV4`.
    static let migrationV4ZuV5 = MigrationStage.lightweight(
        fromVersion: SchemaV4.self,
        toVersion: SchemaV5.self
    )
}
