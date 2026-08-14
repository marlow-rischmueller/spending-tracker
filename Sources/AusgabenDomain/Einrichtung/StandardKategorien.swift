import Foundation

/// Die im Spezifikations-Review („Kleinere Präzisierungen") festgelegten Standardkategorien für den
/// Einrichtungsablauf (F-01).
///
/// Reihenfolge ist zugleich die vorgegebene `sortierung` beim Anlegen. „Sonstiges" steht bewusst an
/// letzter Stelle und ist die einzige Systemkategorie (F-07).
public enum StandardKategorien {
    /// Ein einzelner Eintrag der Standardkategorien-Liste, noch ohne Entitätsmetadaten.
    public struct Eintrag: Sendable {
        public let name: String
        public let symbol: String
        public let istSystemkategorie: Bool
    }

    /// Die neun Standardkategorien in der Reihenfolge, in der sie angelegt werden.
    public static let alle: [Eintrag] = [
        Eintrag(name: "Lebensmittel", symbol: "cart", istSystemkategorie: false),
        Eintrag(name: "Restaurant & Café", symbol: "fork.knife", istSystemkategorie: false),
        Eintrag(name: "Wohnen", symbol: "house", istSystemkategorie: false),
        Eintrag(name: "Mobilität", symbol: "car", istSystemkategorie: false),
        Eintrag(name: "Gesundheit", symbol: "cross.case", istSystemkategorie: false),
        Eintrag(name: "Freizeit", symbol: "gamecontroller", istSystemkategorie: false),
        Eintrag(name: "Anschaffungen", symbol: "bag", istSystemkategorie: false),
        Eintrag(name: "Abos & Verträge", symbol: "repeat", istSystemkategorie: false),
        Eintrag(name: "Sonstiges", symbol: "ellipsis.circle", istSystemkategorie: true),
    ]
}
