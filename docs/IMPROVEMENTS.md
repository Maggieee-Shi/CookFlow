# CookFlow improvements: round 1

From trying the app on a phone, Dec 22. Status: agreed Dec 22 (both Siri and in-app listening; the start reminder goes to Apple Reminders; the new saved fields are approved).
Each part is one task: Figma frame first, then tests, code, and a check in the simulator.

## What changes

| Tab | Today | After |
|---|---|---|
| Plan | One merged list. Ticking an item means "I have it", and nothing says so. | Tick what you need to buy. See the list in total or by dish. Send only ticked items. |
| Cook | "Serve at" is a small card. Choosing "start now" is a switch inside a sheet. | Two clear choices: ASAP, or Eat at a time. CookFlow works back to the start time and can remind you. |
| Cooking mode | Every step needs a tap. Timers can't be changed. | Hands-free mode reads steps aloud and takes voice commands. Every timer can be changed or ended. |

## 7.1 Shopping list: tick what you need

- Heading: "Tick what you need to buy", with Select all / Clear.
- Nothing is ticked at first. Ticked means buy; unticked means you have it.
- Starred "always have" staples sit in their own group. Select all leaves them out.
- Switch at the top: **Total** (by aisle, amounts merged) and **By dish** (each dish's own amounts, also by aisle).
- Ticks are shared: garlic ticked under one dish is ticked everywhere. The By dish row says when other dishes use it too.
- Button: "Send 6 items to Reminders", off until something is ticked. After sending: "Sent. Next: choose when to eat", which opens the Cook tab.
- "Cooking now · 3 dishes" leaves this tab, which is only about shopping.

Code: `ShoppingList` gets a per-dish view and a selection. `CookSession` gets `itemsToBuy: [String]` (new saved field). The pantry keeps only the staples; the three-day "at home" memory is no longer used by this screen.

## 7.2 When to eat

- Cook tab opens with two large choices: **ASAP** ("ready about 7:13") and **Eat at…** with a time picker on the screen.
- Eat at shows the answer straight away: "Start at 5:47 to eat at 7:00".
- Too soon: say the earliest possible time and offer it. A time already past today means tomorrow, and the screen says so.

Code: the scheduler already works backwards from a serve time, so it does not change.

## 7.3 Reminder to start cooking

- "Remind me to start" appears once an eating time is chosen.
- Adds "Start cooking: pork belly, rice, bok choy" to the CookFlow list in Apple Reminders, with an alert at the start time.
- Changing the time or the dishes moves the reminder. Starting or cancelling the meal removes it.
- Reminders access refused: use a CookFlow notification instead.

Code: `ReminderDraft` gets an optional due date, `ReminderStore` gets update and remove, and `CookSession` gets `startReminderID: String?`.

## 7.4 Change or end any timer

- Tap a running card (burner, rice cooker) or the main timer: −5, −1, +1, +5 min, and **End now**.
- The rest of the meal re-plans at once, with the new serve time shown.
- Ending early asks for no confirmation but offers Undo for a few seconds.
- Alerts and the Live Activity follow the new time.

Code: background steps already store their finish time, so that is what moves. The step in front of the cook needs `StepProgress.adjustedMinutes` (new saved field).

## 7.5 Hands-free mode

A switch in cooking mode, remembered for next time. While it is on:
- CookFlow reads each new step aloud, and says when a background timer ends.
- "What's next" reads the next step and **does not** move on. "I'm done" finishes the step and moves on.
- Also: "repeat", "how long left", "add five minutes", "pause", "resume", "stop listening".
- The screen shows a listening sign, and the last command heard. Anything else it hears changes nothing, and CookFlow stays quiet, so kitchen talk doesn't set it off.

Two ways to speak, both on the same commands:
- **Siri**: "Hey Siri, I'm done in CookFlow". Siri phrases for an app have to include the app's name, so "Hey Siri, I'm done" alone cannot be promised. Works when the phone is locked.
- **CookFlow listening**: "I'm done", with no wake words. Uses the microphone and Apple's on-device speech recognition, only in cooking mode with hands-free on. No audio is saved or sent.

Code: one `CookingCommand` type and one handler, used by buttons, Siri and the listener. `StepSpeaking` and `VoiceListening` are protocols with fakes for tests. Today's Siri "next step" phrase finishes the step, so it splits into "what's next" (reads) and "done" (moves on).

Main risk: kitchen noise, and CookFlow hearing its own voice. It stops listening while it speaks, and this needs testing on a real iPhone.

## Order

1. 7.1 Shopping list
2. 7.2 When to eat
3. 7.3 Reminder to start
4. 7.4 Timers
5. 7.5 Hands-free: Siri first, then CookFlow listening
6. New TestFlight build, then a real cook with it

7.4 comes before 7.5 because "add five minutes" needs it.

**iCloud:** 7.1, 7.3 and 7.4 add saved fields. Deploy the iCloud schema to production after they are done, because deployed fields can't be removed or renamed.

# Round 2 (from Dec 22)

From trying hands-free on an iPhone: the voice sounds flat, "Hey Siri" never reached CookFlow, and the app only speaks English.

## 8.1 Siri

What was found: asked in the simulator, Siri searched the web for "What's next in CookFlow", and no phrase reached the app, although the phrases were installed. The app doesn't need to be in the App Store, and nothing found says it needs the Siri capability (that is for SiriKit).

- Phrases that are plain commands come first: "Finish this step in CookFlow", "Read the next step in CookFlow". Question-shaped phrases go to web search, and "Tell CookFlow …" is taken as a text message (Siri answered "you haven't set up iMessage"), so no language uses it.
- The app's name in every language's `InfoPlist` strings. Without it, Apple's shortcuts button left the name out in German, Japanese and Chinese, and Siri phrases need the name.
- "Cook Flow", two words, as another name for the app.
- Phrases in an `AppShortcuts` string catalog, which Apple advises and other languages need.
- A link from the voice sheet to CookFlow's shortcuts, where Siri can be switched on for the app.

Confirmed on an iPhone on Dec 22: "Hey Siri, finish this step in CookFlow" works. Still to try: the other phrases, the locked phone, and other languages.

## 8.2 A warmer voice

- Friendlier wording, short sentences, a pause between the dish and the step.
- The best voice installed on the phone, not the basic one. A "Voice" sheet lets the cook hear and pick one, and says how to download better ones. Siri's own voice is not available to apps.

## 8.3 Languages

Chosen from what Apple supports on the device for all three jobs: listening, speaking and writing recipes.

| Region | Languages |
| --- | --- |
| Asia | Chinese (Simplified), Chinese (Traditional), Japanese, Korean, Vietnamese |
| Europe | Spanish, French, German, Italian, Portuguese |
| North America | English, plus Mexican Spanish and Canadian French voices |

Hindi, Thai and Indonesian are left out for now: Apple's on-device model can't write recipes in them.

- The app follows the iPhone's language, or the one set for CookFlow in Settings. No picker of its own.
- Voice commands, spoken replies, Siri phrases, screens and new recipes use that language.
- A recipe keeps the language it was written in, and each sentence is read by a voice for its own language.
- Translations are written by Claude; a native speaker should read them before the App Store release.

# Round 3 (from Dec 28): start with "What do you want to cook?"

Status: agreed Dec 28, including the tab order, the search page inside the app, the starter recipes and the new saved fields. Built Dec 28; results are at the end of this round.

## What was found

- The on-device model is told to "write each step as one short sentence", in the instructions and again in the step's own description. That is why steps are thin.
- Pasted links go through the same rewrite, so a detailed recipe loses its detail on the way in.
- A step can last 10 hours at most in the editor, and 8 from the model. An overnight step would sit in tonight's timeline and push dinner to tomorrow.
- Library search only matches the words a recipe was saved with, so 鸡肉炒饭 does not find "Chicken fried rice".

## The app after this round

Tabs: **Cook, Plan, Recipes, Diary**. The app opens on Cook, except when a meal is already being cooked.

| Tab | Job |
|---|---|
| Cook | "What do you want to cook today?" box, then tonight's dishes, when to eat, Start cooking |
| Plan | What to buy for the chosen dishes |
| Recipes | Every saved recipe |
| Diary | Past meals |

## 9.1 Cook first

- New tab order. Large box at the top of Cook: type, tap the microphone, or paste a link.
- Tonight's dishes, When to eat and Start cooking stay on the tab, under the box.

## 9.2 Find a recipe, in any of the 11 languages

Looks in this order, and stops at the first that has the dish:

1. **My recipes.**
2. **CookFlow recipes**: a starter set that ships in the app, about 20 dishes to begin with, in all 11 languages. Works offline.
3. **The web**: a search page opens inside the app for the dish, in the cook's language. They open a page they like and tap "Use this recipe".
4. **AI draft**: only if they ask for it. Labelled "AI draft, not from a tested recipe".

- Each recipe keeps other names for search, so Chinese finds a recipe saved in English and the other way round.
- "Does this look right?" shows the source, ingredients and steps, with Add to tonight, Edit, and Find another. Nothing is saved before that.
- Adding a dish saves it to Recipes and puts its ingredients in Plan.

The app cannot show a ready-made list of web results: that needs a paid search service with a secret key, and so a server. Recipe services were also looked at; the ones whose terms were found mostly forbid storing recipes.

## 9.3 Links keep the author's recipe

- The author's ingredients and steps are kept as written. The model only adds what the timeline needs: minutes, hands-on time, equipment, order.
- Recipe pages are read from the page the cook has open, so sites that refuse automatic downloads can still work.
- The recipe shows its site and a link back. The copy stays in the cook's own library; sharing sends the card and the link, not the author's steps.
- Videos and posts with no written recipe: say so, and offer to paste the caption.

## 9.4 Steps that teach

Every step has: what to do, with amounts and heat; **Done when** (what to see, hear or measure); and, where it matters, **Why** (the mistake it prevents).

- AI drafts are written in two passes: ingredients and method first, then a check for missing work such as drying, salting, marinating, preheating, resting and slicing. The check adds or flags; it does not remove what the menu or the cook's note said.
- **Do ahead** steps (overnight salting, soaking, marinating) are kept out of tonight's timeline. Choosing a time to eat says when they must start, offers a reminder, and offers the quicker version if the recipe has one.
- Cooking mode reads the step; "why?" reads the reason.

Crying tiger, as the first test:

1. Night before: pat dry, salt, leave uncovered in the fridge. Why: a wet surface steams and will not brown. Quicker version: salt 45 minutes ahead, then pat dry.
2. Marinate briefly (30 to 60 minutes) in garlic, pepper, palm sugar, seasoning sauce and oyster sauce.
3. Wipe off the marinade and pat dry again. Why: wet marinade steams, and its sugar burns.
4. Very hot pan or grill, about 3 minutes a side depending on thickness.
5. Rest 5 minutes, then slice thinly against the grain.
6. Dipping sauce: fish sauce, lime or tamarind, sugar, chilli, toasted rice powder.

Steps 2, 4 and 5 follow a published recipe. The overnight drying comes from Maggie and general steak technique, not from the crying tiger recipe that was read, so it needs a real cook.

## 9.5 Swap an ingredient

- **Swap** on every ingredient, in the recipe and on the shopping list.
- Shows two or three choices with the amount and what changes in taste, plus "type your own" and "leave it out" where that works.
- Checked swaps ship in the app for common ingredients. For anything else the model suggests, labelled as AI.
- For this meal only, unless the cook chooses "Always for this recipe".
- Ingredients, shopping list and allergens change. Steps that use it say "Use lime and brown sugar instead of tamarind".

| Missing | Use instead | What changes |
|---|---|---|
| 1 tbsp tamarind paste | ½ tbsp lime juice + ½ tbsp brown sugar | Sharper, less fruity |
| 1 tbsp oyster sauce | ½ tbsp hoisin + ½ tbsp soy sauce | Sweeter |
| 1 tbsp oyster sauce | 1 tbsp soy sauce + ¼ tbsp sugar | Thinner and saltier; start with less |

## New saved fields

| Model | Fields |
|---|---|
| `Recipe` | `sourceURL`, `sourceName`, `searchNames` |
| `Step` | `doneWhen`, `why`, `isAhead`, `quickText`, `quickMinutes` |
| `Ingredient` | `swaps` (choices), `replacement` ("Always for this recipe") |
| `CookSession` | `swaps` (this meal only), `aheadChoices` |

All are additions, so they work whether or not the iCloud setup was already deployed. Deploy after this round is built.

## Order

1. 9.4 Steps that teach, tested on crying tiger and nine other dishes
2. 9.3 Links
3. 9.1 Cook first, and 9.2 finding a recipe
4. 9.5 Swaps
5. Starter recipes, then translations, then a new TestFlight build

Each part: Figma frame, tests, code, check in the simulator.

## If the on-device model is not good enough

Apple offers a larger model on its own servers: four to eight times the reading space, no fee for apps under 2 million first downloads. It needs Apple's approval, has a daily limit per person, and sends the recipe text to Apple. That changes "on-device only", so it is Maggie's decision, after seeing the ten test dishes.

## What was built, and how good it is

- **Starter recipes** are in `App/Starters/` as text files, one set of steps per language. They were written from general cooking knowledge and have not been cooked or read by native speakers.
- **Links:** checked on a real page (a chicken tikka masala), from the search page and pasted. The first try showed amounts like "Lbs. (700 grams) chicken" and put an 8-hour marinade in tonight's time; the line-by-line reader now handles spelled-out units, ranges, brackets and chilling. It still knows English best.
- **AI drafts, ten dishes tried on the on-device model:** steps are fuller, but real mistakes remain. In the last three: couscous that was never cooked, a sauce liquid missing from the ingredients, and a Korean beef bowl treated as a steak to dry overnight. So AI is offered last, only when asked for, and is labelled "Written by AI, not tested". Whether to use Apple's larger model is still Maggie's decision.
- `RecipeGenerating` gained `recipe(from: SourceRecipe)` and `swap(for:in:)`.
- A recipe that lists several ways to cook the same thing (grill, or skillet, or air fryer) keeps them all as steps, so its time comes out too long. The cook has to delete the ones they don't use.

# Round 4 (Dec 28): one way to find a dish, one language

## 10.1 Finding a dish

No "Search the web" or "Write one with AI" to choose from. For each dish, in this order, the first that fits:

1. A saved recipe, or one of CookFlow's, that is surely the same dish and in the app's language.
2. A real recipe from the web. The app searches out of sight, reads the first pages with a whole recipe whose title names the dish, and the on-device AI sorts it. The author's words, name and link stay.
3. The AI writes one, labelled "Written by AI, not tested".

- The on-device AI can't search the web by itself, so the app does it. It reads DuckDuckGo's results page, which has no official interface for this and could change; then step 3 takes over.
- Chinese recipes come from mainland China (decided Dec 28). The app asks Douguo (豆果美食) first, through the site's own search and its mobile pages, which its robots.txt allows; then DuckDuckGo, leaving out .tw and .hk sites and pages in Traditional characters. Xiachufang, Meishi China and Xiangha turn apps away or have no readable recipe, so they are left alone.
- Douguo's recipes are written by home cooks: some are loose about amounts, and recipes built on a ready-made packet are skipped.
- Chinese amounts and step times are read from the text itself. The small model dropped ingredients and gave every step 10 minutes.
- Commas, "还有" and "also" always separate dishes. "和" and "and" do only when both sides are dishes; checked with every pair of 48 common mainland dishes. "It's one dish" undoes a wrong split.

## 10.2 Language

English and mainland Chinese only. The screen texts for the other nine languages were removed (they are in git history); starter recipes and voice words for them stay in the project, unused. The app starts in Chinese on any Chinese iPhone, Traditional too, and in English otherwise. Traditional characters typed or spoken are read as Simplified. A saved recipe is not translated when the language changes.

## 10.3 Flow

Cook (ask) → check each dish → Plan (tick what to buy, send) → Start cooking → Cook (when to eat, cook).

## 10.4 Voice

| Option | Sounds | Cost |
|---|---|---|
| Apple's Premium voices (now) | Good | Free; the cook downloads one in Settings, apps can't do it for them |
| A voice model inside the app, such as Kokoro | Very good in English, Chinese not tried | A third-party package and 80 to 170 MB |
| A cloud voice | Best | A server, a fee per use, and internet in the kitchen |

Siri's voices are not available to apps. The last two change fixed decisions, so they are Maggie's to make.

## 10.6 Changing a meal that is cooking

Before, a dish added while cooking silently went into a second plan. The first meal kept its timers and could come back later, and nothing could stop it.

- **Add to this meal:** steps that are done or running stay as they are; the rest is planned again with the new dish. Dinner's time moves if it has to, and that doesn't count as "behind". Two dishes asked for together need one answer.
- **Stop it and start new:** the timers and the lock screen end, and the new dish goes to Plan.
- **Stop cooking:** on Cook and at the end of cooking mode, asked once more first. A stopped meal isn't in the diary; its recipes stay saved.
- A dish that needs hours of work ahead joins in its quick version. Without one, the question says to add it only if that work is done.
- Four dishes is still the most for one meal, so a fifth can only start a new one.
