import AppKit
import WalkCore

/// Every change applies at once; there is no Save button.
@MainActor
final class SettingsWindow: NSObject, NSWindowDelegate {
    let window: NSWindow
    private let desk = NSTextField(string: "")
    private let walk = NSTextField(string: "")
    private let away = NSTextField(string: "")
    private let sound = NSSwitch()
    private let testSound = NSButton(title: "Test", target: nil, action: nil)
    private let audioProblem = Theme.label("", size: 11, color: .secondaryLabelColor)
    private let camera = NSSwitch()
    private let cameraStatus = Theme.label("", size: 11, color: .secondaryLabelColor)
    private let login = NSSwitch()
    private let loginProblem = NSButton(title: "", target: nil, action: nil)
    private var settings = WalkSettings()
    var onSave: ((WalkSettings, Bool, Bool) -> Void)?
    var onOpenLoginSettings: (() -> Void)?
    var onTestSound: (() -> Void)?

    override init() {
        func row(_ title: String, _ controls: NSView...) -> NSStackView {
            let name = NSTextField(labelWithString: title)
            let row = NSStackView(views: [name, NSView()] + controls)
            row.spacing = 8
            controls.last?.setAccessibilityLabel(title)
            return row
        }
        func minutes(_ title: String, _ field: NSTextField, _ range: String) -> NSStackView {
            field.alignment = .right
            field.font = .monospacedDigitSystemFont(ofSize: 13, weight: .regular)
            field.widthAnchor.constraint(equalToConstant: 44).isActive = true
            field.toolTip = range + " minutes"
            let unit = NSTextField(labelWithString: "min")
            unit.textColor = .secondaryLabelColor
            let line = row(title, field, unit)
            field.setAccessibilityLabel("\(title), \(range) minutes")
            return line
        }
        let away = minutes("Away after", self.away, "1–120")
        let login = row("Open at login", self.login)
        let stack = NSStackView(views: [
            minutes("Desk", desk, "1–240"), minutes("Walk", walk, "1–60"), away,
            row("Sound", testSound, sound), audioProblem,
            row("Webcam", camera), cameraStatus,
            login, loginProblem
        ])
        stack.alignment = .leading
        stack.spacing = 14
        stack.setCustomSpacing(28, after: away)
        stack.setCustomSpacing(4, after: stack.views[5])
        window = Theme.window(title: "Settings", width: 320, top: 48, stack: stack)
        super.init()
        window.delegate = self
        for view in stack.views { view.widthAnchor.constraint(equalTo: stack.widthAnchor).isActive = true }
        for control in [desk, walk, self.away, sound, camera, self.login] as [NSControl] {
            control.target = self
            control.action = #selector(apply)
        }
        testSound.isBordered = false
        testSound.contentTintColor = .secondaryLabelColor
        testSound.target = self
        testSound.action = #selector(toggleTestSound)
        loginProblem.isBordered = false
        loginProblem.font = .systemFont(ofSize: 11)
        loginProblem.alignment = .left
        loginProblem.contentTintColor = .secondaryLabelColor
        loginProblem.target = self
        loginProblem.action = #selector(openLoginSettings)
        audioProblem.isHidden = true
        loginProblem.isHidden = true
    }

    func updateAudioStatus(isRinging: Bool, error: String?) {
        testSound.title = isRinging ? "Stop" : "Test"
        audioProblem.stringValue = error ?? ""
        audioProblem.isHidden = error == nil
        Theme.fit(window)
    }

    func updateCameraStatus(_ text: String?) {
        cameraStatus.stringValue = text ?? "Takes short looks to notice you getting up or sitting down. Video never leaves this Mac."
        Theme.fit(window)
    }

    /// `problem` explains why login startup isn't working; clicking it opens System Settings.
    func updateLoginStatus(_ problem: String?) {
        loginProblem.title = problem ?? ""
        loginProblem.isHidden = problem == nil
        Theme.fit(window)
    }

    func show(settings: WalkSettings, loginWanted: Bool, cameraWanted: Bool) {
        self.settings = settings
        fillMinutes()
        sound.state = settings.soundEnabled ? .on : .off
        login.state = loginWanted ? .on : .off
        camera.state = cameraWanted ? .on : .off
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
        window.makeFirstResponder(nil)
    }

    private func fillMinutes() {
        desk.stringValue = String(settings.deskMinutes)
        walk.stringValue = String(settings.walkMinutes)
        away.stringValue = String(settings.awayMinutes)
    }

    /// Anything that isn't a number is put back; `WalkSettings` keeps numbers in range.
    @objc private func apply() {
        func minutes(_ field: NSTextField, _ current: Int) -> Int {
            Int(field.stringValue.trimmingCharacters(in: .whitespaces)) ?? current
        }
        settings = WalkSettings(deskMinutes: minutes(desk, settings.deskMinutes),
                                walkMinutes: minutes(walk, settings.walkMinutes),
                                awayMinutes: minutes(away, settings.awayMinutes),
                                soundEnabled: sound.state == .on)
        fillMinutes()
        onSave?(settings, login.state == .on, camera.state == .on)
    }

    /// Finishes a number still being typed when the window closes.
    func windowWillClose(_ notification: Notification) { window.makeFirstResponder(nil) }

    @objc private func toggleTestSound() { onTestSound?() }
    @objc private func openLoginSettings() { onOpenLoginSettings?() }
}
