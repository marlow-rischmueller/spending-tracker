import AusgabenDomain
import SwiftUI

/// Anlegen/Bearbeiten eines Händlers: Name, Symbol, optionale Standardkategorie (P9.1 Schritt 6).
///
/// Bewusst eine eigene Ansicht statt einer Erweiterung von `StammdatenFormularAnsicht` – deren
/// Dokumentation legt „ohne Kenntnis der konkreten Entität" ausdrücklich fest, und die
/// Standardkategorie-Auswahl sowie die Logo-Rücksicht (I-4) sind ausschließlich für Händler relevant.
struct HaendlerFormularAnsicht: View {
    let titel: LocalizedStringKey
    /// `true`, solange der bearbeitete Händler ein eigenes Logo trägt (I-4: Symbol und Logo schließen
    /// sich aus). Das Formular zeigt dann statt des Symbolgitters einen Hinweis; Name und
    /// Standardkategorie bleiben unabhängig davon änderbar.
    ///
    /// Seit Schritt 7 ist dieser Zustand auflösbar: „Logo entfernen" in `HaendlerDetailAnsicht`
    /// löscht Deskriptor und Datei, danach steht das Symbolgitter wieder zur Verfügung. Symbol und
    /// Logo sind dabei zu keinem Zeitpunkt gleichzeitig gesetzt.
    let hatLogo: Bool
    /// Die Kategorienliste wird von dieser Ansicht selbst geladen (statt vom Aufrufer vorgeladen
    /// übergeben zu werden): Ein als `let` übergebenes, zum Zeitpunkt der Sheet-Erstellung bereits
    /// veraltetes Abbild lieferte in der Praxis vereinzelt eine noch leere Liste, wenn der eigene
    /// Ladevorgang des Aufrufers zu diesem Zeitpunkt noch nicht abgeschlossen war. Der eigene
    /// `.task` dieser Ansicht macht die Standardkategorie-Auswahl unabhängig vom Ladezustand des
    /// Aufrufers.
    let repositories: AppRepositories
    /// Liefert bei Erfolg `nil` (Formular schließt sich); bei einem fachlichen Fehler (z. B.
    /// `HaendlerSpeichernFehler.standardKategorieUnbekannt`, falls die gewählte Kategorie zwischen
    /// Laden und Speichern anderswo archiviert wurde) dessen Beschreibung – das Formular bleibt dann
    /// geöffnet, die Eingaben bleiben erhalten.
    let onSpeichern: (_ name: String, _ symbol: String?, _ standardKategorieID: UUID?) async -> String?

    @Environment(\.dismiss) private var dismiss

    @State var name: String
    @State var symbol: String?
    @State var standardKategorieID: UUID?
    @State private var nichtArchivierteKategorien: [Kategorie] = []
    @State private var wirdGespeichert = false
    @State private var fehlermeldung: String?

    init(
        titel: LocalizedStringKey,
        name: String = "",
        symbol: String? = nil,
        standardKategorieID: UUID? = nil,
        hatLogo: Bool,
        repositories: AppRepositories,
        onSpeichern: @escaping (_ name: String, _ symbol: String?, _ standardKategorieID: UUID?) async -> String?
    ) {
        self.titel = titel
        self.hatLogo = hatLogo
        self.repositories = repositories
        self.onSpeichern = onSpeichern
        _name = State(initialValue: name)
        _symbol = State(initialValue: symbol)
        _standardKategorieID = State(initialValue: standardKategorieID)
    }

    private var nameIstGueltig: Bool {
        !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("stammdaten.formular.name", text: $name)
                        .accessibilityIdentifier("stammdaten.formular.name")
                }

                if hatLogo {
                    Section {
                        Text("haendler.formular.symbol.logo_vorhanden.hinweis")
                            .foregroundStyle(.secondary)
                            .accessibilityIdentifier("haendler.formular.symbol.logo_vorhanden.hinweis")
                    }
                } else {
                    Section("stammdaten.formular.symbol") {
                        ScrollView(.horizontal) {
                            LazyHGrid(rows: [GridItem(.fixed(44))]) {
                                symbolKachel(nil)
                                ForEach(StammdatenAuswahl.symbole, id: \.self) { kandidat in
                                    symbolKachel(kandidat)
                                }
                            }
                            .padding(.vertical, 4)
                        }
                    }
                }

                Section {
                    Picker("haendler.formular.standardkategorie", selection: $standardKategorieID) {
                        Text("haendler.formular.standardkategorie.keine").tag(UUID?.none)
                        ForEach(nichtArchivierteKategorien, id: \.metadaten.id) { kategorie in
                            Text(kategorie.name).tag(UUID?.some(kategorie.metadaten.id))
                        }
                    }
                    .pickerStyle(.inline)
                    .labelsHidden()
                    .accessibilityIdentifier("haendler.formular.standardkategorie")
                } header: {
                    Text("haendler.formular.standardkategorie")
                } footer: {
                    Text("haendler.formular.standardkategorie.hinweis")
                }
            }
            .navigationTitle(titel)
            .navigationBarTitleDisplayMode(.inline)
            .task { await kategorienLaden() }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("allgemein.abbrechen") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("allgemein.speichern") {
                        speichern()
                    }
                    .accessibilityIdentifier("stammdaten.formular.speichern")
                    .disabled(!nameIstGueltig || wirdGespeichert)
                }
            }
            .disabled(wirdGespeichert)
            .alert(
                "fehler.stammdaten.titel",
                isPresented: Binding(
                    get: { fehlermeldung != nil },
                    set: { istPraesentiert in
                        if !istPraesentiert { fehlermeldung = nil }
                    }
                )
            ) {
                Button("allgemein.ok", role: .cancel) {}
            } message: {
                Text(fehlermeldung ?? "")
            }
        }
    }

    private func symbolKachel(_ kandidat: String?) -> some View {
        Button {
            symbol = kandidat
        } label: {
            Group {
                if let kandidat {
                    Image(systemName: kandidat)
                } else {
                    Image(systemName: "circle.slash")
                }
            }
            .frame(width: 40, height: 40)
            .background(symbol == kandidat ? Color.accentColor.opacity(0.2) : Color.clear)
            .clipShape(RoundedRectangle(cornerRadius: 8))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(kandidat ?? "stammdaten.formular.symbol.keins")
    }

    private func kategorienLaden() async {
        do {
            nichtArchivierteKategorien = try await repositories.kategorien.alle(einschliesslichArchivierter: false)
        } catch {
            fehlermeldung = error.localizedDescription
        }
    }

    private func speichern() {
        wirdGespeichert = true
        let getrimmterName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        Task {
            let fehler = await onSpeichern(getrimmterName, hatLogo ? nil : symbol, standardKategorieID)
            wirdGespeichert = false
            if let fehler {
                fehlermeldung = fehler
            } else {
                dismiss()
            }
        }
    }
}
