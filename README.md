# Spending Tracker

> Personal Project · Native iOS · Swift, SwiftUI, SwiftData · Local-first

Spending Tracker is a native iPhone app for logging personal expenses quickly, handling recurring payments and seeing where the money goes. Data is stored locally on the iPhone, with no account, backend or cloud service. Backups are JSON files that the user exports and imports through the iOS file dialog.

**Status:** Personal, non-commercial project. The core feature set is implemented and the app has been installed and tested on my own iPhone. App lock and a formal device acceptance are still open, and the app is not distributed through the App Store or TestFlight.

---

## Motivation

Small, spontaneous expenses are easy to forget, and recurring payments change over time through price changes, pauses or cancellations. The app aims to make entering an expense take only a few seconds, to keep the history of recurring payments correct when their rules change, and to keep full control over the data without an account or a cloud service.

---

## Key Features

- **Quick entry:** amount and category in two steps, with merchant suggestions, quick access for frequent merchants and undo
- **Master data:** categories with one level of sub-categories, merchants with optional logos, payment sources; archiving instead of deleting
- **Recurring expenses:** versioned rules with pauses, skipped dates, cancellation, month-end handling and a preview of upcoming dates
- **Overview and analytics:** shared period filter, key figures, searchable and filterable list, charts and drill-down
- **Data ownership:** 30-day trash, full JSON backup, restore or merge import including merchant logos
- **Privacy:** no account, no server, no tracking; merchant logos are picked without photo library access

The user interface is in German. The app and its internal modules retain the original German project name, Ausgaben ("expenses").

---

## Architecture

![Three layers on the device: the SwiftUI app uses the AusgabenDomain package with the business rules and repository protocols, and AusgabenPersistenz implements these protocols with SwiftData. Recurring expenses, money and dates, and backup and restore are part of the domain layer.](docs/images/architecture.svg)

- **AusgabenDomain** is a Swift package without dependencies. It contains the domain model, the business rules and the repository protocols.
- **AusgabenPersistenz** implements the protocols with SwiftData, including a versioned schema and migrations. No SwiftData type leaves this layer.
- **The app target** contains only SwiftUI screens, navigation and view state.

Amounts are stored as integer cents and dates as calendar days without a time of day; the current date comes from an injected clock. Key decisions are recorded as Architecture Decision Records in [`docs/decisions/`](docs/decisions/).

---

## Repository Structure

```
├── Ausgaben/                # SwiftUI app target
├── Sources/
│   ├── AusgabenDomain/      # Domain model, business rules, repository protocols
│   └── AusgabenPersistenz/  # SwiftData adapter, schema and migrations
├── Tests/                   # Unit, persistence and migration tests (Swift Testing)
├── AusgabenUITests/         # UI tests (XCUITest)
├── scripts/                 # Local check script
└── docs/                    # Specification, architecture, ADRs, test strategy, reviews
```

---

## Technologies

| Category | Tools |
|---|---|
| Language | Swift 6 language mode for the packages |
| App | SwiftUI, Swift Charts, PhotosUI |
| Persistence | SwiftData, JSON backup |
| Testing | Swift Testing, XCUITest |
| Tooling | Xcode, Swift Package Manager, swift-format |

---

## Testing and Quality

- Unit tests for the domain rules, including month-end and recurrence edge cases
- Persistence and migration tests against stored fixture databases with synthetic test data, plus failure-injection and atomicity tests
- UI tests for the main workflows
- `scripts/pruefen.sh` checks formatting, builds with warnings as errors, runs the package tests, enforces that package code reads the date only through the injected clock and blocks committed signing settings
- Manual checks on a real iPhone are documented in `docs/reviews/`, including the points that did not pass

---

## Setup & Usage

Requires a Mac with Xcode 26; the app targets iOS 26.

```sh
swift test --no-parallel   # domain and persistence tests
sh scripts/pruefen.sh      # full local check
```

Open `Ausgaben.xcodeproj` in Xcode to run the app in the simulator. Installing it on a device needs your own Apple team: copy `Konfiguration/Signing.local.xcconfig.beispiel` to `Konfiguration/Signing.local.xcconfig` and enter your team ID. This file is ignored by Git.

---

## Documentation & Development

The product specification, architecture notes, decision records, test strategy and review reports are in [`docs/`](docs/) and are written in German.

Development is specification-driven: requirements, acceptance criteria and architecture decisions are written first, the code is implemented with AI coding agents under my direction, and changes are reviewed and tested before they are committed.

---

## License

© 2026 Marlow Rischmueller. All rights reserved. The source code is published for viewing; see [LICENSE](LICENSE).
