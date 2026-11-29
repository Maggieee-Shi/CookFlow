# CookFlow — instructions for Claude Code

CookFlow is a native iOS app: the most efficient cooking app, from buying ingredients to every step of cooking.
Full spec: `docs/CookFlow-Design-Doc.md` (exported from the design doc). Build order and acceptance criteria: `docs/TASKS.md`.
Read both before starting any task. Work one task from TASKS.md at a time.

## Fixed decisions (do not change without asking Maggie)

- Platform: iOS 27 only, iPhone only. Swift 6 with strict concurrency on.
- UI: SwiftUI. UIKit only where SwiftUI has no equivalent (e.g. `DataScannerViewController`), wrapped in `UIViewControllerRepresentable`.
- Architecture: MVVM with `@Observable` view models. No third-party UI or architecture frameworks.
- Storage: SwiftData, synced with CloudKit private database. No user accounts, no login.
- AI: Apple Foundation Models + Vision, on-device only. No cloud AI in v1.
- Groceries: v1 exports a merged, pantry-filtered list to Apple Reminders (EventKit) or the share sheet. No store cart APIs in v1.
- Every grocery destination implements the `GroceryProvider` protocol in `Packages/Shopping`; store carts are added later as new providers without changing callers: Instacart if its developer platform reopens, or Amazon (Add to Cart link). Walmart is not used.
- Server: none in v1. Do not create a backend, proxy or database.
- Dependencies: Apple frameworks only in the app. Ask before adding any Swift package.

## Repo layout

```
App/                      app target: CookFlowApp, screens (*View, *ViewModel), DesignTokens.swift
Packages/CookFlowCore/    SwiftData models, units, shared types
Packages/Scheduler/       pure Swift scheduler — no SwiftUI, no SwiftData imports
Packages/RecipeAI/        Foundation Models + Vision behind RecipeGenerating protocol
Packages/Shopping/        ingredient merge, pantry filter, GroceryProvider + RemindersProvider + ShareProvider
Widgets/                  Live Activity + widget extension
docs/                     spec + TASKS.md
```

Feature packages must not import each other; share types through `CookFlowCore`.

## Designs come from Figma

- Every screen is designed in Figma first. Do not invent layouts. If a task's screen has no Figma frame link, stop and ask for it.
- Read frames with the Figma MCP server. Frame `Screen/<Name>` becomes `<Name>View`; a Figma component becomes the SwiftUI view with the same name.
- Colors, type and spacing come from Figma variables → `DesignTokens.swift` and the asset catalog. Never hard-code hex values or font sizes in views.
- Build every state drawn in the frame (empty, loading, error, AI unavailable), light and dark mode, and support Dynamic Type.
- Frame notes describe behavior; follow them. When the frame and the spec disagree, ask.

## Code rules

- No force unwraps (`!`) or `try!` outside tests.
- Async work uses async/await and actors; no completion handlers, no GCD in new code.
- Views stay thin: logic goes in view models or packages so it can be unit tested.
- Every public type in a package has a mock or fake for previews and tests (e.g. `MockRecipeGenerator`, `FixedClock`).
- The scheduler takes `now` as a parameter; never call `Date()` inside it.
- Accessibility: every interactive element has a label; cooking mode must work with VoiceOver.
- No API keys or secrets in v1. If a future store provider needs one, ask before adding a server.
- Ask for Reminders access only when the user first taps Send to Reminders; if denied, fall back to the share sheet.

## Testing

- `Scheduler` and `Shopping` logic: Swift Testing, aim for full branch coverage of the scheduling rules in the spec.
- View models: unit tests with mocks.
- One XCUITest for the main flow: capture (text) → save → plan → cook first step.
- Run all tests before saying a task is done. A task is done only when its acceptance criteria in TASKS.md pass.

## Workflow

1. Pick the next unchecked task in `docs/TASKS.md`.
2. Read the spec sections it lists and its Figma frame, if any.
3. Write or update tests first for logic tasks.
4. Implement, build, run tests, fix.
5. Check the task off in TASKS.md and summarise what changed, what's left, and any spec questions.

Ask Maggie before: changing a fixed decision above, adding a dependency, changing a public API in a package, or touching App Store / signing settings.
