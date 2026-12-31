# Design review

6 November 2026. Screenshots come from `--selftest`, on the real notch and on the virtual notch. The self-test feeds made-up Claude sessions (idle, working, waiting), a made-up song, and a running and a stopped timer, then saves each tab and state as a picture. Each round below checks those pictures against the rules in the PRD ("Maskot dan tema"):

- 5 text sizes (11, 13, 16, 28, 38), regular and semibold only;
- a 4 pt grid;
- grayscale for hierarchy, red only for signals;
- one main element per screen, left-aligned;
- no gradients, glow, emoji, colourful icons, heavy glass or shadows, decorative text or filler;
- a reason for every animation.

The bar is the polish of Perch/Alcove, Things 3 and Linear: their quality, not their look.

## Round 1

| # | Where | Problem | Rule | Fix |
|---|-------|---------|------|-----|
| 1 | Claude tab, Now | A session that is **waiting** for you showed a check mark and "Done · folder". | Correctness | Waiting sessions show "?" and "Waiting for you · 1:31". |
| 2 | Home, Claude card | "Claude · session" was cut off ("Claude · sess…") next to the status chip. | Hierarchy | The label is just "Claude"; the big number already says it's the session limit. |
| 3 | Home, Claude card (waiting) | The status line said "Waiting for you", repeating the "waiting" chip, and pushed the reset time off the card. | Filler | The line names the project instead ("thesis · resets in 3h 29m"). |
| 4 | Header, all tabs | The pill on the right ("Home", "Claude") repeated the tab that was already lit. | Filler | Removed; only the clock stays. |
| 5 | Claude tab, sections | "SESSIONS", "PLAN LIMITS": capitals with letter spacing, a decorative style no other label used. | Decorative text | `SectionTitle`: a plain 11 pt label. (Settings keeps `CardTitle`.) |
| 6 | Focus, Timer setup | The time card showed 25:00, the Pomodoro length, while the Timer was set to 1:30:00. | Correctness | Before it starts, the card shows the Timer's own length. |
| 7 | Everywhere | 18 different text sizes (9 to 15 pt, plus 46) and medium, light and bold weights. | Type scale | Only 11/13/16/28/38 and regular/semibold remain in the notch and the popover. |
| 8 | Everywhere | Gaps of 3, 5, 6, 7, 10 pt, buttons 26/30/34 pt high, cards 118 and 150 pt. | 4 pt grid | Moved to the nearest multiple of 4 (gaps 4/8, buttons 28/32, cards 120/152). |

## Round 2

| # | Where | Problem | Rule | Fix |
|---|-------|---------|------|-----|
| 9 | Menu bar popover | The title was a greeting by time of day ("Late night coding", "Good morning"). | Decorative text | The title is "Claude", and the line under it states what's running ("1 session working", "1 waiting for you"). |
| 10 | Limit bars | A sweeping highlight (shimmer) was still in the code, a second light effect next to the Ember Edge. It wasn't drawn any more. | One light effect | Removed. |
| 11 | Notification | "Back to full speed ✨". | No emoji | "You can use Claude at full speed again." |
| 12 | Sessions card | "All caught up". | Decorative text | "Nothing working". |
| 13 | Mascot | The head sprang back to straight on every first update, even with Reduce Motion on (the self-test caught a "look" animation). | Every animation has a reason | Without a pointer to follow, the head just sits still; no spring. |

## Round 3

Every tab on the real and the virtual notch, the live notch, the pops and the menu bar popover:

- Grayscale throughout. Red only on the Ember Edge, the working dot and usage of 90% or more.
- One main number per card: 38 pt on Home and Focus, 28 pt on the Claude tab.
- Left-aligned, with steady digits everywhere a number changes.
- The self-test reports no overlaps on any tab.

Left as they are, with the reason:

- **Presets stay visible while a timer runs.** Clicking one starts that preset over. That's one click to change plans, and hiding them would make the page jump. Needs a manual check.
- **The mascot in the header sits under the camera on a real notch.** It's visible on the virtual notch and on the left of the live notch, where it matters most.
- **The Claude tab has three equal number cards.** Session, the leftmost one, reads first because it's on the left. Making it bigger would break the even row the other tabs use.

## Round 4: the Hearth design (16 November 2026)

The complaint was that the app felt like a generic iOS widget: flat surfaces everywhere, no atmosphere. Three directions were drawn for Home and Focus (`docs/directions/README.md`); Hearth was chosen and applied to every tab, the live notch, the pops and the menu bar popover. Settings is not part of it and renders pixel for pixel as before (the self-test's six Settings pictures were compared).

Three decisions carry it:

1. **No boxes.** A block is content with a 1 pt rule down its left edge. The rule of a block that is running (Claude working, a timer going) is blue.
2. **Controls are outlines.** A control fills only when it is on: selected, hovered, or the block's main action.
3. **Numbers and titles are in the system serif** (New York, 16 pt and up); labels and body stay in SF.

Colour (since 24 Dec 2026, the Midnight design; this review was written for Hearth): black, navy glass tiles, text in cool white `#F2F5FB`, one electric blue `#4F8CFF` for what is running or selected, coral `#FF7A66` only for usage over 90%.

The dragon left the camera gap, where a real camera hid it. It stands on a ground line under the header, to the left of the tabs; the self-test checks it stays clear of the camera.

Pictures: `--selftest <folder> --only design` (fixed made-up data, Reduce Motion on).

| # | Where | Problem | Rule | Fix |
|---|-------|---------|------|-----|
| 14 | Header clock | Showed "01.8" at 01:08. Not clipped: the minute was formatted without two digits and the Indonesia region drops the zero. | Correctness | Two digits for both; checked: `01.8` → `01.08`. |
| 15 | Home, Music card, nothing playing | A label and one button in an empty card. | Filler | The last song (dimmed, "· last played") and Play music. Title and artist are kept between launches. |
| 16 | Home, Focus card, stopped | A label and two presets in an empty card. | Filler | The last task, today's total, and the presets. |
| 17 | Focus, Timer | The h:m:s field sat alone at the left under the presets. | Grid | One full-width row, "Custom length" with the field at its right. |
| 18 | Music, playlist | 3.7 rows showed: the top and bottom rows were cut in half, inside a filled box. | Grid | Five whole 24 pt rows with the playing song in the middle; a ruled block, no fill. |
| 19 | Claude, Sessions | A count badge repeated the "Sessions running" number right above it. | Filler | No badge in the notch (the popover, which has no such number, keeps it). |
| 20 | Popover, Usage | The token total was 34 pt ultralight: a sixth size and a third weight. | Type scale | 28 pt semibold. |
| 21 | Playlist rows | 11.5 and 12 pt text. | Type scale | 13 pt. |
| 22 | Popover, Now playing | A wash of the cover's colour behind the card, and a thin capsule for progress. | One accent; every bar is a scale bar | No wash; a scale bar. |
| 23 | Claude "finished" pop | A check mark on a tile. | The mascot says it | The dragon, in its "done" animation. |
| 24 | Pills drawn as outlines | Stray ticks at both ends (a continuous capsule, stroked). | Correctness | Plain capsules. |

Checked against the rules: 4 pt grid (the ground line and the dragon's feet sit 1 pt off it, on purpose, so the feet touch the line); five sizes, two weights, now in two families; one main element per block; no gradient, glow, shadow or emoji anywhere; no decorative text.

Left as they are, with the reason:

- **Many outlines on the Focus page.** About a dozen controls, and the Pomodoro | Timer switch is an outline inside an outline. Filling the selected ones keeps it from reading as a wireframe; fewer controls would mean changing the page's layout, which this round does not touch.
- **Low-contrast rules.** `#3A3340` on black is quiet by design. It was raised once from `#2E2833`; needs a look at low screen brightness.
- **The album cover is the one full-colour area.** It is the user's content, not decoration.
- **Settings looks like the old design**, also when shown inside the popover.
- **No fire.** The CC0 dragon has no fire animation; "done" is a strike.

Performance with the new design (`--perf`, display awake): closed 0.23%, live 0.26–0.78%, expanded 0.67–1.53%, 34–42 MB. All inside the targets (0.5 / 2 / 5%).

## Round 5: the Calibre design (31 December 2026)

The request: more references, as good as it can get, "not plain, unique, but not tacky". Midnight's navy tiles were neat, and could have been any dark dashboard. The way out was the app's own name: *wyrm* and *watch*. The open notch became a watch dial cut from dragon hide, with the camera at its centre.

What it learned from, and what was taken:

| Reference | Taken |
|-----------|-------|
| [Schwarz Etienne Roma Synergy by Kari Voutilainen](https://escapementmagazine.com/articles/schwarz-etienne-roma-synergy-by-kari-voutilainen-part-two/), [Zenith Calibre 135](https://www.fratellowatches.com/zenith-calibre-135-observatoire-limited-edition/), [Atelier Wen Perception](https://mvswatches.com/atelier-wen-guilloche-master-cheng/) | Scales as guilloché: rows radiating from a centre, each one a facet that catches the light. |
| [H. Moser & Cie. Funky Blue](https://monochrome-watches.com/h-moser-cie-endeavour-centre-seconds-concept-funky-blue/) | Fumé: blue in the middle, burnt to black at the edge, so the panel still melts into the notch. |
| [Grand Seiko SLGW007](https://timeandtidewatches.com/grand-seiko-slgw007-watch-review/) | A texture that stays quiet until light crosses it. |
| [Fauré Le Page "Écailles"](https://faurelepage.com/pages/savoir-faire) | Dragon scales as a house pattern, without drawing a dragon. |
| [Bugatti Tourbillon](https://newsroom.bugatti.com/press-releases/haute-horlogerie-to-the-bugatti-tourbillon) | Instruments treated as watchmaking: ticks, hands, sunken dials. |
| [Apple Cash card](https://www.cultofmac.com/news/apple-pay-cash-shows-apple-hasnt-lost-attention-detail) | A surface that answers your movement. Here the pointer is the lamp. |
| [(Not Boring)](https://developer.apple.com/news/?id=9ab1g4r3), [Apple Design Awards 2026](https://www.apple.com/newsroom/2026/06/apple-reveals-winners-of-the-2026-apple-design-awards/) | A small utility may have a strong character, as long as it still reads at a glance. |
| [Vibe Island](https://vibeisland.app/), [NotchNook](https://www.macstories.net/reviews/notchnook-and-mediamate-two-apps-to-add-a-dynamic-island-to-the-mac/) | What to stay away from: a plain black box with widgets in it. |

What keeps it from being tacky: **one** pattern (the hide, never on a button or a list), **one** light with a cause (the pointer, the notch opening, Claude working or finishing), **one** accent. At rest it is dark. Every main number sits in a black well, and text on the hide has a black halo.

| # | Where | Problem | Rule | Fix |
|---|-------|---------|------|-----|
| 25 | Pops | The hide was as bright as in the open notch: "Break 5:00" and the dragon were lost in it. | Text first | Dimmed to 42% there. Only the wave that opens it runs at full strength, and the dragon stands on a dark patch. |
| 26 | Live notch | The limit's dial drawn as twelve ticks looked like the system's loading spinner. | Correctness | A ring with a hand. |
| 27 | Home, popover | "25/5" was lit while the clock showed 30:00. | Correctness | The lit button starts the length on the dial; the other one a usual length. |
| 28 | Dragon | A dark smudge on black at 22 pt. Lifting each colour channel made it grey. | Legibility | Only its brightness is lifted, with a pale edge along its back. |
| 29 | Pointer's light | Dimmed ice is grey: it dirtied the blue scales. | One accent | Its own ramp, blue until the very glint. |
| 30 | Popover | A dark hole in the middle of the header, where the scales run together. | Finish | The centre of the pattern sits above the edge. |
| 31 | "Break over" pop | "Ready to foc…", cut off by its two buttons. | Correctness | "Break over", and under it "Next: focus 2/4". |
| 32 | Claude, Usage | "14.0M" broke over two lines, and its bars were grey. | Type scale | One line; blue bars, the current hour in ice. |
| 33 | App icon | A dial sunk in scales read as a volume knob. | One idea | The dial is the dragon's eye: its slit pupil stands at twelve inside the minute track. |
| 34 | Memory | 100 MB in the installed app, over the budget: the hide was there twice, as images and as Core Animation's copy of them. | Budget | Drawn once, into surfaces the window server shows directly. The copy (16 MB) is gone. |

Left as they are, with the reason:

- **Long names are cut** in the narrow columns and inside the timer's dial ("Revise chap…"). The full name is in the tooltip and on the Focus page.
- **Settings keeps its design**, in the same blues.
- **The hide is drawn at launch and kept** (about 15 MB). Drawing it on demand would save that and make the first opening wait for it.

Performance (`scripts/measure-perf.sh`), mouse at rest: closed 0.4–0.5% CPU and 53–70 MB; live 0.4–0.7% and 46–74 MB; open 0.7–1.4% and 60–93 MB; 2.5–3.8% while the pointer keeps moving over it. All within the PRD's budgets. A mouse in use elsewhere adds about 1% in every state, since the app watches for it to reach the notch. That is with made-up data; the installed app with real data, Claude working: 0.5–0.9% and 59 MB a minute after launch.

## Motion, and why each one exists

| Motion | Why |
|--------|-----|
| Notch opens and closes (`Motion.open` / `close`) | Shows where the panel comes from and goes back to. |
| Ember Edge: a glow moving along a blue edge / a slow white pulse | Claude working or waiting can be seen from the corner of the eye. |
| Hide: one wave of light from the camera | The notch has opened, or a session has just finished. |
| Hide: slow breathing (2.8 s, then a rest) | Claude is working, seen while the notch is open. |
| Hide: the pointer's light | Shows that the surface is live, and where you are on it. |
| Hide: turns by one scale | You changed tabs, and in which direction. |
| Dragon: stands, paces while Claude works, crouches while it waits, strikes once on done, lies down when idle | The same status, without text; the strike marks the one moment worth celebrating. |
| Dial: the hand sweeps up from zero (0.75 s), and glides when the value jumps | Reads as a measurement being taken, and shows which way it counts. |
| The columns come in 30 ms after the dial | Shows the reading order. |
| Digits roll (`numericText`) | A changing number stays readable while it changes. |
| Live notch takes turns (6 s) | More than one module to show in a small space. |
| Time and task name take turns (4 s), without a fade | The name fits only by taking the time's place. A fade here cost about 1% CPU (measured), so the swap is instant. |

Every repeating motion stops when the notch is closed (the self-test checks that no layer is animating), and none runs with Reduce Motion on.
