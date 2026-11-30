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

## Design tokens

Colors, spacing, radii and text styles come from the Figma variables, recorded in `docs/design-tokens.json`. After changing that file, regenerate the asset catalog colors and `App/DesignTokens.swift`:

```bash
python3 scripts/generate_design_tokens.py
```

CI runs the same script with `--check` and fails if the generated files are out of date. In views, use `DesignTokens.Color.*`, `DesignTokens.Spacing.*`, `DesignTokens.Radius.*` and `.tokenFont(.headline)`; never raw hex values or font sizes.
