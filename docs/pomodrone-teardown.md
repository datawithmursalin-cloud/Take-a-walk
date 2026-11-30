# Pomodoro Timer (com.pomodrone.app): teardown

Researched 2026-11-22 from the Google Play listing, the Data safety page, the developer's privacy notice, and the developer's web version (pomodoroclock.app). **The Android APK itself was not decompiled.** There was no local APK or adb device, and APKs from third-party mirror sites are untrusted. Treat anything about the Android internals below as inference unless it is marked as observed.

## 1. What the app is (observed)

| Fact | Value |
| --- | --- |
| Name / package | Pomodoro Timer / `com.pomodrone.app` |
| Developer | Appfx.eu (Fluteris MB, Lithuania). One developer, "Tadas", per review replies |
| Scale | 5M+ downloads, 4.7★, about 172K reviews, Productivity category |
| Last update | Nov 20, 2026 ("Pomodoro 2.0") |
| Money | No ads. One-time **Pro** unlock through Google Play Billing (10 premium themes plus statistics) |
| Account | None needed |
| Web twin | pomodoroclock.app: same look, built with **Astro**, hosted on **Cloudflare** (Cloudflare Web Analytics beacon), PWA manifest |

**Features:** a one-tap circular timer (tap to start, hold to cancel), work, short break and long break every 4th round, a daily goal counter, goals with a task per pomodoro, per-goal lengths (2.0), statistics (Pro), 15 free themes plus 10 Pro themes, illustrations, notifications and a bell, and a card that warns when the phone won't ring (silent/DND).

**Data safety** (as declared): the app shares *app interactions, device IDs, crash logs and diagnostics*, and collects *in-app messages and user content*. The privacy notice names the categories "Data Analytics, Performance Monitoring, Sales & Marketing" without naming vendors. That points to an analytics SDK plus a crash reporter (Firebase Analytics and Crashlytics is the usual pair). The SDKs are **unconfirmed** until the APK is inspected. "Messages" is most likely an in-app feedback form.

## 2. How the core works (observed in the web build's `Clock` script)

The timer is a **pure state machine keyed to wall-clock timestamps**, not a ticking counter:

```
state = { mode: pomodoro|short|long, status: ready|running|paused,
          endsAt, remainingMs, round, doneToday, day }
remaining(now) = running ? max(0, endsAt - now) : remainingMs
start  -> endsAt = now + remainingMs
pause  -> remainingMs = remaining(now); endsAt = null
catchUp(now): while running && now >= endsAt -> advance phase
              (pomodoro -> short | long when round >= longEvery; doneToday++)
day rollover -> doneToday = 0, round = 0
```

The UI uses `setInterval` only to repaint. Persistence uses `localStorage`. The bell plays through `AudioContext`, with the Notification API and a service worker for alerts. `visibilitychange` triggers a catch-up when the tab comes back. Analytics events are sent from the same module.

**Inference for Android:** the same model with `AlarmManager.setExactAndAllowWhileIdle` (or a foreground service) to ring at `endsAt`. The developer's reply to the "timer goes negative" review confirms that OEM battery optimisation sometimes kills it. That is the main reliability problem on Android.

## 3. Why it succeeds (product reading)

1. **One control.** The whole interaction is tap or hold on a circle. No onboarding and no account.
2. **No ads, a single lifetime purchase.** Reviewers cite this again and again. Pro adds things to look at (themes) and to look back on (stats), so the core stays free.
3. **Look is the differentiator.** Calm palettes, illustrations and lots of themes. Themes are cheap to make and easy to sell.
4. **A web twin for SEO.** Pages like "25 minute timer", "52/17 timer" and "Pomodoro for ADHD" catch search traffic and point people to Play.
5. **Support as marketing.** The developer replies to every review personally and asks for re-rates.

## 4. How to build something similar

**Stack (smallest that works):**

- **Native per platform.** Kotlin + Jetpack Compose on Android, or SwiftUI on iOS/macOS. The app is UI plus an alarm, so a cross-platform framework adds little.
- **Logic:** one pure timer reducer like the one above, unit-tested with injected `now`.
- **Alarm:** an exact alarm (Android) or a scheduled `UNNotificationRequest` (Apple) set for `endsAt`. Never rely on in-process timers.
- **Storage:** DataStore or `UserDefaults` for settings and state, and Room or SwiftData for goal and session history (stats).
- **Monetisation:** Play Billing or StoreKit 2, one non-consumable "Pro".
- **Telemetry (optional):** a crash reporter. Skip analytics until you need it.
- **Web:** a static Astro site with the same reducer in TypeScript, hosted on Cloudflare Pages.

**Build order:** reducer + tests → timer screen → alarm/notification → settings (lengths, long-break interval) → themes → daily goal → history/stats → Pro purchase → web/SEO pages.

**Pitfalls the reviews expose:** background killing (add an in-app battery-optimisation prompt), silent/DND mode (detect it and show a card), and wanting the background colour to change per phase (a cheap win).

## 5. Fit with Take a Walk

This repo already has the hard part. `WalkTimer.remainingSeconds(now:)` ([Sources/WalkCore/WalkTimer.swift](../Sources/WalkCore/WalkTimer.swift)) is the same timestamp-driven model, and `ReminderAlarm` is the bell. The features worth borrowing, by effort:

| Idea | Effort |
| --- | --- |
| Per-phase background colour (desk vs walk) | Small: a `Theme.swift` change |
| Daily goal counter ("walks today") with day rollover | Small: add to `WalkTimer` state |
| More colour themes | Small |
| Walk history and stats | Medium: needs persisted sessions |
| iOS/Android companion | Large: new targets, alarm APIs |

## 6. Open questions (need the APK)

To confirm the Android stack, pull the APK from a device you own (`adb shell pm path com.pomodrone.app`, then `adb pull`) and run the REA Android package inspection. It would answer:

- UI toolkit (Compose vs Views vs Flutter/React Native)
- Analytics and crash SDKs
- Alarm mechanism (exact alarm vs foreground service)
- Billing library version
