import AusgabenDomain
import Foundation
import SwiftData

extension SwiftDataSpeicher: GrabsteinRepository {
    /// Nicht `private`: Wird auch von `AusgabeRepository+SwiftDataSpeicher.swift`
    /// (`endgueltigLoeschen`) und `ImportSchreiber+SwiftDataSpeicher.swift` wiederverwendet.
    func zeile(grabsteinID id: UUID) throws -> SDGrabstein? {
        var deskriptor = FetchDescriptor<SDGrabstein>(predicate: #Predicate { $0.id == id })
        deskriptor.fetchLimit = 1
        return try context.fetch(deskriptor).first
    }

    public func alle() async throws -> [Grabstein] {
        try context.fetch(FetchDescriptor<SDGrabstein>()).map(domaene)
    }

    public func finden(id: UUID) async throws -> Grabstein? {
        try zeile(grabsteinID: id).map(domaene)
    }

    /// Nicht `private`: Wird auch von `AusgabeRepository+SwiftDataSpeicher.swift` und
    /// `ImportSchreiber+SwiftDataSpeicher.swift` wiederverwendet.
    func neueLeereGrabsteinZeile(id: UUID) -> SDGrabstein {
        let neue = SDGrabstein(id: id, entitaetsTyp: EntitaetsTyp.ausgabe.rawValue, revision: 0, geraeteID: UUID())
        context.insert(neue)
        return neue
    }
}
