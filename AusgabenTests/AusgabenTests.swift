//
//  AusgabenTests.swift
//  AusgabenTests
//
//  Created by Marlow Rischmüller on 13.08.26.
//

// Bewusst ohne Testfälle: Fachlogik wird ausschließlich in Tests/AusgabenDomainTests (SwiftPM-Paket,
// Swift Testing, ohne Simulator) geprüft. Dieses Target existiert nur, weil der Xcode-Projektassistent
// es zusammen mit AusgabenUITests anlegt; App-spezifische Unit-Tests kommen erst dazu, wenn im
// App-Target selbst Logik entsteht, die nicht in AusgabenDomain gehört.
