import AppKit
import QuartzCore
import WalkCore

/// A floating cartoon character whose body is the current hour's timer: the orange
/// fill shrinks toward the next check-in. Tap to start work hours or to check in.
@MainActor
final class HourBuddy {
    enum Mood: Equatable { case asleep, happy(fraction: Double, remaining: Int), due(lost: Int) }

    let panel: NSPanel
    private let card = BuddyCard()
    var onTap: (() -> Void)? {
        get { card.onTap }
        set { card.onTap = newValue }
    }
    var onHide: (() -> Void)? {
        get { card.onHide }
        set { card.onHide = newValue }
    }

    init() {
        panel = NSPanel(contentRect: NSRect(x: 0, y: 0, width: 190, height: 236),
                        styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.isFloatingPanel = true
        panel.level = .floating
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        panel.backgroundColor = .clear
        panel.isOpaque = false
        panel.hasShadow = true
        panel.isReleasedWhenClosed = false
        panel.contentView = card
        if !panel.setFrameUsingName("HourBuddy"), let area = NSScreen.main?.visibleFrame {
            panel.setFrameOrigin(NSPoint(x: area.maxX - panel.frame.width - 24,
                                         y: area.maxY - panel.frame.height - 24))
        }
        panel.setFrameAutosaveName("HourBuddy")
    }

    func setVisible(_ visible: Bool) {
        if visible { panel.orderFrontRegardless() } else { panel.orderOut(nil) }
    }

    func render(_ hours: WorkHours, now: Date) {
        if hours.isOverdue, let since = hours.overdueSince {
            card.mood = .due(lost: max(0, Int(now.timeIntervalSince(since))))
        } else if hours.isActive, let next = hours.nextCheckIn {
            let remaining = max(0, next.timeIntervalSince(now))
            card.mood = .happy(fraction: min(1, remaining / 3600), remaining: Int(ceil(remaining)))
        } else {
            card.mood = .asleep
        }
    }
}

private enum Ink {
    static let line = NSColor(calibratedRed: 0.02, green: 0.03, blue: 0.07, alpha: 1)
    static let blush = NSColor(calibratedRed: 1, green: 0.55, blue: 0.6, alpha: 0.55)
    static func rounded(_ size: CGFloat, _ weight: NSFont.Weight, mono: Bool = false) -> NSFont {
        let base = mono ? NSFont.monospacedDigitSystemFont(ofSize: size, weight: weight)
                        : NSFont.systemFont(ofSize: size, weight: weight)
        return base.fontDescriptor.withDesign(.rounded).flatMap { NSFont(descriptor: $0, size: size) } ?? base
    }
}

private final class BuddyCard: NSView {
    var onTap: (() -> Void)?
    var onHide: (() -> Void)?
    private let character = BuddyCharacter()
    private var dragged = false
    private var pressedClose = false
    private var closeRect: NSRect { NSRect(x: bounds.maxX - 34, y: bounds.maxY - 34, width: 22, height: 22) }
    var mood: HourBuddy.Mood = .asleep {
        didSet {
            guard mood != oldValue else { return }
            character.mood = mood
            needsDisplay = true
            updateHop(oldValue: oldValue)
            setAccessibilityLabel(spokenState)
        }
    }

    init() {
        super.init(frame: NSRect(x: 0, y: 0, width: 190, height: 236))
        wantsLayer = true
        character.frame = NSRect(x: 25, y: 82, width: 140, height: 140)
        addSubview(character)
        setAccessibilityElement(true)
        setAccessibilityRole(.button)
        setAccessibilityLabel(spokenState)
        setAccessibilityCustomActions([NSAccessibilityCustomAction(name: "Hide Hour Buddy") { [weak self] in
            self?.onHide?()
            return true
        }])
        toolTip = "Drag to move · right-click or × to hide"
    }

    required init?(coder: NSCoder) { nil }

    override func draw(_ dirtyRect: NSRect) {
        let shape = NSBezierPath(roundedRect: bounds.insetBy(dx: 3, dy: 3), xRadius: 30, yRadius: 30)
        Theme.navy.setFill()
        shape.fill()
        (isDue ? Theme.orange : Theme.raised).setStroke()
        shape.lineWidth = 3
        shape.stroke()

        // Close button: a small × in the top-right corner.
        Theme.raised.setFill()
        NSBezierPath(ovalIn: closeRect).fill()
        let cross = NSBezierPath()
        let inset = closeRect.insetBy(dx: 7, dy: 7)
        cross.move(to: NSPoint(x: inset.minX, y: inset.minY))
        cross.line(to: NSPoint(x: inset.maxX, y: inset.maxY))
        cross.move(to: NSPoint(x: inset.minX, y: inset.maxY))
        cross.line(to: NSPoint(x: inset.maxX, y: inset.minY))
        cross.lineWidth = 2
        cross.lineCapStyle = .round
        Theme.muted.setStroke()
        cross.stroke()

        let (big, small, bigColor): (String, String, NSColor)
        switch mood {
        case .asleep: (big, small, bigColor) = ("Tap me", "TO START WORK HOURS", Theme.white)
        case let .happy(_, remaining): (big, small, bigColor) = (Self.clock(remaining), "LEFT THIS HOUR", Theme.white)
        case let .due(lost): (big, small, bigColor) = ("+" + Self.clock(lost), "TAP ME TO CHECK IN", Theme.orange)
        }
        drawCentered(big, font: Ink.rounded(30, .bold, mono: true), color: bigColor, y: 38)
        drawCentered(small, font: Ink.rounded(10, .heavy), color: Theme.muted, y: 20)
    }

    private var isDue: Bool { if case .due = mood { return true } else { return false } }

    private var spokenState: String {
        switch mood {
        case .asleep: return "Hour buddy, asleep. Press to start work hours."
        case let .happy(_, remaining): return "Hour buddy. \(remaining / 60) minutes left this hour."
        case let .due(lost): return "Hour buddy. Check-in due, \(lost / 60) minutes lost. Press to check in."
        }
    }

    private func drawCentered(_ text: String, font: NSFont, color: NSColor, y: CGFloat) {
        let attributes: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: color]
        let size = (text as NSString).size(withAttributes: attributes)
        (text as NSString).draw(at: NSPoint(x: (bounds.width - size.width) / 2, y: y), withAttributes: attributes)
    }

    static func clock(_ seconds: Int) -> String {
        String(format: "%02d:%02d", seconds / 60, seconds % 60)
    }

    /// A gentle hop while a check-in is due; skipped when Reduce Motion is on.
    private func updateHop(oldValue: HourBuddy.Mood) {
        let wasDue: Bool = { if case .due = oldValue { return true } else { return false } }()
        guard isDue != wasDue, let layer = character.layer else { return }
        layer.removeAnimation(forKey: "hop")
        guard isDue, !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion else { return }
        let hop = CAKeyframeAnimation(keyPath: "transform.translation.y")
        hop.values = [0, 9, 0, 4, 0, 0]
        hop.keyTimes = [0, 0.18, 0.36, 0.48, 0.6, 1]
        hop.duration = 1.4
        hop.repeatCount = .infinity
        layer.add(hop, forKey: "hop")
    }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func mouseDown(with event: NSEvent) {
        dragged = false
        pressedClose = closeRect.contains(convert(event.locationInWindow, from: nil))
    }
    override func mouseDragged(with event: NSEvent) {
        guard !dragged else { return }
        dragged = true
        window?.performDrag(with: event)
    }
    override func mouseUp(with event: NSEvent) {
        guard !dragged else { return }
        if pressedClose, closeRect.contains(convert(event.locationInWindow, from: nil)) { onHide?() }
        else if !pressedClose { onTap?() }
    }
    override func menu(for event: NSEvent) -> NSMenu? {
        let menu = NSMenu()
        let hide = NSMenuItem(title: "Hide Hour Buddy", action: #selector(hideFromMenu), keyEquivalent: "")
        hide.target = self
        menu.addItem(hide)
        return menu
    }
    @objc private func hideFromMenu() { onHide?() }
    override func accessibilityPerformPress() -> Bool { onTap?(); return true }
}

/// The round character: cream body, orange "time left" wedge, face by mood.
private final class BuddyCharacter: NSView {
    var mood: HourBuddy.Mood = .asleep { didSet { needsDisplay = true } }

    override init(frame: NSRect) {
        super.init(frame: frame)
        wantsLayer = true
    }

    required init?(coder: NSCoder) { nil }

    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    override func draw(_ dirtyRect: NSRect) {
        let center = NSPoint(x: bounds.midX, y: bounds.midY + 6)
        let radius: CGFloat = 56

        // Little feet.
        for dx in [-24.0, 24.0] {
            let foot = NSBezierPath(ovalIn: NSRect(x: center.x + dx - 13, y: center.y - radius - 9, width: 26, height: 16))
            Theme.orange.setFill()
            foot.fill()
            Ink.line.setStroke()
            foot.lineWidth = 3
            foot.stroke()
        }

        let body = NSBezierPath(ovalIn: NSRect(x: center.x - radius, y: center.y - radius,
                                               width: radius * 2, height: radius * 2))
        Theme.white.setFill()
        body.fill()

        // The remaining part of the hour, sweeping clockwise from twelve o'clock.
        if case let .happy(fraction, _) = mood, fraction > 0 {
            let wedge = NSBezierPath()
            wedge.move(to: center)
            wedge.appendArc(withCenter: center, radius: radius, startAngle: 90,
                            endAngle: 90 - 360 * fraction, clockwise: true)
            wedge.close()
            Theme.orange.setFill()
            wedge.fill()
        }

        Ink.line.setStroke()
        body.lineWidth = 5
        body.stroke()

        drawFace(center: center)
    }

    private func drawFace(center c: NSPoint) {
        let eyeY = c.y + 12
        let ink = Ink.line
        ink.setStroke()
        ink.setFill()

        Ink.blush.setFill()
        for dx in [-30.0, 30.0] {
            NSBezierPath(ovalIn: NSRect(x: c.x + dx - 9, y: eyeY - 20, width: 18, height: 10)).fill()
        }
        ink.setFill()

        switch mood {
        case .happy:
            // ^ ^ eyes and a wide smile.
            for dx in [-20.0, 20.0] {
                stroke(width: 4.5) { path in
                    path.move(to: NSPoint(x: c.x + dx - 8, y: eyeY - 2))
                    path.line(to: NSPoint(x: c.x + dx, y: eyeY + 6))
                    path.line(to: NSPoint(x: c.x + dx + 8, y: eyeY - 2))
                }
            }
            stroke(width: 4.5) { path in
                path.appendArc(withCenter: NSPoint(x: c.x, y: c.y - 6), radius: 14,
                               startAngle: 200, endAngle: 340)
            }
        case .due:
            // Wide eyes, an "oh!" mouth and a sweat drop.
            for dx in [-20.0, 20.0] {
                NSColor.white.setFill()
                let eye = NSBezierPath(ovalIn: NSRect(x: c.x + dx - 10, y: eyeY - 10, width: 20, height: 22))
                eye.fill()
                ink.setStroke()
                eye.lineWidth = 3
                eye.stroke()
                ink.setFill()
                NSBezierPath(ovalIn: NSRect(x: c.x + dx - 4, y: eyeY - 3, width: 9, height: 10)).fill()
            }
            NSBezierPath(ovalIn: NSRect(x: c.x - 8, y: c.y - 24, width: 16, height: 18)).fill()
            NSColor(calibratedRed: 0.45, green: 0.75, blue: 1, alpha: 1).setFill()
            let drop = NSBezierPath()
            let top = NSPoint(x: c.x + 42, y: c.y + 40)
            drop.move(to: top)
            drop.curve(to: NSPoint(x: top.x, y: top.y - 22), controlPoint1: NSPoint(x: top.x + 12, y: top.y - 14),
                       controlPoint2: NSPoint(x: top.x + 9, y: top.y - 22))
            drop.curve(to: top, controlPoint1: NSPoint(x: top.x - 9, y: top.y - 22),
                       controlPoint2: NSPoint(x: top.x - 12, y: top.y - 14))
            drop.fill()
        case .asleep:
            // Closed eyes, a tiny mouth and floating z's.
            for dx in [-20.0, 20.0] {
                stroke(width: 4.5) { path in
                    path.appendArc(withCenter: NSPoint(x: c.x + dx, y: eyeY + 4), radius: 8,
                                   startAngle: 200, endAngle: 340)
                }
            }
            stroke(width: 4) { path in
                path.move(to: NSPoint(x: c.x - 6, y: c.y - 12))
                path.line(to: NSPoint(x: c.x + 6, y: c.y - 12))
            }
            let attributes: [NSAttributedString.Key: Any] = [.font: Ink.rounded(18, .heavy),
                                                             .foregroundColor: Theme.muted]
            ("z" as NSString).draw(at: NSPoint(x: c.x + 40, y: c.y + 34), withAttributes: attributes)
            ("z" as NSString).draw(at: NSPoint(x: c.x + 52, y: c.y + 50),
                                   withAttributes: [.font: Ink.rounded(13, .heavy), .foregroundColor: Theme.muted])
        }
    }

    private func stroke(width: CGFloat, _ build: (NSBezierPath) -> Void) {
        let path = NSBezierPath()
        path.lineWidth = width
        path.lineCapStyle = .round
        path.lineJoinStyle = .round
        build(path)
        path.stroke()
    }
}
