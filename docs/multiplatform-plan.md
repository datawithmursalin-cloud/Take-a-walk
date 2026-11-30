# iPhone, iPad and iCloud: plan

Status: **not started.** This Mac has only Command Line Tools: no Xcode and no signing identity. iCloud also needs a **paid Apple Developer Program membership**. A free personal team can't use the iCloud capability.

## Prerequisites (your side)

1. Install Xcode from the App Store, then run `sudo xcode-select -s /Applications/Xcode.app`.
2. Join the Apple Developer Program and sign in to Xcode with that account.
3. Pick a bundle ID prefix (for example `com.<you>.takeawalk`) and an iCloud container ID.

## Build steps (once the prerequisites are in place)

1. **Shared core, already done.** `WalkCore` (`WalkTimer`, `WorkHours`) is plain Foundation code that works on iOS. `WorkHours` is `Codable`, so it's the sync payload.
2. **Xcode project.** Add a multiplatform SwiftUI app target (iOS + iPadOS) that depends on the local `WalkCore` package. The Mac stays the existing AppKit menu bar app.
3. **Alerts on iPhone/iPad.** iOS suspends background apps, so in-process timers won't fire. Schedule a local `UNNotificationRequest` with a custom sound for each upcoming clock hour, and for the walk deadline. Reschedule after every check-in. The lost-time math keeps working because it only uses timestamps.
4. **iCloud sync.** Store the encoded `WorkHours` and `WalkSettings` in `NSUbiquitousKeyValueStore`. It's small, needs no database, and syncs across Mac, iPhone and iPad. Merge rule: keep the session with the most recent change, so a check-in on any device clears the alarm everywhere. The Mac app then needs a real signing identity and an iCloud entitlement, which replaces the ad-hoc `codesign --sign -` in `scripts/build.sh`.
5. **Desk/walk timer per device.** Inactivity detection exists only on macOS. On iPhone/iPad, desk confirmation is manual.

## Open decisions

- Should a walk pause the hourly check-in, or does time on a walk count as lost unless you confirm?
- Should a forgotten session auto-end overnight? Right now an unended session keeps accruing lost time until you end it.
