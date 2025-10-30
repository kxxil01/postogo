# Repository Guidelines

## Project Structure & Module Organization
- `Package.swift` defines the macOS 13 SwiftUI target and PostgresNIO dependencies; shared utilities stay in `Sources/Postogo/Core`.
- Feature code lives in `Sources/Postogo/Features/<FeatureName>/` with `Models`, `Services`, `Stores`, and `Views`; keep view files under 500 LOC by extracting reusable pieces into sibling components.
- Workspaces hydrate via `ConnectionWorkspaceStore` and persist through `AppPersistence`; extend both deliberately and mirror the feature layout inside `Tests/PostogoTests/`.

## Build, Test, and Development Commands
- `swift build` — compile the app; run before sending a PR.
- `swift run` — launch the Postogo app window for manual verification.
- `swift test` — execute XCTest suites; add `--filter Module.Case` to scope work-in-progress tests.

## Coding Style & Naming Conventions
- Follow Swift API Design Guidelines; PascalCase types, camelCase properties, and SCREAMING_SNAKE for process-wide constants.
- Use four-space indentation and prefer computed helpers over stored state in SwiftUI views.
- Compose granular files (<500 LOC) by extracting helpers into extensions or peer views (`*Components.swift`) for readability and faster iteration.
- Document non-obvious business rules with concise `///` comments and keep placeholder code fenced behind `TODO:` markers.

## Current Status & Roadmap
- Completed: connection CRUD with favorites, password prompts, and disconnects; schema explorer, table inspector with paged sample rows + CSV/JSON export; query console with paged results, export, and persistent per-tab history; workspace/session state persisted across launches.
- In Progress: richer workspace tooling (index/constraint viewers, filters, multi-result SQL console, history replay UX polish), background-safe exports, and handling of long-running queries.
- Next Up: SSH tunnel + TLS verification in connection configs, Keychain-backed credential storage, undo/redo integration, automated store tests, and resilient query parsing for multi-statement scripts.

## Testing Guidelines
- Use XCTest with `PostgresNIO` fakes/mocks to cover store logic; name classes `<TypeName>Tests` and keep assertions specific.
- Add regression tests for each bug fix and ensure pagination/export flows are exercised with small and large datasets.
- Run `swift test` locally (and list it in PR verification notes) before requesting review.

## Commit & Pull Request Guidelines
- Write imperative, scope-focused commit messages (`Add workspace history persistence`) and reference issues with `Fixes #id` when applicable.
- PRs must outline motivation, summarize key changes, note validation steps (`swift build`, `swift test`, manual scenarios), and attach screenshots for UI updates.
- Keep branches rebased on `main` and resolve conflicts before review; let reviewers know about follow-up tickets spawned from TODOs.
