import AppKit
import WalkCore

/// One message, one button.
@MainActor
final class ReminderWindow: NSObject, NSWindowDelegate {
    let window: NSWindow
    private let headline = Theme.label("", size: 26, weight: .semibold)
    private let detail = Theme.label("", size: 13, color: .secondaryLabelColor)
    private let primary = ActionButton(title: "", target: nil, action: nil)
    private let secondary = NSButton(title: "Hide", target: nil, action: nil)
    var onPrimary: (() -> Void)?
    var onSilence: (() -> Void)?

    override init() {
        let stack = NSStackView(views: [headline, detail, primary, secondary])
        stack.alignment = .centerX
        stack.spacing = 4
        stack.setCustomSpacing(24, after: headline)
        stack.setCustomSpacing(24, after: detail)
        stack.setCustomSpacing(12, after: primary)
        window = Theme.window(title: "Take a Walk", width: 300, top: 36, stack: stack)
        super.init()
        window.delegate = self
        window.titleVisibility = .hidden
        window.standardWindowButton(.closeButton)?.isHidden = true
        window.level = .floating
        window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        headline.alignment = .center
        detail.alignment = .center
        primary.target = self
        primary.action = #selector(performPrimary)
        primary.keyEquivalent = "\r"
        secondary.isBordered = false
        secondary.font = .systemFont(ofSize: 13)
        secondary.contentTintColor = .secondaryLabelColor
        secondary.target = self
        secondary.action = #selector(hide)
        secondary.keyEquivalent = "\u{1b}"
        NSLayoutConstraint.activate([
            headline.widthAnchor.constraint(equalTo: stack.widthAnchor),
            detail.widthAnchor.constraint(equalTo: stack.widthAnchor),
            primary.widthAnchor.constraint(equalTo: stack.widthAnchor),
            primary.heightAnchor.constraint(equalToConstant: 40)
        ])
    }

    func render(_ timer: WalkTimer, now: Date) {
        let minutes = timer.settings.walkMinutes
        let (message, note, action): (String, String, String)
        let clock = WalkTimer.clock(timer.elapsed(now: now))
        switch timer.phase {
        case .awaitingDesk: (message, note, action) = ("Back at your desk?", "", "I'm back")
        case .away: (message, note, action) = ("Back at your desk?", "Away for \(clock)", "I'm back")
        case .working: (message, note, action) = (clock, timer.awaySince == nil ? "sitting" : "Paused while you're up", "Walk now")
        case .walkDue: (message, note, action) = ("Time for a walk", "You've been sitting for \(clock)", "Start walk")
        case .walking: (message, note, action) = (clock, "of your \(minutes)-minute walk", "I'm back")
        case .breakFinished: (message, note, action) = ("Your walk is over", "Away for \(clock)", "I'm back")
        case .paused: (message, note, action) = (clock, "Paused", "Resume")
        }
        headline.stringValue = message
        detail.stringValue = note
        detail.isHidden = note.isEmpty
        (headline.superview as? NSStackView)?.setCustomSpacing(note.isEmpty ? 24 : 4, after: headline)
        primary.title = action
        Theme.fit(window)
    }

    func show() {
        // Put the prompt on the screen that currently contains the pointer.
        if !window.isVisible,
           let screen = NSScreen.screens.first(where: { NSMouseInRect(NSEvent.mouseLocation, $0.frame, false) }) {
            let area = screen.visibleFrame
            window.setFrameOrigin(NSPoint(x: area.midX - window.frame.width / 2,
                                          y: area.midY - window.frame.height / 2))
        }
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
    }

    func setRinging(_ ringing: Bool) { secondary.title = ringing ? "Stop ringing" : "Hide" }

    func windowWillClose(_ notification: Notification) { onSilence?() }

    @objc private func performPrimary() { onPrimary?() }
    @objc private func hide() {
        window.orderOut(nil)
        onSilence?()
    }
}
