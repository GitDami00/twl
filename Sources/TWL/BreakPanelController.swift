import AppKit
import TWLCore
import ObjectiveC.runtime
import SwiftUI

/// Ensures every NSView in this single-panel process accepts the initial mouse click
/// even when the panel is non-activating and the app is in the background.
private enum FirstMouseEnabler {
    private static var didInstall = false

    static func install() {
        guard !didInstall else { return }
        didInstall = true

        let cls: AnyClass = NSView.self
        let originalSelector = #selector(NSView.acceptsFirstMouse(for:))
        let swizzledSelector = #selector(NSView.br_acceptsFirstMouse(for:))

        if let originalMethod = class_getInstanceMethod(cls, originalSelector),
           let swizzledMethod = class_getInstanceMethod(cls, swizzledSelector) {
            method_exchangeImplementations(originalMethod, swizzledMethod)
        }
    }
}

extension NSView {
    @objc fileprivate func br_acceptsFirstMouse(for event: NSEvent?) -> Bool {
        return true
    }
}

final class FirstMouseHostingView<Content: View>: NSHostingView<Content> {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool {
        return true
    }

    override var needsPanelToBecomeKey: Bool {
        return false
    }
}

final class NonActivatingBreakPanel: NSPanel {
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
}

final class BreakPanelController {
    /// How long the character's "whatever" reaction stays on screen before fading out.
    private static let reactionHold: TimeInterval = 0.9

    private var panel: NonActivatingBreakPanel?
    private let sessionModel = BreakSessionModel()
    private var fadeOutGeneration: Int = 0
    private var pendingReaction: BreakSceneReaction = .none

    var onSkip: (() -> Void)?
    var onSnooze: (() -> Void)?

    init() {
        FirstMouseEnabler.install()
    }

    func show(duration: TimeInterval, isLongBreak: Bool = false, pomodoroIndex: Int = 1, mode: AppMode = .breakReminder, playSound: Bool) {
        fadeOutGeneration += 1
        pendingReaction = .none
        let now = Date()
        sessionModel.reset(startedAt: now, duration: duration, isLongBreak: isLongBreak, pomodoroIndex: pomodoroIndex, mode: mode)

        let panel = ensurePanel()
        centerPanelOnMouseScreen(panel)

        if playSound {
            playGlassSound()
        }

        panel.alphaValue = 0.0
        panel.orderFrontRegardless()

        NSAnimationContext.runAnimationGroup { context in
            context.duration = 0.3
            context.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
            panel.animator().alphaValue = 1.0
        }
    }

    func hide(playCompletionSound: Bool) {
        let reaction = pendingReaction
        pendingReaction = .none

        if playCompletionSound {
            playGlassSound()
        }

        guard let panel = panel, panel.isVisible else {
            sessionModel.deactivate()
            return
        }
        fadeOutGeneration += 1
        let currentGen = fadeOutGeneration

        // On Skip / 5 more minutes, let the character react before fading out.
        var delay: TimeInterval = 0
        if reaction != .none {
            sessionModel.triggerReaction(reaction, at: Date())
            delay = Self.reactionHold
        }

        DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [weak self] in
            guard let self = self, self.fadeOutGeneration == currentGen else { return }
            NSAnimationContext.runAnimationGroup({ context in
                context.duration = 0.3
                context.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
                panel.animator().alphaValue = 0.0
            }, completionHandler: { [weak self] in
                guard let self = self, self.fadeOutGeneration == currentGen else { return }
                self.sessionModel.deactivate()
                panel.orderOut(nil)
            })
        }
    }

    var isVisible: Bool {
        guard let panel = panel else { return false }
        return panel.isVisible && panel.alphaValue > 0.01
    }

    var windowFrame: NSRect? {
        panel?.frame
    }

    private func ensurePanel() -> NonActivatingBreakPanel {
        if let existing = panel {
            return existing
        }

        let side = BreakSessionModel.cardDimension
        let size = NSSize(width: side, height: side)
        let newPanel = NonActivatingBreakPanel(
            contentRect: NSRect(origin: .zero, size: size),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )

        newPanel.isFloatingPanel = true
        newPanel.becomesKeyOnlyIfNeeded = true
        newPanel.hidesOnDeactivate = false
        newPanel.level = .statusBar
        newPanel.collectionBehavior = [
            .canJoinAllSpaces,
            .fullScreenAuxiliary,
            .stationary,
            .ignoresCycle
        ]
        newPanel.isOpaque = false
        newPanel.backgroundColor = .clear
        newPanel.hasShadow = true
        newPanel.isMovableByWindowBackground = false
        newPanel.isReleasedWhenClosed = false

        let rootView = BreakPanelView(
            session: sessionModel,
            onSkip: { [weak self] in
                guard let self = self else { return }
                self.pendingReaction = .skipped
                self.onSkip?()
            },
            onSnooze: { [weak self] in
                guard let self = self else { return }
                self.pendingReaction = .snoozed
                self.onSnooze?()
            }
        )

        let hostingView = FirstMouseHostingView(rootView: rootView)
        hostingView.frame = NSRect(origin: .zero, size: size)
        newPanel.contentView = hostingView

        self.panel = newPanel
        return newPanel
    }

    private func centerPanelOnMouseScreen(_ panel: NSPanel) {
        let mouseLocation = NSEvent.mouseLocation
        let targetScreen = NSScreen.screens.first(where: { NSMouseInRect(mouseLocation, $0.frame, false) })
            ?? NSScreen.main
            ?? NSScreen.screens.first

        guard let screen = targetScreen else { return }
        let screenFrame = screen.frame
        let panelSize = panel.frame.size
        let origin = NSPoint(
            x: round(screenFrame.midX - panelSize.width / 2.0),
            y: round(screenFrame.midY - panelSize.height / 2.0)
        )
        panel.setFrameOrigin(origin)
    }

    private func playGlassSound() {
        if let sound = NSSound(named: NSSound.Name("Glass")) {
            sound.stop()
            sound.play()
        }
    }
}
