import SwiftUI

/// Gemeinsames Formular für Name, Symbol und optional Farbe – verwendet zum Anlegen und Bearbeiten
/// von Kategorien, Unterkategorien und Zahlungsquellen (F-06, F-08). Reine Oberflächenkomponente ohne
/// Kenntnis der konkreten Entität: Der Aufrufer konstruiert aus den übergebenen Werten die passende
/// Fachentität und speichert sie über das jeweilige Repository.
struct StammdatenFormularAnsicht: View {
    let titel: LocalizedStringKey
    let zeigtFarbe: Bool
    /// Liefert bei Erfolg `nil` (Formular schließt sich); bei einem fachlichen Fehler (z. B.
    /// `UnterkategorieSpeichernFehler.nameBereitsVergeben`) dessen Beschreibung – das Formular bleibt
    /// dann geöffnet und zeigt sie an, statt den bereits eingegebenen Namen zu verwerfen.
    let onSpeichern: (_ name: String, _ symbol: String?, _ farbe: String?) async -> String?

    @Environment(\.dismiss) private var dismiss

    @State var name: String
    @State var symbol: String?
    @State var farbe: String?
    @State private var wirdGespeichert = false
    @State private var fehlermeldung: String?

    init(
        titel: LocalizedStringKey,
        name: String = "",
        symbol: String? = nil,
        farbe: String? = nil,
        zeigtFarbe: Bool,
        onSpeichern: @escaping (_ name: String, _ symbol: String?, _ farbe: String?) async -> String?
    ) {
        self.titel = titel
        self.zeigtFarbe = zeigtFarbe
        self.onSpeichern = onSpeichern
        _name = State(initialValue: name)
        _symbol = State(initialValue: symbol)
        _farbe = State(initialValue: farbe)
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

                if zeigtFarbe {
                    Section("stammdaten.formular.farbe") {
                        ScrollView(.horizontal) {
                            LazyHGrid(rows: [GridItem(.fixed(44))]) {
                                farbKachel(nil, name: "stammdaten.formular.farbe.keine")
                                ForEach(StammdatenAuswahl.farben, id: \.hex) { kandidat in
                                    farbKachel(kandidat.hex, name: LocalizedStringKey(kandidat.name))
                                }
                            }
                            .padding(.vertical, 4)
                        }
                    }
                }
            }
            .navigationTitle(titel)
            .navigationBarTitleDisplayMode(.inline)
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

    private func farbKachel(_ hex: String?, name: LocalizedStringKey) -> some View {
        Button {
            farbe = hex
        } label: {
            Circle()
                .fill(StammdatenAuswahl.farbe(fuerHex: hex) ?? Color.secondary.opacity(0.3))
                .frame(width: 32, height: 32)
                .overlay {
                    if farbe == hex {
                        Circle().strokeBorder(Color.primary, lineWidth: 2)
                    }
                }
        }
        .buttonStyle(.plain)
        .accessibilityLabel(name)
    }

    private func speichern() {
        wirdGespeichert = true
        let getrimmterName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        Task {
            let fehler = await onSpeichern(getrimmterName, symbol, zeigtFarbe ? farbe : nil)
            wirdGespeichert = false
            if let fehler {
                fehlermeldung = fehler
            } else {
                dismiss()
            }
        }
    }
}
