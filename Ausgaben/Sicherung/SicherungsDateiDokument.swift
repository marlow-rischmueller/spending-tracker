import SwiftUI
import UniformTypeIdentifiers

/// `FileDocument`-Brücke für `.fileExporter`/`.fileImporter`: transportiert die rohen JSON-Bytes einer
/// `SicherungsDatei` (F-21, F-22, ADR-007). Bewusst roh (`Data`) statt über `Codable` typisiert –
/// Lesen/Schreiben der eigentlichen `SicherungsDatei` bleibt Aufgabe von `JSONEncoder`/`JSONDecoder`
/// an der Aufrufstelle, dieser Typ ist nur der Transportbehälter für SwiftUIs Datei-Dialoge.
struct SicherungsDateiDokument: FileDocument {
    static var readableContentTypes: [UTType] { [.json] }
    static var writableContentTypes: [UTType] { [.json] }

    var daten: Data

    init(daten: Data) {
        self.daten = daten
    }

    init(configuration: ReadConfiguration) throws {
        daten = configuration.file.regularFileContents ?? Data()
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: daten)
    }
}
