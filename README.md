# CookFlow

The most efficient cooking app, from buying ingredients to every step of cooking. Native iOS (iPhone, iOS 27), SwiftUI, on-device AI, no server.

## Layout

| Path | What |
| --- | --- |
| `App/` | App target: `CookFlowApp`, screens, design tokens |
| `Packages/CookFlowCore` | SwiftData models, units, shared types |
| `Packages/Scheduler` | Pure Swift multi-dish cooking scheduler |
| `Packages/RecipeAI` | Foundation Models + Vision behind `RecipeGenerating` |
| `Packages/Shopping` | Ingredient merge, pantry filter, grocery providers (Reminders, share sheet) |
| `Widgets/` | Widget extension (Live Activity) |
| `docs/` | Spec and build tasks (`docs/TASKS.md`) |

## Build and test

Requires Xcode 27 with the iOS 27 SDK.

```bash
open CookFlow.xcodeproj
```

Package tests:

```bash
for p in Packages/*/; do swift test --package-path "$p"; done
```
