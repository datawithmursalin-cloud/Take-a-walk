# Take a Walk

<img src="Resources/AppIcon.png" alt="An orange walking figure on a navy background" width="144" />

**A native macOS menu bar app that reminds you to get up, take a walk, and return when you are ready.**

Take a Walk combines a desk timer, a walking break, a visible countdown, and an audible reminder. The default rhythm is **30 minutes at your desk followed by a 10-minute walk**, with adjustable durations and a minimal interface that follows your Mac's light or dark mode.

## Why we built it

It is easy to sit down to work, become absorbed in a task, and realize much later that you have barely moved. Even with good intentions, a busy day at the computer can pass without a clear reminder to stand up and step away.

We built Take a Walk to make regular walking breaks easier to remember while leaving you in control of when they happen. You may need a moment to finish something before getting up, and you may return later than planned. The app follows those choices: a reminder asks you to take a walk, the walking timer starts when you click **Start walk**, and the next desk session waits for **I'm back**.

The original use case involved working across two Macs. A desktop usually means being at a desk; a laptop can be used elsewhere. That is why the app asks for desk confirmation before counting a work session, and why each Mac keeps its own settings and timer.

The purpose is simple: **make a little space for movement during a day at the computer, with a reminder that is easy to notice and easy to control.**

### Design goals

- **A visible daily rhythm:** keep the countdown in the menu bar while you work.
- **Intentional breaks:** start the walking timer when you actually leave your chair.
- **A deliberate return:** wait for your confirmation before starting the next work session.
- **Noticeable reminders:** combine a popup with a repeating bell that can be silenced immediately.
- **Local operation:** keep preferences on your Mac and use the app without an account.
- **Simple setup:** build a small native app with Apple's tools and no third-party packages.

## Features at a glance

| Feature | What it does |
| --- | --- |
| Menu bar countdown | Shows remaining desk or walking time at the top of the screen. |
| Reminder popup | One message and one button. |
| Repeating bell | Rings for up to 60 seconds at the end of either timer. |
| Stop ringing | Silences the sound while leaving the session state alone. |
| Test | Lets you check audio directly from Settings. |
| Adjustable durations | Changes the desk, walk, and inactivity intervals. |
| Pause and resume | Pauses a desk countdown and preserves its remaining time. |
| Start a walk early | Begins a break before the desk timer finishes. |
| Inactivity detection | Marks a working session as away after the configured time without input. |
| Webcam desk detection | Optional. Starts your walk when you get up and your desk timer when you sit down. |
| Statistics | When you sat down, when you got up and how long you sat, for the last seven days. |
| Hourly check-ins | A separate feature with its own menu bar timer: a bell at every clock hour, and minutes until you confirm count as lost time. |
| Login startup | Can launch automatically when you log in to your Mac. |
| Independent devices | Keeps each Mac's timer and settings local to that device. |

## Run it

Requires macOS 13 or later and Apple's Command Line Tools with Swift 6 or later. Builds for Apple silicon and Intel Macs; build on each Mac to use its native architecture.

The current version has been built and inspected on an Apple silicon Mac. Intel and second-device behavior still need acceptance testing. Git is needed to clone and update the repository. You can check your toolchain with `swift --version`.

1. If needed, install the tools: `xcode-select --install`.
2. Open this folder in Terminal and run `./run.command`, or double-click `run.command` in Finder.
3. Look for the walking icon in the menu bar. Click **I'm back** (or press Enter) to start.

The first build can take a minute. The launcher installs the app at `~/Applications/Take a Walk.app` to keep it outside iCloud and give login startup a stable location. Later, open that app directly; rebuilding isn't necessary unless the source changed. Quit the running app before rebuilding it after a source update.

## Webcam desk detection (optional)

Turn on **Settings → Webcam** if you forget to click. It's off until you tick it, on each Mac separately, and macOS asks for camera permission the first time.

- **You get up after a reminder:** within about 30 seconds ringing stops and your walk starts.
- **You get up before a reminder:** within about 40 seconds the desk timer freezes and goes back to when you were last seen or last used the mouse or keyboard. Come back within 2 minutes and it carries on from there. After 2 minutes it becomes a walk, counted from when you left.
- **You sit down:** you're back at your desk with a fresh timer within about 40 seconds, sooner if you touch the mouse or keyboard, even if the walk was cut short.
- **You sit still:** you stay at your desk while the camera finds you there, even without touching the keyboard.
- **The camera can't see:** in the dark, with the lens covered or with the webcam unplugged, nothing switches by itself. The buttons always work.

It looks for a person, not for you in particular, so anyone in your chair counts. Someone small in the background doesn't. It uses a USB or built-in webcam and never an iPhone.

The camera is off most of the time, and so is its light. A look takes a second or two when you're there and a few seconds longer when the chair seems empty. It looks:

- every 30 seconds, or every 10 while a walk reminder is waiting for you;
- not at all while you type, because that already shows you're there;
- soon after you touch the mouse or keyboard, if the chair was empty.

Using the mouse doesn't count as sitting, because you can do that standing up. Pausing the desk timer, locking the screen, sleeping or quitting stops the looks altogether. See [Webcam security](#webcam-security).

## Statistics

Choose **Statistics…** from the menu. The top shows how long you sat, your longest sitting and how often you got up. Below it, the last seven days appear as timelines, orange where you were sitting; hover over a bar for its times, or click a day to see its list of when you sat down, when you got up and how long you were away.

With the webcam on, this comes from its looks, including while a walk timer is running, so times can be off by about half a minute. Without it, or when the camera can't see, a running desk timer counts as sitting, so it's only as accurate as your clicks and the inactivity setting. Gaps and visits shorter than a minute are ignored. Nothing is recorded while the timer is paused by hand or the Mac is locked or asleep.

The app keeps a year of start and end times on your Mac and nothing else. It also writes them to `sittings.csv`, which opens in Numbers or Excel. The sandbox only lets the app write inside its own folder, so link that folder into your copy of this project to have it at hand:

```bash
ln -s ~/"Library/Containers/local.takeawalk.app/Data/Library/Application Support/Take a Walk" statistics
```

Git ignores `statistics`, so your times are never committed.

## Hourly check-ins (separate feature)

Hourly check-ins are separate from the walk reminder. They have their own **timer icon** in the menu bar, their own menu, their own bell and their own saved session. They never change or pause the desk and walk timer.

Choose **Start Work Hours** from the timer icon. At every clock hour (6:00, 7:00…) a bell rings and the menu bar shows **Check in**. The time until you check in, from the menu or by clicking the floating timer, is subtracted from your worked time. Confirm at 6:07 and the 5–6 hour counts 53 minutes, with 7 lost. If the Mac sleeps through several hours, every minute since the first missed hour is lost. The menu shows worked and lost totals, and **End Work Hours** freezes them. **Ring Every Hour** turns the bell on or off, and sessions survive relaunching the app.

### Floating timer

While work hours run, a small circle floats above other apps, including full-screen ones. Its orange ring empties toward the next check-in. When one is due, the circle turns solid orange and counts the lost time; click it to check in. Drag it anywhere and it remembers the spot. To hide it, right-click it or untick **Floating Timer** in the timer menu.

## Your rhythm

- **Desk:** 30 minutes by default. A popup and repeating bell ask you to walk. Ringing stops after one minute or as soon as you acknowledge it.
- **Walk:** Click **Start walk** to begin a 10-minute countdown. The desk timer stays on hold.
- **Return:** When the walk ends, another popup and repeating bell appear, again for up to one minute. A fresh desk timer starts only after you click **I'm back**. You can also return early.
- **Away:** After 10 minutes without mouse or keyboard input, the app marks you away. When input resumes, confirm you're at your desk to start a fresh timer. Sleep and screen lock also end a working desk session.
- **Controls:** the menu bar menu shows only what applies right now. Its first item is **Start Walk Now** while you're at your desk, or **I'm Back on My Desk** when you're away or walking. **Stop Ringing**, **Pause** and **Resume** appear when they're useful, followed by **Statistics**, **Settings** and **Quit**. The icon is dimmed when no timer is running, including while your chair is empty. Hiding a popup doesn't quit the app or start a walk.

If you're in the middle of something when a walk reminder arrives, choose **Stop Ringing** from the menu to silence it and hide the popup. The app waits until you choose **Start Walk Now** from the menu; your walk countdown begins at that moment. Choose **I'm Back on My Desk** when you return to start a fresh desk timer.

Settings let you change the desk, walk, and inactivity durations, mute reminder sounds, use the webcam, and control login startup. Every change applies at once. A changed desk duration restarts a running desk timer; an ongoing walk keeps its original remaining time. After relaunch, the app waits for desk confirmation again.

| Setting | Default | Allowed values |
| --- | --- | --- |
| Desk | 30 minutes | 1–240 whole minutes |
| Walk | 10 minutes | 1–60 whole minutes |
| Away after | 10 minutes | 1–120 whole minutes |
| Sound | On | On or off |
| Webcam | Off | On or off |
| Open at login | Requested on first launch | Controlled by the app and macOS Login Items |

The popup's main button changes with the session: **I'm back**, **Walk now**, **Start walk**, or **Resume**. Closing or hiding a popup keeps the app running in the menu bar.

Use **Settings → Test** next to **Sound** to check the sound without waiting for a timer. The generated bell repeats through your Mac's current audio output at its current output volume. It does not change your system volume; if it is silent, check that the Mac is unmuted and the intended speakers or headphones are selected. Playback failures are shown in Settings.

Click **Stop ringing** in the popup or menu bar menu, or **Stop** in Settings, to silence it without starting a walk. Starting a walk, confirming your return, closing the popup, disabling sound, locking the screen, sleeping, or quitting also stops the sound. Ringing automatically ends after one minute even when you leave the popup unanswered.

Input inactivity is an estimate of desk presence. Reading or watching a video for a long time without touching the keyboard or mouse may count as being away. Adjust the inactivity threshold to fit your work, or turn on webcam desk detection. Input during a walking break does not automatically restart the desk timer; your return still requires **I'm back**.

## Open the installed app

After the first build, open Finder, press **Command–Shift–G**, enter the following path, and press Enter:

```text
~/Applications/Take a Walk.app
```

If it is already running, open it again to see the popup, or click the walking icon in the menu bar. Use **Quit Take a Walk** in that menu to exit completely.

## Login startup

The first normal launch requests startup at login using macOS Login Items. If macOS requires approval, Settings shows **Allow this in System Settings…** under **Open at login**; click it. You can turn startup off in the app or System Settings. Keep the built app at a stable location; moving or deleting it can interrupt login startup. If you change its location, open it there and re-enable startup in Settings.

Login startup is requested only on the first normal launch or when you explicitly enable it in Settings. The app respects later OS-level disabling. Login behavior needs an actual logout/login check on your Mac; unit tests cannot verify it.

## More than one Mac

Use the same source folder or pull the repository on each Mac, then run `./run.command` there. Each device has its own timer, settings, and login preference; sessions do not sync. On your laptop, hide the desk prompt or turn off login startup if you're using it away from your desk.

On a new Mac, clone and run:

```sh
git clone https://github.com/datawithmursalin-cloud/Take-a-walk.git
cd Take-a-walk
./run.command
```

For an existing checkout, quit the app, run `git pull --ff-only`, and run `./run.command` again to install the updated version.

## Privacy and local storage

The running app reads the system's elapsed time since the last input event to estimate inactivity. It does not record keystrokes, mouse positions, screenshots, or browsing activity. The webcam is used only if you turn it on.

There are no accounts, analytics, telemetry, or network requests in the app. Preferences are stored locally in the app's own sandbox container under `local.takeawalk.app`; settings from versions before 1.1.0 move there automatically. Statistics are start and end times of each sitting, kept for a year in the same place. Countdown sessions stay in memory; after relaunch, the app waits for desk confirmation again.

### Webcam security

This repository contains only source code. Publishing it, or someone else downloading it, gives nobody a connection to your Mac or your camera: a copy runs on its owner's Mac with its owner's camera.

- **Video stays in memory.** About once a second, one frame is checked by Apple's on-device Vision framework and dropped. Nothing is saved, shown or sent, there is no audio, and faces are not recognized.
- **The app can't go online.** It runs in the macOS sandbox without network permission, so macOS itself refuses any connection.
- **Other programs can't load code into it.** The hardened runtime blocks this, so they can't borrow its camera permission.
- **The build enforces this.** `scripts/build.sh` stops if either protection is missing, and `scripts/security-check.sh` tries to break in.

This covers Take a Walk only. No app can protect your webcam from other software that you allow to use it. Check **System Settings → Privacy & Security → Camera** now and then, and close the lens cover when you want certainty. Versions before 1.1.0 lack these protections, so don't give them camera access.

## Development and preview

```sh
./scripts/test.sh
./scripts/build.sh --preview
./scripts/security-check.sh
open "$HOME/Applications/Take a Walk Preview.app"
```

Preview phases: `desk`, `working`, `due`, `walking`, and `back`; pass `--args --phase desk` to the `open` command to choose a phase when launching. Preview doesn't use the webcam, register a login item, save settings, automatically play sounds, or run the automatic timer. You can explicitly use **Test** in Settings to check audio. Quit the preview before opening the normal app.

The timer state machine is in `Sources/WalkCore`; the generated bell and its playback lifecycle are in `Sources/ReminderAudio`; native AppKit windows and macOS integrations are in `Sources/TakeAWalk`. There are no third-party dependencies. The build is locally ad-hoc signed rather than notarized for distribution.

### Project structure

| Location | Purpose |
| --- | --- |
| `Sources/WalkCore/` | Desk/walk timer state machine, settings, the hourly check-in tracker (`WorkHours`), the sit/stand rules (`DeskPresence`), and the sitting history (`SittingLog`). |
| `Sources/ReminderAudio/` | Generated bell and its one-minute playback lifecycle. |
| `Sources/TakeAWalk/` | Native windows, menu bar controls, macOS integrations, webcam detection (`DeskCamera`), statistics (`StatisticsWindow`), and the separate work-hours feature (`WorkHoursController`, `HourRing`). |
| `Tests/WalkCoreTests/` | Deterministic checks for timer and audio behavior. |
| `Resources/` | App metadata, sandbox permissions, icon assets, and original logo reference. |
| `scripts/build.sh` | Builds, packages, locally signs, and installs the app. |
| `scripts/test.sh` | Runs the checks with Command Line Tools. |
| `scripts/security-check.sh` | Tries to load foreign code into the built app and looks for network connections. |
| `scripts/generate-icon.swift` | Regenerates the vector logo and macOS icon sizes. |

### Automated checks

Run `./scripts/test.sh` to execute the current **41 checks**. They cover webcam sit/stand rules, when the camera looks, freezing the timer, the sitting history, hourly check-ins (clock-hour scheduling, late and missed check-ins, stopping, persistence), explicit desk confirmation, timer deadlines, walk and return behavior, inactivity, pause/resume, sleep handling, settings changes, audio decoding, the 60-second ringing cutoff, early cancellation, player lifetime, and playback failures. The executable test harness works with Command Line Tools alone.

## App icon

The app uses the orange walking figure and navy background recreated as vector paths for sharp edges at every size. `Resources/AppIcon.icns` is bundled into the macOS app; `Resources/AppIcon.png` is a 1024-pixel export, and `Resources/Brand/Logo.svg` is the vector version. The original reference is preserved in `Resources/Brand/Reference.png`.

To regenerate the artwork and all standard macOS icon sizes, run:

```sh
swift -module-cache-path .build/module-cache scripts/generate-icon.swift
```

The generated iconset is placed in `.build`, which is already ignored. Regular builds copy the checked-in `.icns` file and do not need to regenerate the artwork.

## Troubleshooting

| Situation | What to check |
| --- | --- |
| No visible window | Click the walking icon in the menu bar, or open the app again to show the popup. |
| No sound | Use **Test** in Settings, check that the Mac is unmuted, and confirm the selected speakers or headphones. Check Settings for a playback error. |
| Timer is unexpectedly waiting | Confirm desk presence or **I'm back**; an away session needs confirmation. |
| Webcam detection does nothing | Open Settings: the line under **Webcam** says what the camera sees or what is blocking it. |
| macOS asks for the camera again | Expected after rebuilding, because the local signature changes with each build. |
| App does not start at login | Check its actual login status and macOS Login Items approval. |
| Source changes are not reflected | Quit the running app, pull the latest source, and rerun `./run.command`. |
| Reminders arrive every minute | Restore your preferred durations after a short test; normal defaults are 30 minutes at the desk and a 10-minute walk. |

## Current status and manual testing

This is an initial working version, distributed as source and locally ad-hoc signed when built. It is not a notarized downloadable release. Automated checks, release builds, code-signature verification, and native UI inspection have passed on the development Mac. Actual speaker audibility, logout/login behavior, full-screen presentation, and operation on a second Mac remain acceptance checks on the relevant device.

For a quick manual test:

1. Temporarily set both desk and walk durations to **1 minute**.
2. Use **Test** in Settings to check your selected audio output and **Stop** to silence it.
3. Confirm desk presence and wait for the desk timer to expire.
4. Check that the popup appears and the bell rings, then click **Start walk**.
5. Wait for the walking timer to expire and confirm that the next desk timer waits for **I'm back**.
6. Restore your usual durations afterward.
