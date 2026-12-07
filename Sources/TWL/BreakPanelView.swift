import AppKit
import TWLCore
import SwiftUI

/// System vibrancy material background that stays active in a non-activating panel
/// and automatically adapts to macOS Light and Dark Mode.
struct VisualEffectBackground: NSViewRepresentable {
    func makeNSView(context: Context) -> NSVisualEffectView {
        let view = NSVisualEffectView()
        view.material = .popover
        view.blendingMode = .behindWindow
        view.state = .active
        view.wantsLayer = true
        view.layer?.cornerRadius = 24
        view.layer?.cornerCurve = .continuous
        view.layer?.masksToBounds = true
        return view
    }

    func updateNSView(_ nsView: NSVisualEffectView, context: Context) {
        nsView.state = .active
    }
}

final class BreakSessionModel: ObservableObject {
    static let cardDimension: CGFloat = 340

    @Published var startedAt: Date
    @Published var endsAt: Date
    @Published var totalDuration: TimeInterval
    @Published var isActive: Bool = false
    @Published var currentQuote: String = BreakCopyCatalog.nextBreakQuote()
    @Published var reaction: BreakSceneReaction = .none
    @Published var reactionStartedAt: Date? = nil
    @Published var hoverState: SnobHover = .none
    @Published var hoverChangedAt: Date = Date()
    @Published var isLongBreak: Bool = false
    @Published var pomodoroIndex: Int = 1
    @Published var mode: AppMode = .breakReminder

    init(
        startedAt: Date = Date(),
        duration: TimeInterval = 120,
        isLongBreak: Bool = false,
        pomodoroIndex: Int = 1,
        mode: AppMode = .breakReminder
    ) {
        self.startedAt = startedAt
        self.endsAt = startedAt.addingTimeInterval(duration)
        self.totalDuration = max(1, duration)
        self.isLongBreak = isLongBreak
        self.pomodoroIndex = pomodoroIndex
        self.mode = mode
    }

    func reset(
        startedAt: Date,
        duration: TimeInterval,
        isLongBreak: Bool = false,
        pomodoroIndex: Int = 1,
        mode: AppMode = .breakReminder
    ) {
        self.startedAt = startedAt
        self.endsAt = startedAt.addingTimeInterval(duration)
        self.totalDuration = max(1, duration)
        self.isLongBreak = isLongBreak
        self.pomodoroIndex = pomodoroIndex
        self.mode = mode
        if mode == .breakReminder {
            self.currentQuote = BreakCopyCatalog.nextBreakQuote()
        } else {
            self.currentQuote = isLongBreak ? "Cycle complete! Time for a proper rest." : BreakCopyCatalog.nextBreakQuote()
        }
        self.reaction = .none
        self.reactionStartedAt = nil
        self.hoverState = .none
        self.hoverChangedAt = startedAt
        self.isActive = true
    }

    func setHover(_ newHover: SnobHover, at now: Date = Date()) {
        guard hoverState != newHover else { return }
        hoverState = newHover
        hoverChangedAt = now
    }

    func triggerReaction(_ reaction: BreakSceneReaction, at now: Date = Date()) {
        guard self.reaction == .none, reaction != .none else { return }
        self.reaction = reaction
        self.reactionStartedAt = now
        self.hoverState = .none
        self.currentQuote = BreakCopyCatalog.reactionQuote(for: reaction)
    }

    func deactivate() {
        self.isActive = false
        self.hoverState = .none
    }
}

struct BreakPanelView: View {
    @ObservedObject var session: BreakSessionModel
    var onSkip: () -> Void
    var onSnooze: () -> Void

    @Environment(\.accessibilityReduceMotion) private var envReduceMotion

    // Layout (card coordinates, origin top-left)
    private static let ringTop: CGFloat = 64
    private static let ringDiameter: CGFloat = 112

    // Choreography timings
    private static let descentDuration: TimeInterval = 1.3
    private static let settleDuration: TimeInterval = 0.3
    private static let threadRetractDuration: TimeInterval = 0.45
    private static let routinePeriod: TimeInterval = 4.2
    private static let routineActiveDuration: TimeInterval = 3.0

    private var shouldReduceMotion: Bool {
        envReduceMotion || NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
    }

    private var badgeColor: Color {
        if session.mode == .breakReminder {
            return Color.accentColor
        }
        return session.isLongBreak ? Color.green : Color.accentColor
    }

    private var badgeTitle: String {
        if session.mode == .breakReminder {
            return "Riposo Occhi & Schermo • 2 min"
        }
        if session.isLongBreak {
            return "Long Break • Cycle Complete 🎉"
        }
        return "Short Break • Pomodoro #\(session.pomodoroIndex)"
    }

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 60.0, paused: !session.isActive)) { context in
            let now = context.date
            let remaining = max(0, session.endsAt.timeIntervalSince(now))
            let fractionRemaining = min(1.0, max(0.0, remaining / session.totalDuration))
            let pose = makePose(now: now, fractionRemaining: fractionRemaining, reduceMotion: shouldReduceMotion)
            let isReacting = session.reaction != .none

            // Symmetric ring trim: centered at top (12 o'clock)
            let trimHalf = fractionRemaining / 2.0
            let trimStart = max(0.0, 0.5 - trimHalf)
            let trimEnd = min(1.0, 0.5 + trimHalf)

            ZStack {
                VStack(spacing: 0) {
                    ZStack {
                        Color.clear.frame(height: Self.ringTop)
                        HStack(spacing: 5) {
                            Circle()
                                .fill(badgeColor)
                                .frame(width: 6, height: 6)
                            Text(badgeTitle)
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundColor(.secondary)
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 3)
                        .background(Color.primary.opacity(0.08))
                        .cornerRadius(10)
                        .padding(.top, 14)
                    }

                    // 1. Progress ring with countdown inside (the character lounges on top)
                    ZStack {
                        // Background track
                        Circle()
                            .stroke(Color.primary.opacity(0.10), lineWidth: 3)

                        // Symmetrically emptying progress arc (remains under the character at the top)
                        Circle()
                            .trim(from: CGFloat(trimStart), to: CGFloat(trimEnd))
                            .stroke(
                                Color.primary.opacity(0.62),
                                style: StrokeStyle(lineWidth: 3, lineCap: .round)
                            )
                            .rotationEffect(.degrees(90))

                        Text(Self.formatCountdown(remaining: remaining))
                            .font(.system(size: 28, weight: .medium, design: .rounded).monospacedDigit())
                            .foregroundStyle(.primary)
                    }
                    .frame(width: Self.ringDiameter, height: Self.ringDiameter)
                    .offset(x: pose.ringShake)

                    // 2. Rotating ironic quote (or the unbothered reaction line)
                    Text(session.currentQuote)
                        .font(.system(size: 13, weight: isReacting ? .medium : .regular))
                        .foregroundStyle(isReacting ? Color.primary : Color.secondary)
                        .multilineTextAlignment(.center)
                        .lineSpacing(2)
                        .padding(.horizontal, 28)
                        .frame(height: 56)
                        .padding(.top, 14)

                    Spacer(minLength: 0)

                    // 3. Action buttons: "Skip" and "5 more minutes" with hover reactions
                    HStack(spacing: 12) {
                        PanelActionButton(
                            title: "Skip",
                            isPrimary: false,
                            action: onSkip,
                            onHover: { hovering in
                                session.setHover(hovering ? .skip : (session.hoverState == .skip ? .none : session.hoverState))
                            }
                        )
                        PanelActionButton(
                            title: "5 more minutes",
                            isPrimary: true,
                            action: onSnooze,
                            onHover: { hovering in
                                session.setHover(hovering ? .snooze : (session.hoverState == .snooze ? .none : session.hoverState))
                            }
                        )
                    }
                    .disabled(isReacting)
                    .opacity(isReacting ? 0.5 : 1.0)
                    .padding(.horizontal, 24)
                    .padding(.bottom, 18)
                }

                // 4. Line-art "lazy snob" lounging on the ring
                Canvas { ctx, size in
                    LazySnobRenderer.draw(
                        ctx,
                        ringCenter: CGPoint(x: size.width / 2, y: Self.ringTop + Self.ringDiameter / 2),
                        ringRadius: Self.ringDiameter / 2,
                        pose: pose
                    )
                }
                .allowsHitTesting(false)
            }
            .frame(width: BreakSessionModel.cardDimension, height: BreakSessionModel.cardDimension)
            .background(VisualEffectBackground())
            .overlay(
                RoundedRectangle(cornerRadius: 24, style: .continuous)
                    .strokeBorder(Color.primary.opacity(0.14), lineWidth: 1)
            )
            .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
        }
    }

    private func makePose(now: Date, fractionRemaining: Double, reduceMotion: Bool) -> LazySnobPose {
        var pose = LazySnobPose()
        let reactionProgress: Double? = {
            guard session.reaction != .none, let start = session.reactionStartedAt else { return nil }
            return min(1.0, max(0.0, now.timeIntervalSince(start) / 0.6))
        }()

        if reduceMotion {
            if reactionProgress != nil {
                pose.reaction = 1.0
            } else if session.hoverState != .none {
                pose.hover = session.hoverState
                pose.hoverEnv = 1.0
            }
            return pose
        }

        let elapsed = max(0, now.timeIntervalSince(session.startedAt))
        pose.time = elapsed

        // Lazy descent on a thread, then a tiny settle bounce
        if elapsed < Self.descentDuration {
            let u = elapsed / Self.descentDuration
            let eased = 1.0 - pow(1.0 - u, 3.0)
            pose.descentOffset = -150 * CGFloat(1.0 - eased)
            pose.threadRetract = 0
        } else {
            let afterLanding = elapsed - Self.descentDuration
            if afterLanding < Self.settleDuration {
                pose.descentOffset = -CGFloat(sin(afterLanding / Self.settleDuration * .pi) * 3.5)
            }
            pose.threadRetract = min(1.0, afterLanding / Self.threadRetractDuration)
        }

        // Click reaction (Skip / 5 more minutes)
        if let p = reactionProgress {
            pose.reaction = Self.smoothstep(min(1.0, p * 2.2))
            pose.reactionWave = sin(p * .pi * 2.0) * 18.0
            return pose
        }

        // Button hover reaction smoothly blends in
        if session.hoverState != .none {
            let hElapsed = max(0, now.timeIntervalSince(session.hoverChangedAt))
            let hEnv = min(1.0, hElapsed / 0.16)
            pose.hover = session.hoverState
            pose.hoverEnv = hEnv
        }

        // Clinging to the vanishing ring in the final ~10% of the break
        if fractionRemaining < 0.10 && elapsed > 2.0 {
            let clingAmount = min(1.0, max(0.0, (0.10 - fractionRemaining) / 0.10))
            pose.cling = clingAmount
        }

        return pose
    }

    private static func smoothstep(_ x: Double) -> Double {
        let t = min(1.0, max(0.0, x))
        return t * t * (3.0 - 2.0 * t)
    }

    static func formatCountdown(remaining: TimeInterval) -> String {
        let totalSeconds = max(0, Int(ceil(remaining)))
        let minutes = totalSeconds / 60
        let seconds = totalSeconds % 60
        return String(format: "%d:%02d", minutes, seconds)
    }
}

private struct PanelActionButton: View {
    let title: String
    let isPrimary: Bool
    let action: () -> Void
    var onHover: ((Bool) -> Void)? = nil

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(isPrimary ? Color.primary : Color.secondary)
                .padding(.horizontal, 16)
                .padding(.vertical, 8)
                .frame(maxWidth: .infinity)
        }
        .buttonStyle(PanelButtonStyle(isPrimary: isPrimary))
        .onHover { hovering in
            onHover?(hovering)
        }
        .focusable(false)
    }
}

private struct PanelButtonStyle: ButtonStyle {
    let isPrimary: Bool

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .background(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(backgroundColor(isPressed: configuration.isPressed))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .strokeBorder(Color.primary.opacity(configuration.isPressed ? 0.24 : 0.14), lineWidth: 1)
            )
            .scaleEffect(configuration.isPressed ? 0.97 : 1.0)
            .contentShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
    }

    private func backgroundColor(isPressed: Bool) -> Color {
        if isPressed {
            return Color.primary.opacity(0.18)
        } else if isPrimary {
            return Color.primary.opacity(0.09)
        } else {
            return Color.primary.opacity(0.05)
        }
    }
}
