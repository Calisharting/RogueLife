# Rogue Life

## 0.8.8
- On-screen announcements as timers run down, in the raid-warning style that fades by itself: when a poison or stone drops below your running-out time, again at 1 minute, when poison charges get low, and when it wears off. Once per crossing, resets when you reapply, works in combat. Switch off in Settings.

## 0.8.7
- Removed the make panel beside the Poisons window (it covered other profession buttons). Rogue Life still reads your recipes quietly when you open the window, so Top up buys the right reagents.

## 0.8.6
- Fix: a weapon button could stay red after you'd fixed it (it only rechecked when your bags changed). Both weapons are now rechecked every half-second, so the colour always matches what's on them.
- Weapon tooltips now say why a button is flagged, or "All good".

## 0.8.5
- Weapon buttons now get your attention: when a poison is missing they pop up and down and their border pulses red; when it's running out, the same in amber. Choose Pulse and pop, Pulse only, Pop only or Off in Settings.

## 0.8.4
- Rogues only: on any other class Rogue Life switches itself off at login (no bar, minimap button, reminders or event handling). /rl says it's for rogues.

## 0.8.3
- Getting started: opens on your first login and walks you through the things only you can do (choose your poisons, open your Poisons window once, place the weapon bar, and optionally bind keys and try the lockpicking service). Each step ticks itself off and has a button that does it. Reopen it any time with the Setup button or /rl setup.

## 0.8.2
- Top up panel at vendors: lists everything you're short of (Flash Powder, Blinding Powder, poison reagents and extra items) with prices, and one Top up button buys it all.
- Works with TSM and other replacement vendor windows: the panel follows the vendor itself, attaches beside Blizzard's window when it's visible, and otherwise floats wherever you drag it.
- /rl topup buys everything from a key or macro. Optional automatic top up when you open a vendor.

## 0.8.0
- One Rogue Life window with tabs: Poisons, Lockpicking, Supplies and Settings. New look: header, big numbers, filled tabs, card rows and detail panels, in rogue yellow.
- Make panel beside your Poisons window (Forever only allows crafting while it's open): one row per poison you know, what you have, what your stock level still needs, how many your reagents allow, and Make 1 / Make what I need buttons.
- Lockpicking tab: your skill in big numbers with a progress line; Train (search, All/Suggested filter, detail panel with Map and Track), Requests (duty, invites, boxes you're holding, recent jobs) and My bags (locked boxes and whether you can pick them).
- Lockpicking route now has 15 spots, including Lake Everstill, Windshear Mine, the Temple of Atal'Hakkar, the Bay of Storms and Blackrock Depths.
- Bundled Inter font (SIL Open Font License) for crisp text without outlines. Korean and Chinese clients use the game font.
- Weapon bar: calmer look. Poison icon instead of the weapon, small clean numbers, a soft red border pulse when a weapon has no poison, and no more "missing" text.
- Fix: a weapon with poison charges now always counts as poisoned, even if Forever's tooltip wording isn't recognised.

## 0.7.3
- Stone timer on each weapon icon (top-left corner), separate from the poison timer underneath. Turns amber when it's running out, and the weapon is flagged like a low poison.
- When a poison and a stone are both on, each one's time is read separately from the weapon's tooltip.

## 0.7.0
- The "apply next" key puts both poisons on first, then stones.
- "In your bags" overview on the Supplies tab: your set's poisons and stones, powders and extra items, with counts against your minimums. Red when you're short.
- "Running low" message in chat as soon as anything drops below your minimum, not just when you reach town.

## 0.6.0
- Lockpicking service: go on duty (/rl duty or the window) and Rogue Life watches chat for people asking for a rogue. It lists them, invites and greets them (optional), whispers thanks after a tip, and can leave the group after the job.
- Polite whisper reply when someone's box needs more skill than you have. Public chat is never answered.
- Remembers boxes people trade into your bags and reminds you to hand them back.
- Job history with tips.
- Rebuilt lockpicking window: requests, boxes you're holding, the route and recent jobs.
- Map pins on every lockpicking spot (uses TomTom if installed). /rl pin pins the best spot for your skill.
- Restock list beside any vendor: powders, extra items and poison reagents, with a Buy all button. Optional auto-buy for powders.
- Craft to stock: open your Poisons window once and Rogue Life learns your recipes, then offers a Craft button for what you're short of.

## 0.5.0
- New Rogue Life settings window in the same clean style, with tabs: Poisons, Supplies, Weapon bar, Lockpicking and Places. Open it with /rl or the minimap button.
- Poisons tab: pick each hand's poison and stone by clicking its icon. Shows how many you're carrying; greyed out if you have none.
- "missing" now sits under the icon so it no longer spills over the edges.

## 0.4.0
- Weapon icons now drain with a cooldown-style sweep as the poison runs down.
- A dry weapon shows "MISSING" with a soft red pulse.
- /rl unlock: gold move tab to drag the bar, scroll over it to resize, /rl lock when done. The Pick Lock button can be moved too.
- /rl preview (or "Test the look" in the options) shows every state for a few seconds.
- Bar can be stacked vertically.
- /rl lock now locks frames; the lockpicking window is /rl locks.

## 0.3.0
- New clean, crisp look in the style of Tukui: flat dark panels, pixel-perfect 1px borders, cropped icons. Uses Tukui's or ElvUI's own styling and font if you run them.
- Weapon bar: one icon per hand with time left and charges. Border turns amber when running low and red when there's no poison. Fades while everything's fine.
- Left-click a weapon to apply or refresh its poison. Right-click to choose any poison or stone from your bags.
- Warns if your slower weapon is in your off hand; /rl swap swaps them.
- Pick Lock button now opens boxes once they're picked, and shows how many are waiting.
- Restyled lockpicking window and minimap button.

## 0.2.0
- Minimap button: left-click for options, right-click for lockpicking, shift-click to switch poison set. Drag it around the minimap; hide it in the options or with /rl minimap.

## 0.1.0
- First version for WoW Forever.
- Poison, stone and powder stock reminders in towns and other safe areas.
- Weapon checks: warns when a weapon has no poison or it's running low.
- Poison sets with a one-click (or one-key) apply button.
- Lockpicking: Pick Lock button for the trade window and your own lockboxes, chat advert, job and tip tracking.
- Lockpicking levelling guide that follows your skill.
