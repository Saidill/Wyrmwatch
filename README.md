# Wyrmwatch

**Guarding your focus, your music, and your AI agents, right from the notch.**

Wyrmwatch is a macOS notch app: a Pomodoro and a timer with task names, what's playing (Apple Music, Spotify, YouTube Music), and your Claude Code sessions and usage limits, all in the camera notch.

| | |
|---|---|
| ![Home](docs/screenshots/home.png) | ![Focus](docs/screenshots/focus.png) |
| ![Timer running](docs/screenshots/timer.png) | ![Music](docs/screenshots/music.png) |
| ![Claude](docs/screenshots/claude.png) | ![Live notch and pops](docs/screenshots/live.png) |

## In the notch

Hover the notch (or click it) to open it. The header is split by the camera: the dragon and four small tabs on the left (Home, Focus, Music, Claude), the time on the right, and nothing in between, where the camera sits. The notch grows to fit each tab. Right-click the notch for **About**, **Settings** and **Quit**.

Every page is laid out like a chronograph: one dial right under the camera, a column either side of it.

- **Home**: three dials in a row, and one main action each.
  - **Claude**, on the left: your session limit on the scale, the week on the thin arc inside it, and the time until the reset; beside it whether Claude is working or waiting for you, and what it is doing right now ("Editing HomePage.swift").
  - **Focus**, in the middle: the time left with pause and stop. When no timer runs, the length you have set with a button to start it, and one for another usual length.
  - **Music**, on the right: the cover with the song's progress around it, title, artist, and previous / play-pause / next. Nothing playing? The last song, asleep, and a **Play** button.
- **Focus** has two modes:
  - **Pomodoro**, for long, repeated focus with breaks: presets 25/5, 50/10 and 90/15, or Custom (focus 1–180 min, break 1–60, long break and number of sessions your choice). It keeps time through sleep and restarts, starts each break by itself and plays a short alarm when a phase ends.
  - **Timer**, for one short task that isn't a focus session ("Meeting"): one run, no breaks. Any length to the second (type it or scroll over the numbers), presets 5/10/15/30 min, and +1 / +5 min while it runs. When it ends: a sound, a notification or a card with its name.
  - Both ask **"What are you working on?"**, with your last task names one click away. The name shows beside the dial (click it to rename), in the live notch and on the done card. **Today** lists every task with its minutes; the log stays on your Mac for 30 days.
- **Music**: a large cover (drag along the scale around it to move through the song), the song with its controls, and the library playlist being played (click a song to play it). Apple Music gets shuffle, repeat and the playlist; Spotify and YouTube Music (the desktop app, or a browser tab) show their song, cover and progress with play-pause, previous, next and seek. Other players and YouTube videos are left out. A browser doesn't say which site is playing, so a browser tab counts only when its media has an album name, which YouTube Music songs have and YouTube videos don't; YouTube Music items without an album don't show either.
- **Claude**: the session and week limits on one large dial, the running sessions on its left (click to jump to their terminal), and Recent (click to resume) or Usage (tokens) on its right.

When it's closed, the notch shows what matters in a slim "live" strip: the mascot while Claude works or waits, the cover and a visualizer while music plays, the time left with a small dial during a Pomodoro, taking turns with the task name (and with the music every 6 seconds). Short cards drop out of it when a Claude session finishes, a timer ends or the song changes.

On a screen without a notch (an external monitor), the app draws one: a small black pill at the top that opens the same way. Display modes are Auto, Notch, Menu bar and All screens. In Menu bar mode the app lives in a popover under a menu bar icon instead.

The look is called Calibre, and it comes from the name: *wyrm* and *watch*. The open notch is a watch dial cut from midnight-blue dragon hide, with the camera at its centre. Three things are its own:

- **The hide**: rows of keeled scales engraved like the guilloché of a watch dial, radiating from the camera and burnt to black at the edges. The light on it means something: your pointer is a lamp held over the scales, a wave runs out from the camera when the notch opens and when a session finishes, the hide breathes slowly while Claude works, and it turns by one scale, like a bezel, when you change tabs. It is worked out in code (no image files) and lit by Core Animation.
- **The dragon**: a midnight-blue dragon with ice-blue horns and glowing eyes stands left of the tabs and on the left of the live notch. It sleeps, stands watch, paces while Claude works, crouches when Claude needs you, and breathes blue fire when a session is done. While it watches it rears up now and then.
- **The dials**: whatever is measured (a limit, a timer, a song) is a chronograph's sub-dial sunk into the hide, its ticks lit like a comet's tail up to a white hand. The main numbers are set in SF Expanded, wide like the numerals on a dial.

When the notch isn't open, Claude's state shows as the **Ember Edge**: a thin blue line along the bottom with a glow drifting along it while Claude works, a slow white pulse while it waits for you, nothing when idle.

The accent is electric blue (#4F8CFF), for what is running; main actions are polished ice; coral (#FF7A66) appears only when a limit is nearly used up. Repeating animations run in Core Animation, so the app does no work per frame. Nothing animates unless it's on screen, and Reduce Motion (or Settings → System → Always reduce motion) turns all repeating animation off. The watches and apps it learned from are listed in [docs/DESIGN-REVIEW.md](docs/DESIGN-REVIEW.md), with the design critique.

## Claude in the background

- **A sound when Claude finishes**, plus a notification, so you can look away while it works.
- **Limit alerts**: a heads-up when your session or weekly limit passes 80% (adjustable), and a ping the moment your session limit resets.
- **Limit forecast**: where you're heading at your current pace ("At this pace, full at 15.40"), from the last 30 minutes.

## Requirements

- macOS 14 or later (built and tested on an M2 MacBook)
- [Claude Code](https://claude.com/claude-code), logged in with a Claude subscription
- Xcode Command Line Tools (`xcode-select --install`)
- [CMake](https://cmake.org), to build mediaremote-adapter (optional: without it the app only reads Apple Music)

## Install

```bash
git clone https://github.com/Saidill/Wyrmwatch.git
cd Wyrmwatch
./scripts/build-app.sh
cp -R Wyrmwatch.app /Applications/
open /Applications/Wyrmwatch.app
```

Then click the ring in the menu bar → ⚙ → turn on **Open at login**. From then on it starts by itself.

If you change the code later, run `./scripts/build-app.sh --install`. It rebuilds the app, replaces the copy in `/Applications` and relaunches it.

While you're working on it, run `./scripts/dev.sh` and leave it open: every time you save a file in `Sources/`, the app rebuilds and relaunches by itself, so you never have to quit and reopen it.

To check that everything still works after a change, run the self-test. It switches between the menu bar and the notch, opens every tab on the real and on a virtual notch, checks that no view overlaps another and that the notch follows each tab's height, runs the Pomodoro, Music and Info modules on made-up data, and saves a picture of every screen plus a report per part. The parts run at the same time, each in its own copy of the app with its own settings, so it takes about half a minute and never touches yours:

```bash
./scripts/build-app.sh && ./scripts/selftest.sh --out /tmp/wyrmwatch-test
```

`./scripts/measure-perf.sh` measures CPU and memory in every state of the notch the same way, in about a minute. Leave the mouse alone meanwhile: moving it costs the app some CPU (the results note how much it moved).

## How it works

Everything is read from files Claude Code already writes on your Mac, and from Music.app. Nothing is sent anywhere, apart from one request for your Claude plan limits.

| What | Where it comes from |
| --- | --- |
| Sessions and the finish sound | `~/.claude/sessions/*.json`. Each running session has a `status`, and a change from `busy` to anything else means Claude finished. Checked every second. |
| Token counts | `~/.claude/projects/**/*.jsonl` transcripts. Only new lines are read, every 2 seconds. |
| Plan limits and alerts | `GET https://api.anthropic.com/api/oauth/usage`, using the login token Claude Code keeps in your Keychain. Refreshed every minute and when you open the popover. When the token expires (after about 8 hours without Claude Code running), the app renews it and saves it back, so Claude Code stays logged in. |
| Recent sessions | The newest transcripts in `~/.claude/projects`. Only the last 64 KB of each file is read, for its title and folder. |
| Jump to session | Finds the app that owns the session's process. For Terminal and iTerm2 it selects the tab by its TTY using AppleScript; macOS asks once for permission. |
| Apple Music | Song changes and play/pause come from the system notification Music posts (`com.apple.Music.playerInfo`). The cover, position, playlist, favourite and controls use AppleScript, never while Music is closed; macOS asks once for permission. Radio and catalog songs outside your library have no readable playlist. |
| Other players | [mediaremote-adapter](https://github.com/ungive/mediaremote-adapter) runs inside `/usr/bin/perl` (since macOS 15.4 only Apple-signed processes may read what's playing) and streams changes as JSON lines. No permission needed, no polling. |
| Task log | Minutes per task per day, in the app's own settings on your Mac, kept for 30 days. |
| Next calendar event | EventKit, after you allow calendar access. Refused? It simply doesn't show. |

The plan-limits endpoint is **unofficial**: it's the same one Claude Code's `/usage` command uses, and Anthropic may change it. If it stops working, the app says so and everything else keeps working.

The Session and Week limits are shared, so they include your chats on claude.ai and in the Claude desktop app. Token counts cover Claude Code only, because chats aren't saved on your Mac.

## Project layout

```
Sources/Wyrmwatch/
  App/            entry point, display modes, menu bar icon, self-test, --diagnose, --perf, --render-icon
  Core/           NotchModule protocol, module registry, priority resolver, pop queue, layout probe
  Notch/          notch window and shape, virtual notch, open panel (header, tabs, Home page)
  Modules/
    Claude/       sessions, usage, plan limits, notifications, jump/resume
    Pomodoro/     timer, task log, Focus page, digits and session dots
    Music/        Music.app bridge, mediaremote-adapter client, artwork cache, Music page, playlist
    Info/         next calendar event
  Views/          design tokens and motion, the hide and its light (HideView), dials, the mascot (WyrmSlot, DragonSpriteView), Ember Edge, shared controls, popover, settings
Sources/Guilloche/      the scale pattern, worked out pixel by pixel (its own target, so debug builds optimise it too)
Vendor/
  mediaremote-adapter/  v0.7.7, BSD 3-Clause
assets/candidates/      earlier mascot candidates (icons) and their licences
Resources/Dragon/       the dragon's sprite sheets and dragon.json
scripts/
  build-app.sh    builds Wyrmwatch.app (with the dragon sprites, mediaremote-adapter and app icon); --install puts it in /Applications
  selftest.sh     every part of the self-test at once, each in its own copy of the app
  measure-perf.sh CPU and memory per notch state
  dev.sh          rebuild and relaunch on every save
```

## Development

```bash
swift build                 # compile
./scripts/build-app.sh      # build the .app bundle
```

No Xcode project is needed. It's a plain Swift package.

## The mascot

The dragon is ["Dragon - Fully Animated"](https://opengameart.org/content/dragon-fully-animated) by Cethiel (CC0): a rendered dragon with 60 fps animations. `scripts/make-dragon-atlas.py` turns the original frames into one sprite sheet per animation in `Resources/Dragon` (30 fps, 96 px high, about 1.1 MB in total), described by `dragon.json`. The script also recolours it (its scales on a ramp from midnight to electric blue, the belly, horns and claws ice, the amber eyes a glowing blue, and a moonlit edge along its back so it reads on pure black) and adds the flame, from ["Lots of game effects"](https://opengameart.org/node/52692) by Soluna Software (CC0), turned blue.

| State | When | Animation |
| --- | --- | --- |
| peek | nothing going on | Idle (loop); every 30 to 60 seconds Attack 2 once (rears up and strikes) |
| working | Claude is working | Walking (loop) |
| alert | Claude is waiting for you | Idle Battle (loop) |
| done | a session just finished | Attack 1 with the flame: draws back and breathes blue fire, once, then back to Idle |
| sleep | no input for 5 minutes | lies down (the end of Death), then breathes slowly |
| wake | leaving sleep | the lie-down played backwards |

`DragonSpriteView` shows a sheet on one `CALayer` and steps through the frames with a keyframe animation on `contentsRect`, so the render server does the work and nothing is redrawn per frame. States crossfade in 150 ms. Nothing plays while the notch is closed or Reduce Motion is on.

Why this dragon, and what it was compared with: [docs/MASCOT.md](docs/MASCOT.md).

## Credits

- Mascot: ["Dragon - Fully Animated"](https://opengameart.org/content/dragon-fully-animated) by [Cethiel](https://opengameart.org/users/cethiel), CC0, recoloured. No attribution is required; it is credited here and in the app's About panel (right-click the notch) anyway.
- The dragon's flame: ["Lots of game effects"](https://opengameart.org/node/52692) by [Soluna Software](https://opengameart.org/users/soluna-software), CC0.
- Now playing from other apps: [mediaremote-adapter](https://github.com/ungive/mediaremote-adapter) by Jonas van den Berg and contributors, BSD 3-Clause licence (see `Vendor/mediaremote-adapter/LICENSE`, also shipped in the app as `mediaremote-adapter-LICENSE`).
