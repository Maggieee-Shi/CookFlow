# CookFlow iOS App — Design Doc

Nov 28, 2026 · Maggie Shi

## Summary

CookFlow is the most efficient cooking app: a native iOS app that takes a dish you loved at a restaurant and gets it onto your own table: capture it, turn it into an editable recipe, send what's missing to your grocery list, then cook several dishes at once with one timeline that tells you what to do next.

The headline feature is the multi-dish cooking timeline. Photo-to-recipe is only one way recipes get in, because many apps already do it. Everything runs on the phone; v1 has no server. Groceries leave the app as a merged shopping list in Apple Reminders.

Status: design. Target: TestFlight in 5 weeks, App Store in 6.

## Problem, users and differentiation

Home cooks who make more than one dish per meal lose time to ordering: rice is done 20 minutes early, the vegetables go cold, the sauce isn't ready. Recipe apps show each recipe on its own and never plan a whole meal.

**Target users**

- Young professionals and students who cook dinner of 2–4 dishes, often Asian home cooking (rice + mains + a vegetable)
- People who eat out, want to recreate a favourite dish, and need a starting recipe
- People who plan their grocery run on their phone before shopping

**Competition.** Photo-to-recipe is crowded: [DishDecoder](https://apps.apple.com/us/app/dishdecoder/id6742336211), [Recipix](https://apps.apple.com/us/app/-/id6502718973), [Recipeon](https://apps.apple.com/us/app/id6758583650), [Foodii](https://apps.apple.com/us/app/id6747945628) and more all turn a food photo into a recipe and a shopping list.

**Where CookFlow differs**

| Capability | Typical photo-to-recipe app | CookFlow |
| --- | --- | --- |
| Recipe from photo | Yes, usually cloud AI | Yes, on-device first |
| Plan several dishes together | No | Yes: one merged timeline, finish together |
| Equipment limits (burners, oven, rice cooker) | No | Yes |
| Pantry check before buying | Sometimes | Yes, remembered over time |
| One tap to a merged, pantry-filtered grocery list | Rarely | Apple Reminders list by aisle; store carts later |
| Hands-free cooking | Rarely | Steps read aloud, "I'm done" by voice in the app or through Siri, Live Activity timers |

## Goals and non-goals (v1)

**Goals**

1. Cook 2–4 dishes from one timeline so they finish within a few minutes of each other.
2. Make a recipe in under 30 seconds from a photo, menu text, a pasted link or typing, then edit it.
3. Go from "I want to cook this" to a grocery list in Apple Reminders in 2 taps, skipping what's already at home.
4. Share a recipe with a friend as a card or link.
5. Ship on the App Store with no per-user AI cost and no server.

**Non-goals**

- Payments or store checkout inside the app
- Store cart building in v1 (Instacart is closed to new developers; see Integrations)
- Social feed, follows, comments or public recipe pages
- Nutrition and calorie tracking
- Android or web clients
- The receipt splitter (a separate future app)

## Core user flows

Four flows make up the app: capture, library and share, shop, cook. Each runs on its own, so a user can skip shopping or start straight from a saved recipe.

**1. Capture**

1. Tap + and pick an input: dish photo, menu photo, paste text or a link, or type.
2. Optionally add a note ("spicy, had pickled mustard greens, served over rice").
3. The on-device model drafts a recipe: name, servings, ingredients with amounts, steps with times.
4. Review screen: fix anything, mark steps as hands-on or hands-off, set the equipment each step needs.
5. Save to the library.

**2. Library and share**

1. Browse recipes by search; each shows its cover and cooking time. The cover is, in order: the photo the user picked as cover, the latest photo from cooking it, the photo the recipe was captured from, or the dish emoji (🐷, 🍚…).
2. Share sends a recipe card image plus a link. With CloudKit sharing, a friend with the app gets an editable copy.

**3. Shop**

1. Pick one or more recipes for a meal and set servings.
2. The app merges ingredients across recipes (2 cloves + 3 cloves garlic = 5 cloves).
3. Tick what to buy, in total by aisle or dish by dish, or Select all. Starred "always have" staples are listed apart and left out of Select all.
4. Tap Send to Reminders: the ticked items go to one CookFlow list, grouped by aisle, synced to the user's Apple devices. Or tap Share to send them as text.

**4. Cook**

1. Choose the dishes, ASAP or a time to eat, and kitchen equipment (burners, oven, rice cooker). For a time to eat, CookFlow works back to the start time and can add a reminder to start cooking to Apple Reminders.
2. The scheduler builds one timeline across all dishes.
3. Cooking mode shows one step at a time, with the next two steps queued and the dish each belongs to.
4. Hands-off steps start timers, shown as a Live Activity on the lock screen and Dynamic Island.
5. A tap, "I'm done" in hands-free mode, or "Hey Siri, finish this step in CookFlow" moves forward; "what's next" only reads the next step. Any timer can be made longer or shorter, or ended. The timeline re-plans after each change.
6. After the last step, "Dinner's served!" invites a photo (Skip is always one tap). The user picks which dishes the photo becomes the cover for and can add a one-line note.

**5. Diary**

1. Every finished cook becomes a diary entry: date, dishes, photos and note.
2. The Diary tab lists entries newest first, grouped by month; a recipe's detail shows "Cooked N times" with its photos.

## MVP features and screens

Nine screens cover v1; everything below is in scope for the 6-week build.

| Screen | What it does | Key iOS pieces |
| --- | --- | --- |
| Library | Grid of saved recipes, search, tags | SwiftUI `LazyVGrid`, `searchable`, SwiftData `@Query` |
| Capture | Camera or photo picker, menu-text scan, paste, type | `PhotosPicker`, VisionKit `DataScannerViewController`, Vision text recognition |
| Recipe editor | Edit draft: ingredients, steps, durations, equipment, hands-on flag | Forms, drag to reorder, input validation |
| Recipe detail | Read a recipe, scale servings, share | `ShareLink`, `ImageRenderer` for the share card, CloudKit share |
| Meal plan + pantry | Pick recipes, merged ingredient list, have-it toggles | Unit normalisation, merging, persisted pantry |
| Timeline preview | Gantt-style plan of all dishes before cooking | Custom SwiftUI layout, `Canvas` |
| Cooking mode | One step at a time, timers, re-plan on delay | ActivityKit Live Activity, App Intents ("next step"), screen stays awake |
| Dinner's served | Photo prompt after the last step, cover choice, note | Camera (wrapped `UIImagePickerController`), image downscaling |
| Diary | Past cooks with photos and notes, newest first | SwiftData `@Query` on finished sessions, `LazyVStack` |

Also in v1: onboarding (equipment setup), settings, and an About screen with contact details.

## Design process (Figma first)

Maggie designs every screen in Figma before any UI code is written. Claude Code builds each screen from its Figma frame through Figma's MCP server, and builds the non-UI modules (Scheduler, models) while design is in progress.

**Rules for the Figma file, so frames map cleanly to SwiftUI**

1. Start from Apple's iOS UI kit so standard parts (lists, nav bars, sheets, tab bars) map to native SwiftUI views.
2. One Figma page per flow: Capture, Library, Meal plan + pantry, Timeline, Cooking mode, Onboarding + settings.
3. Name frames `Screen/<Name>` (e.g. `Screen/CookingMode`); the SwiftUI view gets the same name plus `View` (`CookingModeView`).
4. Name reusable components as the SwiftUI view they become (`RecipeCard`, `StepRow`, `TimelineBar`, `PantryToggleRow`).
5. Put colors, type and spacing in Figma variables; they become `DesignTokens.swift` and the asset catalog. No raw hex values in frames.
6. Draw every state a screen can be in: empty, loading, error, and "Apple Intelligence not available" for Capture.
7. Light and dark mode for each screen; Dynamic Type at the largest size for at least Cooking mode.
8. Add a short note on each frame for behavior Figma can't show (what a tap does, timers, animations).

**Hand-off.** Each build task in TASKS.md names its Figma frame link. A screen is done when it matches the frame in light and dark mode and passes that task's acceptance criteria.

## Architecture

v1 runs entirely on the phone; store carts plug in later.

- **On the iPhone:** SwiftUI screens (Library, Capture, Editor, Meal plan, Cooking mode) → Scheduler and Shopping; Scheduler → Cooking mode (Live Activities, Siri "next step"); Recipe AI (Foundation Models + Vision); Cooking mode and Recipe AI save to SwiftData (recipes, pantry, cook sessions).
- **Outside the app:** Shopping → Apple Reminders (grocery list grouped by aisle, or share as text); SwiftData ↔ iCloud (CloudKit sync and private sharing); store carts (Instacart or Amazon) attach later as new `GroceryProvider` types.
- **No server in v1.**

## Data model

Six SwiftData models, all synced through the user's private CloudKit database. Steps carry the timing and equipment data the scheduler needs.

| Model | Key fields | Notes |
| --- | --- | --- |
| `Recipe` | id, title, photo, servings, tags, source (photo / menu / text / link), notes, createdAt | Owns ingredients and steps |
| `Ingredient` | name, quantity, unit, category, optional | Normalised unit for merging (g, ml, count) |
| `Step` | order, text, durationMin, activeMin, equipment, dependsOn [Step], canHoldMin | `activeMin` = hands-on time; `canHoldMin` = how long the result can wait before serving |
| `Equipment` | kind (burner, oven, riceCooker, steamer, wok, microwave), count | Set at onboarding |
| `PantryItem` | name, alwaysHave, lastConfirmed | Pre-ticks staples on the shopping list |
| `CookSession` | recipes, servings, targetServeAt, plan [ScheduledStep], status | Saved so a cook can resume after the app closes |

**For photo covers and the diary (approved by Maggie on Nov 29; built in task 5.6):** `Recipe.emoji`, `Recipe.coverPhoto`, `Ingredient.emoji`, `CookSession.note`, and a seventh model `CookPhoto` (image in external storage, takenAt, session, coverFor [Recipe]). Photos are downscaled to about 2048 px (≈1–2 MB) before saving so iCloud storage stays small. A finished `CookSession` with its photos and note is a diary entry.

`ScheduledStep` (not stored separately) = step, start, end, equipment unit assigned. Generated recipes are stored as normal recipes once saved, so the model's output is never trusted unedited.

**Added Dec 28 (round 3, approved):** `Recipe.sourceURL`, `sourceName`, `searchNames`; `Step.doneWhen`, `why`, `isAhead`, `quickText`, `quickMinutes`; `Ingredient.swaps`, `replacement`; `CookSession.swaps`, `aheadChoices`.

Implementation notes (task 2.1):
- CloudKit doesn't keep array order, so `Ingredient` and `Step` carry an `order` field; `Recipe` and `Step` carry a stable `id: UUID`, which the scheduler uses as dish and step id.
- `Ingredient.category` is an `AisleSection` (produce, meat, dairy, pantry, frozen, other), shared through CookFlowCore.
- `CookSession` stores servings per recipe, the plan as `[PlannedStep]` (CookFlowCore's copy of `ScheduledStep`), and each step's real start and finish times, so `replan` can resume after the app closes.
- Enums are stored as raw strings; every attribute has a default and every relationship is optional with an inverse, as CloudKit requires.

## Code structure and interfaces

One Xcode project with the app target plus four local Swift packages. Feature packages never import each other; they talk through models in `CookFlowCore`.

| Folder | Contents |
| --- | --- |
| `App/` | `CookFlowApp`, navigation, screens (`*View`, `*ViewModel`), `DesignTokens.swift` |
| `Packages/CookFlowCore/` | SwiftData models, unit normalisation, shared types |
| `Packages/Scheduler/` | Pure Swift scheduler; no SwiftUI, no SwiftData imports |
| `Packages/RecipeAI/` | Foundation Models + Vision wrappers behind a protocol |
| `Packages/Shopping/` | Ingredient merge, pantry filter, `GroceryProvider` protocol + `RemindersProvider` + `ShareProvider` |
| `Widgets/` | Live Activity + widget extension |
| `docs/` | This spec, `TASKS.md` |

There is no `Proxy/` or backend folder in v1.

**Scheduler API (the contract the UI codes against)**

```swift
public struct SchedulerStep: Sendable, Hashable {
    public let id: UUID
    public let dishID: UUID
    public let durationMin: Int      // total time
    public let activeMin: Int        // hands-on time, <= durationMin
    public let equipment: EquipmentKind?
    public let dependsOn: [UUID]
    public let canHoldMin: Int       // only meaningful for a dish's last step
}

public struct Kitchen: Sendable { public let equipment: [EquipmentKind: Int] }

public struct ScheduledStep: Sendable, Hashable {
    public let stepID: UUID
    public let start: Date
    public let end: Date
    public let equipmentUnit: Int?
}

public struct Plan: Sendable {
    public let steps: [ScheduledStep]
    public let startAt: Date
    public let serveAt: Date
}

// EquipmentKind lives in CookFlowCore (shared with the Equipment model).
// Each error names the step(s) at fault so the editor can show it inline.
public enum SchedulerError: Error, Sendable, Hashable {
    case duplicateStep(UUID)
    case missingDependency(step: UUID, missing: UUID)
    case invalidDuration(step: UUID)  // durationMin <= 0, activeMin < 0, activeMin > durationMin, canHoldMin < 0
    case impossibleEquipment(step: UUID, kind: EquipmentKind)
    case cycle([UUID])                // members in input order
    public var stepIDs: [UUID] { get }
}

public enum SchedulerValidator {
    static func problems(in: [SchedulerStep], kitchen: Kitchen) -> [SchedulerError]  // all, for the editor
    static func validate(_: [SchedulerStep], kitchen: Kitchen) throws               // throws the first
}

public protocol Scheduling {
    func plan(steps: [SchedulerStep], kitchen: Kitchen,
              serveAt: Date?, now: Date) throws -> Plan
    // Plan holds only times, so replan also takes the steps and kitchen.
    // finished: id → when it ended; inProgress: id → when it really started.
    func replan(_ plan: Plan, steps: [SchedulerStep], kitchen: Kitchen,
                finished: [UUID: Date], inProgress: [UUID: Date],
                now: Date) throws -> Plan
}
```

**RecipeAI API**

```swift
public protocol RecipeGenerating {
    var isAvailable: Bool { get }   // Apple Intelligence check
    func recipe(from image: CGImage?, note: String?) async throws -> RecipeDraft
    func recipe(fromText text: String) async throws -> RecipeDraft
    // Added Dec 28: an author's recipe kept in their words, and something to use instead.
    func recipe(from source: SourceRecipe) async throws -> RecipeDraft
    func swap(for ingredient: IngredientDraft, in dish: String) async throws -> IngredientSwap?
}
```

**GroceryProvider API**

```swift
public struct GroceryItem: Sendable, Hashable {
    public let name: String
    public let quantity: Double
    public let unit: String?
    public let aisle: AisleSection   // produce, meat, dairy, pantry, frozen, other
}

public enum GroceryResult: Sendable {
    case exported(listName: String)  // e.g. Reminders
    case openURL(URL)                // future store carts
    case share(text: String)         // plain text for the share sheet (added Nov 30, approved)
}

public protocol GroceryProvider: Sendable {
    var id: String { get }           // "reminders", "share", later "instacart" or "amazon"
    var displayName: String { get }
    var isAvailable: Bool { get async }
    func send(_ items: [GroceryItem], title: String) async throws -> GroceryResult
}
```

v1 ships `RemindersProvider` (EventKit) and `ShareProvider`. A store cart is a new type that conforms to `GroceryProvider`; no other code changes.

A mock of each protocol ships in the package so SwiftUI previews and UI tests never call the real model or network.

## Multi-dish cooking scheduler

The scheduler is a resource-constrained scheduling problem solved with a greedy list scheduler planned backwards from serve time. It runs on the phone in milliseconds for 2–4 dishes (under 60 steps), so no solver or server is needed.

**Inputs**

- Steps from every chosen recipe, each with total time, hands-on time, equipment and the steps it depends on
- Resources: the cook's hands (capacity 1) and each piece of equipment (e.g. 2 burners, 1 oven, 1 rice cooker)
- Target serve time, or "start now"

**Rules**

- A hands-on step holds the cook for its `activeMin`; a hands-off step (simmer, bake, rice cooker) holds only its equipment, so the cook can do another dish's hands-on step at the same time.
- A step starts only after the steps it depends on finish, and only when its equipment is free.
- Each dish's last step should end at serve time; it may end earlier only by up to that step's `canHoldMin` (a braise can wait 20 minutes, a stir-fry 2).

**Algorithm**

1. Build a dependency graph per dish; compute each step's latest start by walking back from serve time (critical path).
2. Sort ready steps by latest start, earliest first, with dishes that cannot wait (low `canHoldMin`) breaking ties.
3. Walk backward in time, placing each step as late as its resources allow; when hands or equipment clash, move the less urgent step earlier.
4. If the plan starts before "now", shift it forward and report the new serve time.
5. During cooking, when a step finishes late or early, re-run from the current state with finished steps fixed.

**Worked example.** Rice, a braise and a vegetable stir-fry with 2 burners and a rice cooker: wash and start rice first (hands-on 5 min, then 40 min hands-off), prep and start the braise while rice cooks, prep vegetables during the braise's simmer, stir-fry in the last 5 minutes so everything lands together.

**Testing.** Pure Swift module with no UI imports; unit tests for dependency order, resource clashes, hold limits and re-planning.

## Integrations

v1 has no server at all: the AI runs on the phone and groceries leave the app as a shopping list. Store carts plug in later through a `GroceryProvider` protocol.

| Integration | Use | How | Limits |
| --- | --- | --- | --- |
| [Foundation Models](https://developer.apple.com/documentation/foundationmodels/analyzing-images-with-multimodal-prompting) | Dish photo + note → structured recipe | `LanguageModelSession` with guided generation into a `@Generable` Recipe struct; image input on iOS 27 | Needs an Apple Intelligence device; [4,096-token on-device context](https://developer.apple.com/forums/thread/833642); approximate recipes, so always editable |
| Vision / VisionKit | Read menu text, pasted screenshots | Text recognition on-device; result fed to the model as text | Handwriting and stylised menus are less reliable |
| Apple Reminders (EventKit) | v1 grocery output | `RemindersProvider` writes one reminder per item into a CookFlow list, grouped by aisle section | Needs the user's Reminders permission; if denied, fall back to share sheet |
| Share sheet | v1 grocery output | `ShareLink` with plain-text list | None |
| CloudKit | Sync and share recipes | SwiftData with CloudKit private database; `CKShare` for sharing | Sharing needs the friend to have an Apple account and the app |

**Store carts: later, not v1.**

| Store | Status (Nov 28, 2026) | Plan |
| --- | --- | --- |
| [Instacart Developer Platform](https://company.instacart.com/business/developers) | Not accepting applications, no waitlist | Preferred cart. Check monthly; add `InstacartProvider` if it reopens |
| [Amazon Add to Cart form](https://webservices.amazon.com/paapi5/documentation/add-to-cart-form.html) | Public link format: adds any number of items by product ID (ASIN) | Candidate `AmazonProvider`. Needs product IDs, so needs Amazon Associates / product API access; check that fresh groceries work |
| Walmart | Decided Nov 28: not using | — |
| [Kroger Public API](https://developer.kroger.com/) | Free, real add-to-cart with shopper sign-in | Skip: Kroger-family stores are mostly outside the Bay Area |
| DoorDash, Safeway, Costco, Target | No public cart API found | Not planned |

## Tech stack

| Layer | Choice |
| --- | --- |
| App languages | English and mainland Chinese (Simplified) only, decided Dec 28. Recipes are searched in the same two languages. Everything on screen is in one language; the cook can switch on the Cook tab |
| Finding a dish | One way, no choice of source: saved or CookFlow recipe, else a real recipe from the web prepared by the on-device AI, else one the AI writes, labelled |
| Language | Swift 6, strict concurrency (async/await, actors) |
| UI | SwiftUI (iOS 27 target), UIKit only where needed (camera scanner) |
| Architecture | MVVM with `@Observable`; feature modules as Swift packages (Scheduler, RecipeAI, Shopping, Cooking) |
| Storage and sync | SwiftData + CloudKit |
| AI | Foundation Models (on-device), Vision / VisionKit |
| System features | ActivityKit (Live Activities), App Intents (Siri, Shortcuts), WidgetKit (tonight's plan), EventKit (Reminders) |
| Networking | `URLSession` + Codable, reserved for future store providers |
| Backend | None in v1 |
| Testing | Swift Testing / XCTest for Scheduler and parsing; XCUITest for capture → save → cook |
| Tooling | Xcode, Instruments, GitHub Actions + fastlane → TestFlight |

## App Store, privacy and testing

v1 has no accounts and no public content, which avoids most App Review friction.

- **No sign-up.** Data lives on device and in the user's iCloud, so the [account-deletion rule](https://developer.apple.com/support/offering-account-deletion-in-your-app) does not apply. If accounts are added later, in-app deletion is required.
- **Sharing is private.** Recipes go only to people the user picks (CloudKit share or a card image), so the user-generated-content rules for reporting and blocking are not triggered. A public recipe feed would need filtering, reporting and blocking first.
- **Privacy label.** Photos are processed on device. Nothing leaves the phone except iCloud sync and the grocery list the user chooses to send.
- **Purchases.** No purchases in the app; v1 exports a grocery list. Reminders access is requested only when the user first taps Send to Reminders.
- **Disclaimer.** Generated recipes are approximations; allergen warnings shown on the editor screen.
- **Testing.** Unit tests for the scheduler and ingredient merging; snapshot tests for timeline layout; UI tests for the main flow; 10–20 TestFlight testers Maggie picks from people who cook at home, before release.

## Milestones

Week 1 runs two tracks: Maggie designs every screen in Figma while Claude Code builds the scheduler, which needs no UI. UI work starts only once the frames exist. Apple Developer Program enrollment goes in on day one because approval can take a day or two and TestFlight needs it. If Figma runs past Dec 6, every later bar slides by the same amount.

| Milestone | Dates |
| --- | --- |
| Enroll in Apple Developer Program | Nov 30 |
| Figma: all screens (Maggie) | Nov 30 – Dec 6 |
| M1 Scheduler engine, no UI (parallel) | Nov 30 – Dec 6 |
| M2 Library, editor, meal plan | Dec 7 – Dec 13 |
| M3 Photo + menu capture | Dec 14 – Dec 20 |
| M4 Pantry + Reminders list | Dec 21 – Dec 27 |
| M5 Cooking mode | Dec 28 – Jan 3 |
| TestFlight beta | Jan 3 |
| M6 Polish + testers | Jan 4 – Jan 10 |
| Submit to App Store | Jan 10 |

## Risks

| Risk | Impact | Mitigation |
| --- | --- | --- |
| On-device model makes poor recipes from photos | Users distrust the app | Ask for a short note with the photo; always show the editor; cloud fallback in v2 if testers need it |
| iOS 27 + Apple Intelligence limits the audience | Fewer users can use photo capture | Text, paste and manual entry work on every iOS 27 phone; photo capture appears only where Apple Intelligence is available |
| No store cart in v1 (Instacart closed) | Users still shop by hand | Reminders list grouped by aisle; GroceryProvider ready for Instacart (if it reopens) or Amazon later |
| Step durations from the model are wrong | Timeline is off | User edits durations; re-plan during cooking; learn from actual step times later |
| Scope creep (social, nutrition, receipt split) | Misses the 6-week target | Non-goals list; anything new goes to v2 |

## Decisions (Nov 28)

| Question | Decision |
| --- | --- |
| Name | CookFlow |
| Pitch | The most efficient cooking app: from buying ingredients to every step of cooking |
| Minimum iOS | iOS 27 only; Apple Intelligence availability check gates photo capture |
| Cloud fallback | Not in v1; revisit after TestFlight feedback |
| TestFlight testers | Maggie picks 10–20 people who cook at home |
| Design process | All screens designed in Figma first; Claude Code reads frames through Figma's MCP server; hand-off = this doc + CLAUDE.md + TASKS.md |
| Groceries | v1 sends a merged, pantry-filtered list to Apple Reminders or the share sheet. Store carts come later through Instacart (if it reopens) or Amazon, decided after v1. Walmart is not used. No server in v1. |
| Visual style (Nov 29) | "Cartoon kitchen": warm cream background, tomato-red actions, chunky brown outlines with hard sticker shadows, SF Pro Rounded headings, and an emoji sticker for every ingredient and dish (picked by the on-device model when it drafts a recipe). Light and dark modes. Each screen shows only what the current step needs. Designs: [Figma](https://www.figma.com/design/C5eTORrYeJVbrZJJZwkeuF). |
| Start of the app (Dec 28) | Tabs are Cook, Plan, Recipes, Diary. Cook asks "What do you want to cook today?" and looks in saved recipes, CookFlow's own recipes, the web (a page opened in the app), then AI if asked. See `IMPROVEMENTS.md`, Round 3. |

No open questions remain.
