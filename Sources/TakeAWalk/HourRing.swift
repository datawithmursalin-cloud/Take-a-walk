import AppKit
import WalkCore

/// A small floating circle that empties toward the next check-in and turns
/// solid orange when one is due. Click it then to check in.
@MainActor
final class HourRing {
    let panel: NSPanel
    private let dial = Dial(frame: NSRect(x: 0, y: 0, width: 88, height: 88))

    init(onTap: @escaping () -> Void, onHide: @escaping () -> Void) {
        panel = NSPanel(contentRect: dial.frame, styleMask: [.borderless, .nonactivatingPanel],
                        backing: .buffered, defer: false)
        panel.isFloatingPanel = true
        panel.level = .floating
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        panel.backgroundColor = .clear
        panel.isOpaque = false
        panel.hasShadow = true
        panel.isReleasedWhenClosed = false
        panel.contentView = dial
        // The saved name predates this design; keeping it keeps the user's chosen spot.
        if !panel.setFrameUsingName("HourBuddy"), let area = NSScreen.main?.visibleFrame {
            panel.setFrameOrigin(NSPoint(x: area.maxX - panel.frame.width - 24,
                                         y: area.maxY - panel.frame.height - 24))
        }
        panel.setFrameAutosaveName("HourBuddy")
        dial.onTap = onTap
        dial.onHide = onHide
    }

    func setVisible(_ visible: Bool) {
        guard visible != panel.isVisible else { return }
        if visible { panel.orderFrontRegardless() } else { panel.orderOut(nil) }
    }

    func render(_ hours: WorkHours, now: Date) {
        if hours.isOverdue, let since = hours.overdueSince {
            dial.state = .init(time: "+" + WorkHoursController.clock(now.timeIntervalSince(since)), fraction: 0, isDue: true)
        } else if hours.isActive, let next = hours.nextCheckIn {
            let remaining = next.timeIntervalSince(now)
            dial.state = .init(time: WorkHoursController.clock(remaining), fraction: min(1, max(0, remaining / 3600)), isDue: false)
        }
    }
}

private final class Dial: NSView {
    struct State: Equatable { var time = "", fraction = 0.0, isDue = false }

    var onTap: (() -> Void)?
    var onHide: (() -> Void)?
    private var dragged = false
    var state = State() {
        didSet {
            guard state != oldValue else { return }
            needsDisplay = true
            setAccessibilityLabel(state.isDue ? "Check-in due, \(state.time). Press to check in."
                                              : "\(state.time) until the next check-in.")
        }
    }

    override init(frame: NSRect) {
        super.init(frame: frame)
        setAccessibilityElement(true)
        setAccessibilityRole(.button)
        setAccessibilityCustomActions([NSAccessibilityCustomAction(name: "Hide") { [weak self] in
            self?.onHide?()
            return true
        }])
        toolTip = "Drag to move, right-click to hide"
    }

    required init?(coder: NSCoder) { nil }

    override func draw(_ dirtyRect: NSRect) {
        let disc = bounds.insetBy(dx: 2, dy: 2)
        (state.isDue ? Theme.accent : NSColor.windowBackgroundColor).setFill()
        NSBezierPath(ovalIn: disc).fill()
        if !state.isDue {
            let center = NSPoint(x: disc.midX, y: disc.midY), radius = disc.width / 2 - 7
            let track = NSBezierPath()
            track.appendArc(withCenter: center, radius: radius, startAngle: 0, endAngle: 360)
            track.lineWidth = 3
            NSColor.quaternaryLabelColor.setStroke()
            track.stroke()
            let left = NSBezierPath()
            left.appendArc(withCenter: center, radius: radius, startAngle: 90,
                           endAngle: 90 - 360 * state.fraction, clockwise: true)
            left.lineWidth = 3
            left.lineCapStyle = .round
            Theme.accent.setStroke()
            left.stroke()
        }
        let color = state.isDue ? Theme.onAccent : NSColor.labelColor
        draw(state.time, size: 16, weight: .medium, color: color, middle: state.isDue ? disc.midY - 9 : disc.midY)
        if state.isDue { draw("Check in", size: 12, weight: .semibold, color: color, middle: disc.midY + 9) }
    }

    private func draw(_ text: String, size: CGFloat, weight: NSFont.Weight, color: NSColor, middle: CGFloat) {
        let line = NSAttributedString(string: text, attributes: [
            .font: NSFont.monospacedDigitSystemFont(ofSize: size, weight: weight), .foregroundColor: color
        ])
        line.draw(at: NSPoint(x: bounds.midX - line.size().width / 2, y: middle - line.size().height / 2))
    }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func mouseDown(with event: NSEvent) { dragged = false }
    override func mouseDragged(with event: NSEvent) {
        guard !dragged else { return }
        dragged = true
        window?.performDrag(with: event)
    }
    override func mouseUp(with event: NSEvent) { if !dragged { onTap?() } }
    override func menu(for event: NSEvent) -> NSMenu? {
        let menu = NSMenu()
        menu.addItem(withTitle: "Hide", action: #selector(hideFromMenu), keyEquivalent: "").target = self
        return menu
    }
    @objc private func hideFromMenu() { onHide?() }
    override func accessibilityPerformPress() -> Bool { onTap?(); return true }
}
