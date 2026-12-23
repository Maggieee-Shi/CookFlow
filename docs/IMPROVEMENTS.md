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
