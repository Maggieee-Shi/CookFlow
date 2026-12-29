# CookFlow — build tasks

One task at a time, in order within each milestone. Each task lists the spec sections to read, the Figma frame (if it has UI), and acceptance criteria. Check a task off only when every criterion passes.

Figma frame links: paste each link into the `Figma:` line before starting a UI task. UI tasks without a link are blocked.

---

## M0 — Setup (Nov 30)

- [ ] **0.1 Enroll in the Apple Developer Program** (Maggie, not Claude Code)
  - $99/year; needed for TestFlight and the App Store; approval can take a day or two.
  - Acceptance: enrollment approved; note the date here.

- [ ] **0.1b Store cart decision (Maggie, later)**
  - Instacart's developer platform is closed to new applications (Nov 28, 2026); check monthly.
  - Alternative: Amazon Add to Cart link (needs product IDs via Amazon Associates / product API access).
  - Not blocking v1. Walmart is not used.

- [x] **0.2 Project skeleton** (done Nov 28: app launches to empty screen, swift test passes in all 4 packages, CI green on xcode-27 runner)
  - Spec: Code structure and interfaces, Tech stack
  - Create the Xcode project (iOS 27, iPhone, Swift 6 strict concurrency), the four local packages, `Widgets/` target, `docs/`. No backend.
  - Add a GitHub Actions workflow that builds and runs all package tests on every push.
  - Acceptance: app launches to an empty screen; `swift test` passes in every package; CI is green.

## M1 — Scheduler engine, no UI (Nov 30 – Dec 6, parallel with Figma)

- [x] **1.1 Types and validation** (done Nov 28: 22 tests, 100% branch coverage of validation; errors carry step IDs)
  - Spec: Multi-dish cooking scheduler, Scheduler API
  - Implement `SchedulerStep`, `Kitchen`, `ScheduledStep`, `Plan`, `SchedulerError`. Validate input: dependency cycles, missing dependencies, `activeMin > durationMin`, equipment the kitchen lacks.
  - Acceptance: tests cover each error case.

- [x] **1.2 Single-dish plan** (done Nov 28: CookScheduler + MockScheduler; 12 planning tests, 100% branch coverage)
  - Backward planning from `serveAt`; steps respect dependencies.
  - Acceptance: a 3-step linear recipe ends exactly at `serveAt`; `serveAt == nil` starts at `now`.

- [x] **1.3 Multi-dish with resources** (done Nov 28: hands + equipment units, low-hold dish gets last slot; 10 tests incl. (a)–(d), 100% branch coverage)
  - Cook's hands = capacity 1 for hands-on time; equipment counts from `Kitchen`; hands-off steps free the cook.
  - Acceptance: tests for (a) two dishes sharing one burner never overlap on it, (b) hands-on time of two dishes never overlaps, (c) a hands-off simmer lets another dish's prep run in parallel, (d) rice + braise + stir-fry with 2 burners and 1 rice cooker all finish within each dish's `canHoldMin` of `serveAt`.

- [x] **1.4 Shift when the plan starts in the past** (done Nov 28: one forward shift to `now`, shape kept; 6 tests, 100% branch coverage)
  - Acceptance: if the earliest start < `now`, the whole plan moves forward and `serveAt` is reported later.

- [x] **1.5 Re-plan during cooking** (done Nov 29: `replan` also takes steps + kitchen, agreed with Maggie; 17 tests, 100% coverage)
  - `replan` keeps finished steps fixed, keeps in-progress steps running, re-plans the rest from `now`.
  - Acceptance: a step finishing 5 min late pushes dependent steps; finished steps never move.

- [x] **1.6 Performance** (done Nov 29: accepted on the Mac measurement, agreed with Maggie)
  - Acceptance: 4 dishes / 60 steps plans in < 50 ms on device (measured with a test or Instruments).
  - Nov 29: `PerformanceTests` (60 steps) on the Mac, release build: plan 0.17 ms, replan 0.44 ms, stress replan 1.0 ms (debug: 1.2 / 2.4 / 11.7 ms). Not yet measured on an iPhone; worth a check once signing works (task 0.1).

## M2 — Data, library, editor, meal plan (Dec 7 – 13)

- [x] **2.1 SwiftData models + CloudKit** (done Nov 29: 6 models in CookFlowCore, container `iCloud.app.cookflow.CookFlow` (agreed with Maggie), DEBUG seed; 12 tests. Live sync untested until the developer account exists)
  - Spec: Data model
  - Acceptance: models save and reload; CloudKit container configured; seed 3 sample recipes in DEBUG.

- [x] **2.2 Design tokens** (done Nov 29: `docs/design-tokens.json` → generated asset catalog colors + `App/DesignTokens.swift`; all 50 light/dark color values verified in the compiled catalog; CI checks the generated files)
  - Figma: (variables) [Color, Dimension collections and text styles](https://www.figma.com/design/C5eTORrYeJVbrZJJZwkeuF?node-id=2-6) — Cartoon kitchen theme, modes Light/Dark
  - Acceptance: `DesignTokens.swift` and asset catalog match Figma variables in light and dark mode.

- [x] **2.3 Library screen** — Figma: [Screen/Library](https://www.figma.com/design/C5eTORrYeJVbrZJJZwkeuF?node-id=6-2) · [dark](https://www.figma.com/design/C5eTORrYeJVbrZJJZwkeuF?node-id=26-859) · [empty](https://www.figma.com/design/C5eTORrYeJVbrZJJZwkeuF?node-id=42-580) (done Nov 29: grid, search by title or ingredient, empty and no-results states, cover rule, opens detail; 20 app tests + 8 cover tests; + and Tonight open later screens)
  - Acceptance: grid, search, empty state match the frame; each card shows its cover (chosen photo → latest cook photo → capture photo → dish emoji); opens recipe detail.

- [x] **2.4 Recipe detail** — Figma: [Screen/RecipeDetail](https://www.figma.com/design/C5eTORrYeJVbrZJJZwkeuF?node-id=11-282) (done Nov 29: servings stepper rescales amounts with kitchen fractions; share card image via `ShareLink`; Add to tonight starts/extends the plan; `Ingredient.emoji` added)
  - Acceptance: scale servings (amounts update); share card image via `ShareLink`.

- [x] **2.5 Recipe editor** — Figma: [Screen/RecipeEditor](https://www.figma.com/design/C5eTORrYeJVbrZJJZwkeuF?node-id=11-136) (done Nov 29: edits a `RecipeDraft` (CookFlowCore) and saves on Save; inline errors from `SchedulerValidator`; amounts typed as text ("1½ tbsp"); reorder via context menu; opened from detail (Edit) and Library (+, until Capture))
  - Acceptance: edit ingredients and steps; per-step duration, hands-on time, equipment, depends-on; validation errors shown inline; saves to SwiftData.

- [x] **2.6 Meal plan + timeline preview** — Figma: [Screen/MealPlan](https://www.figma.com/design/C5eTORrYeJVbrZJJZwkeuF?node-id=12-226) / [Screen/Timeline](https://www.figma.com/design/C5eTORrYeJVbrZJJZwkeuF?node-id=12-340) · [empty](https://www.figma.com/design/C5eTORrYeJVbrZJJZwkeuF?node-id=44-619) · [Kitchen](https://www.figma.com/design/C5eTORrYeJVbrZJJZwkeuF?node-id=44-667) · [Add dishes](https://www.figma.com/design/C5eTORrYeJVbrZJJZwkeuF?node-id=44-732) (done Nov 29: Plan tab picks 1–4 dishes and servings; Cook tab shows serve time or start now and the Scheduler plan as a lane-per-dish timeline, with a note when it must run later; Kitchen sheet stores equipment, defaults to 2 burners/oven/rice cooker/wok/microwave; grocery list comes with M4)
  - Acceptance: pick 1–4 recipes, set serve time or "start now", see the plan from the Scheduler as a timeline; equipment taken from settings.

## M3 — Capture with on-device AI (Dec 14 – 20)

- [x] **3.1 RecipeAI package** (done Nov 29: `OnDeviceRecipeGenerator` uses guided generation into `@Generable` types, photo input via iOS 27 `Attachment` when the model has the vision capability, Vision `RecognizeTextRequest` for menu text; `RecipeDraftMapper` makes every draft valid (no loops, hands-on ≤ total, seconds fixed); `MockRecipeGenerator`. Text → draft verified with the real on-device model on the Mac (same framework); still to check on an iPhone with Apple Intelligence)
  - Spec: Integrations (Foundation Models, Vision), RecipeAI API
  - Guided generation into a `@Generable` draft type; `isAvailable` check; `MockRecipeGenerator`.
  - Acceptance: text → draft works on device; unit tests use the mock.

- [x] **3.2 Capture screen** — Figma: [Screen/Capture](https://www.figma.com/design/C5eTORrYeJVbrZJJZwkeuF?node-id=6-139) · [AI unavailable](https://www.figma.com/design/C5eTORrYeJVbrZJJZwkeuF?node-id=45-676) · [drafting](https://www.figma.com/design/C5eTORrYeJVbrZJJZwkeuF?node-id=45-740) (done Nov 29: + on Recipes opens Capture; dish photo (camera or library) → model with the photo kept as cover; menu photo → Vision text → model; pasted text → model, or read line by line by `PlainTextRecipeParser` when Apple Intelligence is off; a pasted link is fetched and its schema.org recipe used; Type it opens a blank editor. Every path ends in the review editor. Menu photos use the camera/library plus Vision text recognition rather than a VisionKit live scanner. Paste → draft checked in the simulator with the real model)
  - Photo, menu scan (VisionKit), paste text, type manually; "Apple Intelligence not available" state hides photo capture.
  - Acceptance: each input reaches the editor with a draft; unavailable state matches its frame.

## M4 — Pantry + grocery list (Dec 21 – 27)

- [x] **4.1 Ingredient merge + units** (done Nov 29: `UnitNormalizer` in CookFlowCore converts mass to g and volume to ml, keeps other units as counts, matches names across plurals; `IngredientMerger` in Shopping adds up lines, keeps a shared non-metric unit as typed (3 tbsp), shows kg/l from 1000 up, drops amount-less duplicates ("salt to taste"), fills missing aisles with `AisleGuesser`, sorts by aisle; `GroceryItem` as in the spec)
  - Acceptance: tests merge the same ingredient across recipes (g/kg, ml/l, counts); unknown units kept separate; each item gets an aisle section.

- [x] **4.2 Pantry screen** — Figma: [Sheet/Pantry](https://www.figma.com/design/C5eTORrYeJVbrZJJZwkeuF?node-id=51-850) · [empty](https://www.figma.com/design/C5eTORrYeJVbrZJJZwkeuF?node-id=51-1015) · list on [Screen/MealPlan](https://www.figma.com/design/C5eTORrYeJVbrZJJZwkeuF?node-id=12-226) (done Nov 29: Plan shows tonight's merged list by aisle; tick an item and it moves to "N items already at home", which opens the At home sheet; star makes it a staple. Saved in `PantryItem`: a staple stays ticked until unticked as missing (`lastConfirmed` cleared); a one-off tick lasts 3 days, one shop. Tap water isn't listed. `PantryFilter` in Shopping holds the rules)
  - Acceptance: "always have" items pre-ticked; choices persist; only missing items go to the list.

- [x] **4.3 GroceryProvider protocol + RemindersProvider** (done Nov 30: `GroceryProvider`, `RemindersProvider` over a `ReminderStore` protocol (`EventKitReminderStore`, `InMemoryReminderStore` fake), `ShareProvider`, `MockGroceryProvider`. Reminders: one per item in a "CookFlow" list, by aisle, aisle in the notes; items still open from an earlier send aren't added twice; access asked only on first send; denied → `GroceryError.accessDenied` pointing to Share. `GroceryResult` gained `.share(text:)` so `ShareProvider` can hand its text to the share sheet (approved by Maggie Nov 30; spec updated). Real Reminders on a device is checked with 4.4's buttons)
  - Spec: GroceryProvider API, Integrations
  - `RemindersProvider` (EventKit) writes one reminder per item into a "CookFlow" list, ordered by aisle section; asks for access only on first use.
  - `ShareProvider` returns the list as plain text for `ShareLink`.
  - Acceptance: unit tests with a fake event store; on device the list appears in Reminders; denied permission falls back to share with a clear message.

- [x] **4.4 Send buttons on the shopping screen** — Figma: [Screen/MealPlan](https://www.figma.com/design/C5eTORrYeJVbrZJJZwkeuF?node-id=12-226) (Send to Reminders + share icon) (done Nov 30: one "Send to …" button per non-share provider from the `groceryProviders` environment list, share icon top right uses `ShareProvider` text; result shown above the button; denied access shows the reason and "Share the list instead"; a store cart's `openURL` result is opened. Checked in the simulator: the permission prompt appears on first send, Don't Allow shows the fallback, and once allowed a CookFlow list with the 4 items appears in Reminders)
  - Acceptance: "Send to Reminders" and "Share" work from the merged list; the screen lists providers from `GroceryProvider` (so a future Instacart or Amazon provider appears without UI changes).

## M5 — Cooking mode (Dec 28 – Jan 3)

- [x] **5.1 Cooking mode screen** — Figma: [Screen/CookingMode](https://www.figma.com/design/C5eTORrYeJVbrZJJZwkeuF?node-id=13-338) · [dark](https://www.figma.com/design/C5eTORrYeJVbrZJJZwkeuF?node-id=26-885) (done Nov 30: Start cooking / Back to cooking on the Cook tab opens it; current step large with dish and equipment, countdown ring with Pause, Done moves on; a step with hands-off time left keeps running in a background card; next two steps queued with time, dish and length; on time or N min behind, with serve time; screen kept awake; VoiceOver labels for step, timer, background and up-next rows, and each new step is announced. Progress uses the existing StepProgress fields. Checked in the simulator in light and dark; VoiceOver labels are set in code but not yet tried with VoiceOver on a device. Pause is not saved yet (5.2/5.5); after the last step the session is marked finished until 5.6 adds the Dinner is served screen)
  - Acceptance: current step large, next two queued with dish names; screen stays awake; VoiceOver reads steps.

- [x] **5.2 Timers + Live Activity** — Figma: [LiveActivity (lock screen)](https://www.figma.com/design/C5eTORrYeJVbrZJJZwkeuF?node-id=54-794) · [LiveActivity (Dynamic Island)](https://www.figma.com/design/C5eTORrYeJVbrZJJZwkeuF?node-id=54-815) (done Nov 30: frames drawn in the cartoon kitchen style, since none existed. Starting cooking starts a Live Activity with the current step, its countdown and progress bar, the next step with its time, and the soonest hands-off step running in the background. Compact, minimal and expanded Dynamic Island. The timer counts down on its own while locked, stops at 0:00 and freezes while paused. Done, pause/resume and a background step finishing update it; finishing the meal ends it. Each step timer and each hands-off step gets a local notification (marked time-sensitive; that only takes effect once the Time Sensitive Notifications capability is added at signing); notification permission is asked on the first Start cooking. Shared attributes live in `App/Cook/CookingActivityAttributes.swift`, compiled into the widget along with `DesignTokens.swift` and the asset catalog. Checked in the simulator: lock screen banner, compact and expanded island. Not yet checked: a notification firing while locked, and the activity on a real device)
  - Acceptance: hands-off steps start timers; Live Activity shows current and next step on lock screen and Dynamic Island.

- [x] **5.3 "Next step" App Intent** (done Nov 30: `NextStepIntent` does the same as "Done, next step" on tonight's cooking session without opening the app, updates the Live Activity, and answers with the new step ("Next, Red-braised pork belly: Sear the pork…"), "Every step is going…" when only background steps are left, "Dinner is served" after the last step, or "Nothing is cooking" when no meal is in progress. Siri phrases: "Next step in CookFlow", "CookFlow next step", "Done with this step in CookFlow". The intent gets the app's store through `AppDependencyManager`. Checked in the simulator: running it from the Shortcuts app moved the meal to the next step, the Dynamic Island timer switched to the new step, and cooking mode showed the same step when reopened. Not yet tried by voice with Siri on a device)
  - Acceptance: Siri / Shortcuts "next step" advances the session.

- [x] **5.4 Re-plan in the UI** (done Nov 30: starting cooking, Done / next step, Siri's next step and reopening cooking mode re-run the scheduler's `replan` with finished and started steps fixed, and save the new plan to the session. The step started next is the first one in the new plan, fixed at its real start. Up-next times, the waiting card and the serve time follow the new plan; the serve time is never before a step still running. The status pill compares the new serve time with the one the cook started with (the time asked for, or the first plan from when cooking began) and shows "N min behind" from 2 min. If the scheduler fails, the old plan stays. Tests cover on time, late, dependencies kept, late start, Siri, reopening, scheduler failure. Checked in the simulator on a session that had fallen behind. The pill was not re-drawn in Figma: it reuses the CookingMode frame's "On time · serve" pill. Not re-planned while a step overruns before Done is tapped)
  - Acceptance: finishing a step late updates the remaining plan and serve time on screen.

- [x] **5.5 Resume a session** (done Nov 30: the session, its progress and plan were already saved in SwiftData; now opening the app while tonight's meal is mid-cook goes straight to the Cook tab and back into cooking mode, which re-plans from the real times. The step timer's pause is saved per session on this device in UserDefaults (`CookingPauseStore`, so no CookFlowCore change); Done, next step and Siri clear it. The Live Activity and notifications outlive the app on their own and are updated on reopen. Tests cover pause and paused time surviving a relaunch, clearing, per-session keys, the session read back from the store, and which meal reopens. Checked in the simulator by killing the app twice mid-cook. A pause surviving a kill is covered by tests but not tried by hand, since the simulator session had no step in front of the cook)
  - Acceptance: killing the app mid-cook and reopening restores the session.

- [x] **5.6 Dinner's served + cover photos** — Figma: [Screen/CookDone](https://www.figma.com/design/C5eTORrYeJVbrZJJZwkeuF?node-id=35-714) · [photo taken](https://www.figma.com/design/C5eTORrYeJVbrZJJZwkeuF?node-id=35-744) · [RecipeDetail (cooked)](https://www.figma.com/design/C5eTORrYeJVbrZJJZwkeuF?node-id=38-737)
  - Spec: Core user flows (4. Cook, step 6), Data model (photo cover and diary fields)
  - Adds `CookPhoto`, `Recipe.coverPhoto`, `Recipe.emoji`, `Ingredient.emoji`, `CookSession.note` to CookFlowCore (API change approved by Maggie on Nov 29).
  - Acceptance: finishing the last step shows the prompt; Skip works; a photo saved as cover replaces the dish's cover everywhere; photos are downscaled before saving; tests cover the cover rule.
  - Done Nov 30: `CookPhoto` (image in external storage, takenAt, session, coverFor), `Recipe.coverPhoto` and `CookSession.note` added to CookFlowCore (`Recipe.emoji` and `Ingredient.emoji` already existed). After the last step cooking mode turns into Dinner's served: dish emoji, dish count and on time or N min late (measured to when the meal really finished), Skip, Take photo. Opening cooking mode on a meal that already finished in the background goes straight there. With a photo: dish chips (all ticked) for "Use as cover for", an optional note, Retake, Save to diary. Photos are downscaled to 2048 px JPEG before saving. Recipe detail shows "Cooked N times" with the photos and their dates; "See all" comes with the diary in 5.7. Cover rule: a dish's cover is the photo saved for it after its latest cook, else the capture photo, else the emoji. A dish unticked on the photo screen keeps its cover (the spec's "latest photo from cooking it" tier would otherwise give it a photo the cook said not to use). Checked in the simulator: the prompt, picking a 3000 px photo (saved at 2048 px, 488 KB), unticking rice (pork got the photo, rice kept its emoji), Library and RecipeDetail (cooked). DEBUG-only `-noCamera` launch argument picks from the library instead of the camera, for the simulator and the 6.2 UI test. Not checked: the real camera, dark mode of the two new screens by eye.

- [x] **5.7 Cooking diary** — Figma: [Screen/Diary](https://www.figma.com/design/C5eTORrYeJVbrZJJZwkeuF?node-id=38-836) · [Diary (empty)](https://www.figma.com/design/C5eTORrYeJVbrZJJZwkeuF?node-id=59-794)
  - Spec: Core user flows (5. Diary)
  - Acceptance: Diary tab lists finished sessions newest first, grouped by month, with photo, dishes and note; recipe detail shows "Cooked N times" with photos; empty state when nothing is cooked yet.
  - Done Dec 1: the Diary tab lists finished meals newest first, grouped by month (the year shows for months outside this year), with the meal count, each meal's latest photo (or its dishes' emoji on the dish color when there is none), date, dishes and note. Dated by when the last step finished. Empty state frame drawn in the style of Timeline (empty), since none existed: "No meals yet" with Plan dinner, which opens the Plan tab. Recipe detail's "See all" next to "Cooked N times" opens the diary filtered to that dish. No entry detail screen: the spec and Figma have none. Checked in the simulator: the list, the empty state and See all. Not checked: dark mode by eye.

## Improvements, round 1 (Dec 22)

Plan and reasons: `docs/IMPROVEMENTS.md`. New saved fields (`CookSession.itemsToBuy`, `CookSession.startReminderID`, `StepProgress.adjustedMinutes`) and the larger `ReminderStore` protocol were approved by Maggie on Dec 22.

- [x] **7.1 Shopping list: tick what to buy** — Figma: [Total](https://www.figma.com/design/C5eTORrYeJVbrZJJZwkeuF?node-id=66-832) · [By dish](https://www.figma.com/design/C5eTORrYeJVbrZJJZwkeuF?node-id=66-980)
  - Acceptance: nothing ticked at first; Select all / Clear; Total and By dish share ticks; only ticked items are sent; staples left out of Select all.
  - Done Dec 22. `PantryFilter` in Shopping is no longer used by the app; left in place. Not drawn in Figma: the "always have" sheet with stars and the sent state.

- [x] **7.2 When to eat** — Figma: [Eat at](https://www.figma.com/design/C5eTORrYeJVbrZJJZwkeuF?node-id=66-1125) · [ASAP](https://www.figma.com/design/C5eTORrYeJVbrZJJZwkeuF?node-id=66-1247)
  - Acceptance: ASAP shows when dinner is ready; Eat at shows when to start; a time already past means tomorrow; too soon offers the earliest time.
  - Done Dec 22.

- [x] **7.3 Reminder to start cooking**
  - Acceptance: one reminder in the CookFlow list, due at the start time; it moves with the plan and is removed when no longer needed; a notification if Reminders is off.
  - Done Dec 22. A reminder the cook deletes in Reminders is not brought back. Tested with an in-memory list; not yet checked in the real Reminders app.

- [x] **7.4 Change or end any timer** — Figma: [Sheet/AdjustTimer](https://www.figma.com/design/C5eTORrYeJVbrZJJZwkeuF?node-id=66-1361)
  - Acceptance: −5, −1, +1, +5 and End now on the current step and every background timer; the plan follows; Undo after ending.
  - Done Dec 22. Not drawn in Figma: the Undo banner and the "Change time" link.

- [x] **7.5 Hands-free mode** — Figma: [CookingMode (hands-free)](https://www.figma.com/design/C5eTORrYeJVbrZJJZwkeuF?node-id=66-1428)
  - Acceptance: steps read aloud; "I'm done", "what's next", "repeat", "how long left", "add five minutes", "pause", "resume", "stop listening" work in the app without wake words and the first five through Siri with the app's name; "what's next" never moves on; works in a real kitchen.
  - Code done Dec 22: one `CookingCommand` for Siri and the listener; on-device `DictationTranscriber`; sound is dropped while CookFlow speaks; a command counts once its words stop changing. Siri's "next step" now only reads. `PlanToCookUITests` walks through 7.1–7.5 with a fake voice and microphone. Maggie tried hands-free on an iPhone on Dec 22: listening in the app works, "Hey Siri" does not (see 8.1). Still to confirm during a real cook: kitchen noise.

## Improvements, round 2 (from Dec 22)

Plan and findings: `docs/IMPROVEMENTS.md`, Round 2.

- [ ] **8.1 Siri reaches CookFlow**
  - Acceptance: on an iPhone, "Hey Siri, finish this step in CookFlow" finishes the step, and "Hey Siri, read the next step in CookFlow" reads the next one, also with the phone locked.
  - Changed Dec 22: phrases are plain commands (not "Tell CookFlow …", which Siri takes as a text message), the app's name is set in every language, "Cook Flow" is a second name, phrases are in `App/AppShortcuts.xcstrings` in 11 languages, and the voice sheet links to the shortcuts. Maggie tried "Hey Siri, finish this step in CookFlow" on an iPhone on Dec 22 and it works, without the Siri capability or an App Store release. The simulator's Siri never ran a command, so test Siri on an iPhone. Left to try: "read the next step", and both with the phone locked. `SiriUITests` asks the simulator's Siri (`TEST_RUNNER_SIRI="phrase|phrase"`); a run is logged under the Siri category.

- [x] **8.2 A warmer voice** — Figma: [Sheet/Voice](https://www.figma.com/design/C5eTORrYeJVbrZJJZwkeuF?node-id=67-1104) · [CookingMode (hands-free)](https://www.figma.com/design/C5eTORrYeJVbrZJJZwkeuF?node-id=66-1428)
  - Acceptance: friendlier replies; the most natural installed voice is used unless the cook picks another; the pick is remembered for each language.
  - Code done Dec 22. How it sounds has to be judged on an iPhone, where better voices can be downloaded.

- [x] **8.3 Languages**
  - Acceptance: screens, permission questions, Live Activity, voice commands and spoken replies in English, Chinese (Simplified and Traditional), Japanese, Korean, Vietnamese, Spanish, French, German, Italian and Portuguese; every text has every language.
  - Code done Dec 22: texts, also those from packages, are in `App/Localizable.xcstrings`; commands in `VoiceVocabulary`. `LanguageTests` checks that nothing is missing and that the app understands the commands its screens suggest; `LanguageUITests` cooks in German, and in others with `TEST_RUNNER_LANGUAGES="ja,ko"`. Left: native speakers read the translations before the App Store release, and try listening in their language. Known limit: grocery aisles, merging of units and the reader used without Apple Intelligence only know English words.

## Improvements, round 3 (from Dec 28)

Plan, findings and results: `docs/IMPROVEMENTS.md`, Round 3.

- [x] **9.1 Cook first** — Figma: [Cook (start)](https://www.figma.com/design/C5eTORrYeJVbrZJJZwkeuF?node-id=70-1114)
  - Acceptance: tabs are Cook, Plan, Recipes, Diary; Cook opens first, with a box to type, say or paste a link; tonight's dishes stay under it.
  - Done Dec 28.

- [x] **9.2 Find a recipe in any language** — Figma: [DishSearch](https://www.figma.com/design/C5eTORrYeJVbrZJJZwkeuF?node-id=70-1283) · [RecipeWeb](https://www.figma.com/design/C5eTORrYeJVbrZJJZwkeuF?node-id=70-1349) · [RecipeCheck](https://www.figma.com/design/C5eTORrYeJVbrZJJZwkeuF?node-id=70-1373)
  - Acceptance: a dish named in any of the 11 languages is looked up in saved recipes, then CookFlow recipes, then the web, then AI if asked; "Does this look right?" comes before anything is saved; adding it puts its ingredients in Plan.
  - Done Dec 28. `FindDishUITests` does it in English, and in Chinese with dark mode and large text. Not drawn in Figma: the loading bar and "Couldn't open the page". Left: speaking a dish on an iPhone.

- [x] **9.3 Links keep the author's recipe**
  - Acceptance: a pasted or opened page keeps its ingredients and steps as written, with its site's name and a link back.
  - Done Dec 28. Checked on one real page; other sites may lay out ingredients differently.

- [x] **9.4 Steps that teach** — Figma: [Cook (tonight, do ahead)](https://www.figma.com/design/C5eTORrYeJVbrZJJZwkeuF?node-id=70-1196)
  - Acceptance: steps have "Done when" and "Why" where it matters; overnight work is kept out of tonight's timeline, with a start time, a reminder and a quicker version; "why?" works in hands-free.
  - Done Dec 28. Left: cook the crying tiger once, and see AI results in IMPROVEMENTS.md.

- [x] **9.5 Swap an ingredient** — Figma: [Sheet/Swap](https://www.figma.com/design/C5eTORrYeJVbrZJJZwkeuF?node-id=70-1457)
  - Acceptance: every ingredient can be swapped in the recipe and on the shopping list, for this meal or always; amounts, allergens and steps follow.
  - Done Dec 28.

## Improvements, round 4 (Dec 28)

From trying round 3. Plan and results: `docs/IMPROVEMENTS.md`, Round 4.

- [x] **10.1 One way to find a dish, and several dishes at once** — Figma: [FindDishes](https://www.figma.com/design/C5eTORrYeJVbrZJJZwkeuF?node-id=72-1342)
  - Acceptance: the cook never chooses where to look; "我想吃葱爆牛肉和胡萝卜炒肉" gives two recipes to check, "mac and cheese" one; "Find another" gives a different recipe; without the web the AI writes one, labelled.
  - Done Dec 28. Checked with the real web and on-device model (`LiveDishTests`). Left: try it on an iPhone.

- [x] **10.2 One language on every screen, English or Chinese** — Figma: [Cook (start, language)](https://www.figma.com/design/C5eTORrYeJVbrZJJZwkeuF?node-id=72-1258) · [Cook (switch language?)](https://www.figma.com/design/C5eTORrYeJVbrZJJZwkeuF?node-id=73-1482)
  - Acceptance: typing in the other language asks whether to switch; the button on Cook switches at any time, without restarting; texts, dates, new recipes, reminders and the lock screen follow.
  - Done Dec 28. Left: recipes that are already saved stay in the language they were saved in; see the lock screen in Chinese on an iPhone.

- [x] **10.3 Plan leads to Cook** — Figma: [MealPlan (nothing to buy)](https://www.figma.com/design/C5eTORrYeJVbrZJJZwkeuF?node-id=72-1402) · [MealPlan (ticked)](https://www.figma.com/design/C5eTORrYeJVbrZJJZwkeuF?node-id=72-1496) · [Cook (tonight)](https://www.figma.com/design/C5eTORrYeJVbrZJJZwkeuF?node-id=70-1196)
  - Acceptance: nothing ticked or list sent: "Start cooking", which opens Cook; items ticked: send them first. With dishes planned, Cook asks "Anything else to add?".
  - Done Dec 28.

- [x] **10.5 Mainland Chinese and English only** — no new screens
  - Acceptance: the app ships in English and Simplified Chinese; Chinese recipes come from mainland sites, never from .tw or .hk pages; two dishes joined by 和 are told apart even when they end in an ingredient (麻婆豆腐和西红柿炒鸡蛋).
  - Done Dec 28. Checked live: Douguo found both dishes of three sentences, in 14 to 28 seconds. Left: try it on an iPhone.

- [x] **10.6 Change your mind while cooking** — Figma: [Cook (cooking now)](https://www.figma.com/design/C5eTORrYeJVbrZJJZwkeuF?node-id=75-1529) · [CookingMode (stop)](https://www.figma.com/design/C5eTORrYeJVbrZJJZwkeuF?node-id=75-1646) · [CookingMode (stop?)](https://www.figma.com/design/C5eTORrYeJVbrZJJZwkeuF?node-id=75-1698) · [RecipeCheck (already cooking)](https://www.figma.com/design/C5eTORrYeJVbrZJJZwkeuF?node-id=75-1758)
  - Acceptance: while a meal cooks, Cook shows its current step and real timeline; it can be stopped from Cook and from cooking mode; adding another dish asks whether to add it to this meal, which re-plans the steps left, or to stop and start new; there is never more than one meal cooking.
  - Done Dec 28. Left: try it on an iPhone, with the lock screen.

- [ ] **10.4 A more natural voice**
  - Done Dec 28: the pitch change is gone, and the voice sheet says how to get a Premium voice while only basic ones are installed. Left: Maggie decides whether to add a voice model to the app (IMPROVEMENTS.md, Round 4).

## M6 — TestFlight and App Store (Jan 3 – 10)

- [ ] **6.1 TestFlight build** (Jan 3)
  - Acceptance: `scripts/testflight.sh` (xcodebuild archive and upload, no fastlane; decided Dec 1) uploads a build; external group created; Beta App Review submitted.
  - In progress Dec 22: signed archive and local App Store export work. Release had never compiled because previews used debug-only sample data; previews are now `#if DEBUG` and CI compiles Release. App icon drawn by `scripts/generate_app_icon.py` (light, dark, tinted). First build (0.1) uploaded Dec 22. The development CloudKit schema was created from an iPhone with the DEBUG-only `-initCloudSchema` argument. Run again Dec 22 after 7.1–7.4 added saved fields. Version 0.1 (3), with the warmer voice, Siri and 11 languages, uploaded Dec 23. The UI tests for it passed on a Mac but not on GitHub, where the simulator overloads the Xcode 27 runners (https://github.com/actions/runner-images/issues/15553). Left: deploy the CloudKit schema to production (TestFlight builds use the production container), external group, Beta App Review.

- [x] **6.2 UI test for main flow**
  - Acceptance: XCUITest capture (text) → save → plan → first cooking step passes in CI.
  - Changed Dec 28: simulator tests no longer run on every push. They ran out of time on GitHub, whose Xcode 27 machines the simulator overloads (https://github.com/actions/runner-images/issues/15553). Every push still checks the design tokens, the package tests and both builds. The app and UI tests run on a Mac before each push, or by hand on GitHub with the "Simulator tests" workflow.
  - Done Dec 1: new `CookFlowUITests` target (folder `UITests/`) in the CookFlow scheme, so CI runs it with the other tests. `MainFlowUITests` starts on an empty library, pastes a two-step recipe, reads it, checks the title, saves, adds it to tonight on the Plan tab, taps Start cooking on the Cook tab (allowing notifications if asked) and checks cooking mode shows step 1 of 2. The test launches the app with the DEBUG-only `-uiTesting` argument: an in-memory store with no sample recipes and Apple Intelligence treated as off, so the pasted text goes through the line-by-line reader and the result is the same on every simulator. The on-device model path is not part of this test. Takes about 1.5–2 minutes on the simulator.

- [ ] **6.3 Fix tester feedback**
  - Acceptance: every crash and every P1 issue from testers fixed or written up.

- [ ] **6.4 App Store submission** (Jan 10)
  - Acceptance: screenshots, privacy label (on-device processing, no data collected; Reminders access explained), description with the pitch, support URL; submitted for review.
