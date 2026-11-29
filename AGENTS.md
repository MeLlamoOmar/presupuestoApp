# Repository Guidelines

## Project Structure & Module Organization

`presupuesto.xcodeproj` defines the app target. Source code lives in `presupuesto/`:

- `App/`: app entry point and tab navigation.
- `Domain/`: finance models, money calculations, currencies, and calendar periods.
- `Data/`: observable `FinanceStore`, queries, and category lifecycle operations.
- `Data/Persistence/`: SwiftData models, repository, and legacy JSON import.
- `Features/`: SwiftUI screens grouped into Dashboard, Movements, Budgets, Categories, and Settings.
- `Shared/Components/`: reusable views; `Assets.xcassets/`: asset catalog.

Keep business rules in Domain or Data and reusable interface elements in Shared. `presupuestoTests/` mirrors Domain and Data, with shared fixtures in `Support/`.

## Engineering Principles

Work as a senior iOS engineer specializing in Swift, SwiftUI, SwiftData, and application architecture. Improve presupuestoApp progressively, focusing on quality, maintainability, performance, security, and data integrity.

- Retain SwiftUI, SwiftData, Observation, and `Decimal` for monetary operations.
- Maintain the separation between domain values and persistence models. Views use `FinanceStore`; `FinanceRepository` maps domain snapshots to SwiftData records.
- Prefer simple solutions; apply SOLID where it provides concrete value. Avoid overengineering and unnecessary abstractions.
- Do not impose MVVM, Clean Architecture, TCA, or another architectural pattern. Do not introduce external dependencies without justification.
- Use modern Swift and Apple's official conventions, consistent with the project's supported toolchain.
- Preserve existing UI and behavior unless the current phase explicitly requests changes. Keep changes within that phase's scope.
- Preserve existing data and financial history. Retain saved budget exchange rates, historical period semantics, and legacy import compatibility unless explicitly addressed by the phase.
- Preserve the save-before-publish behavior of `FinanceStore.commit` and the repository's rollback on failure. Never reset storage as an error-recovery shortcut.

## Workflow for Each Phase

1. Analyze the current implementation before modifying files; understand the interactions between domain models, `FinanceStore`, repositories, SwiftData, and views.
2. Identify affected files and briefly explain the approach before implementing.
3. Implement the scoped changes and add or update relevant tests. Never delete existing tests to resolve errors.
4. Build and run tests when the environment permits. Explicitly report when compilation or test execution is unavailable and explain why.
5. Report changes, decisions, risks, and verification results. Distinguish confirmed behavior from untested assumptions.

Phase 1 establishes automated financial tests. Keep architecture, business logic, and UI unchanged; characterize questionable behavior with tests and document it in `docs/TESTING.md` before proposing fixes.

## Build, Test, and Development Commands

Use Xcode with an SDK supporting the project's iOS 27.0 deployment target.

- `open presupuesto.xcodeproj`: open the project; select the `presupuesto` scheme and a compatible simulator, then press **⌘R** to run.
- `xcodebuild -list -project presupuesto.xcodeproj`: inspect targets and schemes.
- `xcodebuild -project presupuesto.xcodeproj -scheme presupuesto -sdk iphonesimulator -destination 'generic/platform=iOS Simulator' CODE_SIGNING_ALLOWED=NO build`: compile for Simulator without device signing.
- `xcodebuild -project presupuesto.xcodeproj -scheme presupuestoTests -destination 'platform=macOS' CODE_SIGNING_ALLOWED=NO test`: run the Swift Testing suites without launching the app. For iOS, use `-destination 'platform=iOS Simulator,name=<available simulator>,OS=<installed version>'`.

Use SwiftUI previews for focused interface iteration. Device runs require a development team in Signing & Capabilities.
If the active developer directory points to Command Line Tools, use `DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer` for commands when that Xcode installation is available; do not change the machine-wide selection unnecessarily.

## Coding Style & Naming Conventions

Follow existing Swift style: four-space indentation, `UpperCamelCase` types, and `lowerCamelCase` properties and methods. Match filenames to their primary type, such as `BudgetEditor.swift`; organize store extensions as `FinanceStore+Queries.swift`.

Keep user-facing text in Spanish and use `Decimal` and the existing `Money` helpers for monetary values. Preserve the store's main-actor isolation. No formatter or linter is configured; match surrounding code.

## Testing Guidelines

Use Swift Testing (`@Suite`, `@Test`, `#expect`, `#require`) and parameterized cases where helpful. Follow Arrange, Act, Assert; keep cases independent, use explicit dates, and avoid changing global calendar or locale settings. There is no enforced coverage threshold.

The hostless `presupuestoTests` target compiles the actual Domain/Data source files directly, without copies or app initialization. Keep its production source membership and Swift settings aligned with the app when adding files. Give every test a fresh in-memory container; use unique temporary directories and cleanup for disk/import/read-only tests. Never open the normal finance store or real legacy JSON. Preserve existing tests; add regression tests for scoped implementation changes. See `docs/TESTING.md` for coverage, limitations, and characterized behavior.

## Commit & Pull Request Guidelines

Existing commits use concise Spanish descriptions, including `docs: añade ...`; no strict convention is established. Write focused, descriptive commits. PRs should explain the behavior change, link related issues, report build/manual checks, and include screenshots for UI changes. Explain persistence or migration implications. Never commit signing credentials, local finance data, or build products.
Do not create commits automatically. Preserve unrelated work already present in the working tree.
