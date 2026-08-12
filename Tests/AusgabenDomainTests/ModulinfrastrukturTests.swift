import AusgabenDomain
import Testing

@Suite("AusgabenDomain - Modulinfrastruktur")
struct ModulinfrastrukturTests {
    @Test("AusgabenDomainInfo ist über die öffentliche Schnittstelle importierbar")
    func testModulNameIstErreichbar() {
        // Dieser Test prüft die öffentliche Schnittstelle (kein @testable), dass
        // das Modul korrekt gebaut, eingebunden und importiert werden kann.
        #expect(AusgabenDomainInfo.modulName == "AusgabenDomain")
    }
}
