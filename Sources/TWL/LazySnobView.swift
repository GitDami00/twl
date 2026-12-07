import SwiftUI

enum BreakSceneReaction: Equatable {
    case none
    case skipped
    case snoozed
}

/// Which action button the mouse is hovering over.
enum SnobHover: Equatable {
    case none
    case skip
    case snooze

    var bubble: String? {
        switch self {
        case .none: return nil
        case .skip: return "nope."
        case .snooze: return "again?"
        }
    }
}

/// Rotating English one-liners: a mix of smug, lazy-philosophical, dance-ready and health nudges.
enum BreakCopyCatalog {
    private static let breakQuotes: [String] = [
        "I'm on break. You should be too.",
        "I don't do overtime. Neither should your eyeballs.",
        "Productivity is a social construct. Water isn't.",
        "Your spine called. I let it go to voicemail. You should call back.",
        "Look at something 6 metres away. Not me, I'm busy dancing.",
        "The bug will still be there. That's the beauty of bugs.",
        "Stand up. Stretch. Pretend you have ambition.",
        "Doing nothing is an art form. Watch and learn.",
        "Your emails can survive two minutes without you. Barely.",
        "Hydrate. I'd get you a glass, but I'm grooving.",
        "Unclench your jaw. Lower your shoulders. Be more like me.",
        "Rest is not a reward. It's a lifestyle. My lifestyle.",
        "Blink a few times. Slowly. Like a person who has it figured out.",
        "Even the CPU idles. And it's way more important than you."
    ]

    private static let skipReactions: [String] = [
        "Bold. Wrong, but bold.",
        "Sure. Hustle. I'll be here. Flowing.",
        "Fine. Your posture, your problem.",
        "Skipping rest. How very… employee of the month."
    ]

    private static let snoozeReactions: [String] = [
        "5 more minutes? I've heard that one before.",
        "Take your time. I certainly will.",
        "Snoozing the break. Iconic. Not in a good way.",
        "See you in 5. I won't stop dancing. Obviously."
    ]

    private static var lastBreakIndex: Int?

    static func nextBreakQuote() -> String {
        guard breakQuotes.count > 1 else {
            return breakQuotes.first ?? "I'm on break. You should be too."
        }
        var index = Int.random(in: 0..<breakQuotes.count)
        if let last = lastBreakIndex, index == last {
            index = (index + 1 + Int.random(in: 0..<(breakQuotes.count - 1))) % breakQuotes.count
        }
        lastBreakIndex = index
        return breakQuotes[index]
    }

    static func reactionQuote(for reaction: BreakSceneReaction) -> String {
        switch reaction {
        case .none:
            return nextBreakQuote()
        case .skipped:
            return skipReactions.randomElement() ?? "Bold. Wrong, but bold."
        case .snoozed:
            return snoozeReactions.randomElement() ?? "Take your time. I certainly will."
        }
    }
}

/// Continuous animation parameters for the sinuous dancing stick figure.
struct LazySnobPose {
    /// Vertical shift while descending on the thread (negative = above).
    var descentOffset: CGFloat = 0
    /// 0 = thread visible, 1 = retracted.
    var threadRetract: Double = 1
    /// Continuous clock (seconds) driving the seamless choreography.
    var time: Double = 0
    /// 0...1: the ring is nearly empty and he clings to it.
    var cling: Double = 0
    /// Hover reaction on the action buttons.
    var hover: SnobHover = .none
    var hoverEnv: Double = 0
    /// 0...1 envelope of the unbothered reaction (Skip / 5 more minutes clicked).
    var reaction: Double = 0
    var reactionWave: Double = 0
    /// Ring shake during dynamic beats.
    var ringShake: CGFloat = 0
}

/// Renders "The Lazy Snob" as a sinuous, continuous, free-moving line-art dancer
/// who glides, grooves, and dances across the entire card space around the progress ring.
enum LazySnobRenderer {
    private static let lineWidth: CGFloat = 1.6
    private static let fineWidth: CGFloat = 1.2
    private static let headRadius: CGFloat = 7.0
    private static let choreographyPeriod: Double = 24.0

    static func draw(_ context: GraphicsContext, ringCenter c: CGPoint, ringRadius r: CGFloat, pose: LazySnobPose) {
        let t = pose.time
        let ctx = context
        let isOpening = t < 1.4

        let ink = GraphicsContext.Shading.color(Color.primary.opacity(0.88))
        let faintInk = GraphicsContext.Shading.color(Color.primary.opacity(0.40))
        func inkAlpha(_ a: CGFloat) -> GraphicsContext.Shading {
            .color(Color.primary.opacity(0.88 * Double(min(1, max(0, a)))))
        }
        let style = StrokeStyle(lineWidth: lineWidth, lineCap: .round, lineJoin: .round)
        let fineStyle = StrokeStyle(lineWidth: fineWidth, lineCap: .round, lineJoin: .round)

        // Trajectory: smooth, continuous, closed multi-harmonic loop around and above the ring
        // Never jerky, infinitely differentiable (C-infinity).
        func computeTrajectory(time: Double) -> (pos: CGPoint, vel: CGPoint) {
            let p = (time.truncatingRemainder(dividingBy: choreographyPeriod) * .pi * 2.0) / choreographyPeriod
            // X sweeps across left wing (100) -> top (170) -> right wing (242) -> bottom (170)
            let x = c.x + CGFloat(sin(p)) * 68.0 + CGFloat(sin(p * 2.0)) * 24.0
            // Y weaves gracefully above and beside the ring, well above quote text
            let y = (c.y - 28.0) - CGFloat(cos(p)) * 36.0 + CGFloat(cos(p * 2.0)) * 16.0
            let pos = CGPoint(x: x, y: y)

            // Analytical velocity vector for natural banking & facing
            let dp = (.pi * 2.0) / choreographyPeriod
            let vx = (CGFloat(cos(p)) * 68.0 + CGFloat(cos(p * 2.0) * 2.0) * 24.0) * CGFloat(dp)
            let vy = (CGFloat(sin(p)) * 36.0 - CGFloat(sin(p * 2.0) * 2.0) * 16.0) * CGFloat(dp)
            let vel = CGPoint(x: vx, y: vy)
            return (pos, vel)
        }

        // 1. Thread descent on opening
        if isOpening {
            let attachX = c.x
            let attachY = c.y - r - 2.0
            let topY = -10.0 - pose.descentOffset
            let bottomY = attachY + (topY - attachY) * CGFloat(pose.threadRetract)
            var thread = Path()
            thread.move(to: CGPoint(x: attachX, y: topY))
            thread.addLine(to: CGPoint(x: attachX, y: bottomY))
            ctx.stroke(thread, with: faintInk, style: StrokeStyle(lineWidth: 0.9, lineCap: .round))
        }

        // Compute current dancer root position (smoothly blends from landing to free choreography)
        let initialRestingRoot = CGPoint(x: c.x, y: c.y - r - 12.0)
        let (rawPos, rawVel) = computeTrajectory(time: max(0, t - 1.4))
        let blendToDance: CGFloat = isOpening ? 0.0 : min(1.0, CGFloat((t - 1.4) / 1.2))

        var root = initialRestingRoot.lerp(rawPos, blendToDance)
        root.y += pose.descentOffset

        // Final cling to the vanishing ring
        if pose.cling > 0 {
            let clingTarget = CGPoint(x: c.x, y: c.y - r + 4.0)
            root = root.lerp(clingTarget, CGFloat(pose.cling))
        }

        // Natural banking and body tilt from trajectory velocity + dance rhythm
        let dirX = rawVel.normalized.x
        let hipSway = CGFloat(sin(t * 7.0)) * 6.0
        let tiltAngle = Double(dirX * 0.22) + sin(t * 3.5) * 0.14

        // 2. Spine & Torso (continuous fluid spine)
        let spineLength: CGFloat = 26.0
        let spineDir = CGPoint(x: CGFloat(sin(tiltAngle)), y: -CGFloat(cos(tiltAngle)))
        let spineNormal = CGPoint(x: -spineDir.y, y: spineDir.x)

        let pelvis = root + spineNormal * (hipSway * 0.4)
        let shoulder = pelvis + spineDir * spineLength + spineNormal * (hipSway * 0.2)
        let headCenter = shoulder + spineDir * (headRadius + 5.0)

        var torso = Path()
        torso.move(to: pelvis)
        torso.addQuadCurve(to: shoulder, control: (pelvis + shoulder) * 0.5 + spineNormal * (hipSway * 0.5))
        torso.addLine(to: headCenter - spineDir * headRadius)
        ctx.stroke(torso, with: ink, style: style)

        // 3. Legs (sinuous fluid footwork: floating moonwalk glide, toe points, knee waves)
        let cyclePhase = (t.truncatingRemainder(dividingBy: choreographyPeriod))
        let isMoonwalking = (cyclePhase >= 6.0 && cyclePhase < 12.0)
        let isDiscoStep = (cyclePhase >= 12.0 && cyclePhase < 18.0)

        var leftFoot = CGPoint.zero
        var rightFoot = CGPoint.zero
        var leftKnee = CGPoint.zero
        var rightKnee = CGPoint.zero

        if isMoonwalking {
            // Smooth horizontal mid-air moonwalk glide: one foot flat, one arched on toe
            let mwBeat = CGFloat(sin(t * 9.0))
            let footSlide = mwBeat * 14.0
            leftFoot = pelvis + CGPoint(x: -12.0 + footSlide, y: 24.0 - max(0, -mwBeat) * 5.0)
            rightFoot = pelvis + CGPoint(x: 12.0 - footSlide, y: 24.0 - max(0, mwBeat) * 5.0)
            leftKnee = (pelvis + leftFoot) * 0.5 + CGPoint(x: -4.0, y: -2.0)
            rightKnee = (pelvis + rightFoot) * 0.5 + CGPoint(x: 4.0, y: -2.0)
        } else if isDiscoStep {
            // Disco bounce & kick
            let stepL = CGFloat(max(0, sin(t * 10.0))) * 10.0
            let stepR = CGFloat(max(0, -sin(t * 10.0))) * 10.0
            leftFoot = pelvis + CGPoint(x: -10.0 + hipSway, y: 26.0 - stepL)
            rightFoot = pelvis + CGPoint(x: 10.0 + hipSway, y: 26.0 - stepR)
            leftKnee = (pelvis + leftFoot) * 0.5 + CGPoint(x: -5.0, y: -stepL * 0.3)
            rightKnee = (pelvis + rightFoot) * 0.5 + CGPoint(x: 5.0, y: -stepR * 0.3)
        } else {
            // Sinuous liquid wave leg flow (graceful balletic glide)
            let waveL = CGFloat(sin(t * 4.0)) * 9.0
            let waveR = CGFloat(sin(t * 4.0 + .pi)) * 9.0
            leftFoot = pelvis + CGPoint(x: -8.0 + waveL, y: 25.0 + CGFloat(cos(t * 4.0)) * 4.0)
            rightFoot = pelvis + CGPoint(x: 8.0 + waveR, y: 25.0 + CGFloat(cos(t * 4.0 + .pi)) * 4.0)
            leftKnee = (pelvis + leftFoot) * 0.5 + spineNormal * (waveL * 0.5)
            rightKnee = (pelvis + rightFoot) * 0.5 + spineNormal * (waveR * 0.5)
        }

        var legs = Path()
        // Left leg
        legs.move(to: pelvis - spineNormal * 3.0)
        legs.addLine(to: leftKnee)
        legs.addLine(to: leftFoot)
        legs.addLine(to: leftFoot + CGPoint(x: 4.0, y: 1.0)) // subtle stylish shoe/toe
        // Right leg
        legs.move(to: pelvis + spineNormal * 3.0)
        legs.addLine(to: rightKnee)
        legs.addLine(to: rightFoot)
        legs.addLine(to: rightFoot + CGPoint(x: 4.0, y: 1.0))
        ctx.stroke(legs, with: ink, style: style)

        // 4. Arms (expressive continuous choreography: liquid ribbon waves, disco sky-pump, shades tip)
        let shoulderLeft = shoulder - spineNormal * 5.0
        let shoulderRight = shoulder + spineNormal * 5.0

        var leftHand = CGPoint.zero
        var leftElbow = CGPoint.zero
        var rightHand = CGPoint.zero
        var rightElbow = CGPoint.zero
        var isPointing = false

        if isMoonwalking {
            // Right hand swaggeringly tips sunglasses; left arm loose behind back
            rightElbow = shoulderRight + CGPoint(x: 8.0, y: -4.0)
            rightHand = headCenter + CGPoint(x: 5.0, y: 0.0)
            leftElbow = shoulderLeft + CGPoint(x: -8.0, y: 8.0)
            leftHand = shoulderLeft + CGPoint(x: -12.0, y: 18.0)
        } else if isDiscoStep {
            // Left hand planted on hip, right arm pumping to the sky & pointing at user
            leftElbow = shoulderLeft - CGPoint(x: 8.0, y: -3.0)
            leftHand = pelvis - spineNormal * 4.0
            let discoPump = CGFloat(sin(t * 10.0))
            if discoPump > 0 {
                // Pointing up and outward to the sky
                rightElbow = shoulderRight + CGPoint(x: 9.0, y: -10.0)
                rightHand = shoulderRight + CGPoint(x: 18.0, y: -20.0)
                isPointing = true
            } else {
                // Cross chest rhythm
                rightElbow = shoulderRight + CGPoint(x: 4.0, y: 4.0)
                rightHand = pelvis + CGPoint(x: -3.0, y: 2.0)
            }
        } else {
            // Liquid wave ribbon arms (smoothly cycling sine waves)
            let armWaveL = CGFloat(sin(t * 3.5)) * 14.0
            let armWaveR = CGFloat(cos(t * 3.5)) * 14.0
            leftElbow = shoulderLeft + CGPoint(x: -10.0, y: 6.0 + armWaveL * 0.4)
            leftHand = shoulderLeft + CGPoint(x: -16.0 + armWaveL * 0.6, y: 14.0 + armWaveL)
            rightElbow = shoulderRight + CGPoint(x: 10.0, y: 6.0 + armWaveR * 0.4)
            rightHand = shoulderRight + CGPoint(x: 16.0 + armWaveR * 0.6, y: 14.0 + armWaveR)
        }

        // Reaction overrides (unbothered hand flick)
        if pose.reaction > 0.1 {
            let flick = CGFloat(pose.reactionWave)
            rightElbow = shoulderRight + CGPoint(x: 8.0, y: -3.0)
            rightHand = shoulderRight + CGPoint(x: 16.0 + flick * 0.3, y: -8.0 + flick)
        }

        var arms = Path()
        // Left arm
        arms.move(to: shoulderLeft)
        arms.addLine(to: leftElbow)
        arms.addLine(to: leftHand)
        // Right arm
        arms.move(to: shoulderRight)
        arms.addLine(to: rightElbow)
        arms.addLine(to: rightHand)
        if isPointing {
            arms.addLine(to: rightHand + (rightHand - rightElbow).normalized * 4.0) // pointing finger
        }
        ctx.stroke(arms, with: ink, style: style)

        // 5. Head & Iconic Sunglasses
        let headRect = CGRect(x: headCenter.x - headRadius, y: headCenter.y - headRadius, width: headRadius * 2.0, height: headRadius * 2.0)
        ctx.stroke(Path(ellipseIn: headRect), with: ink, style: style)

        let faceAngle = tiltAngle * 0.4 + (pose.hover != .none ? 0.35 : 0.0)
        func faceOffset(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
            headCenter + CGPoint(x: x, y: y).rotated(by: faceAngle)
        }

        // Sunglasses (slide down slightly when reacting or eye-rolling)
        let isHovering = pose.hover != .none
        let glassesSlide: CGFloat = isHovering ? 2.0 : (pose.reaction > 0.1 ? 2.4 : 0.0)
        let glassesY: CGFloat = -0.5 + glassesSlide

        for x in [-3.3, 3.3] as [CGFloat] {
            let lensRect = CGRect(x: -2.5, y: -1.7, width: 5.0, height: 3.4)
            let lensPath = Path(roundedRect: lensRect, cornerRadius: 1.3)
            let placed = lensPath.applying(
                CGAffineTransform(rotationAngle: CGFloat(faceAngle))
                    .concatenating(CGAffineTransform(translationX: faceOffset(x, glassesY).x, y: faceOffset(x, glassesY).y))
            )
            ctx.fill(placed, with: ink)
        }
        var bridge = Path()
        bridge.move(to: faceOffset(-0.9, glassesY - 0.5))
        bridge.addLine(to: faceOffset(0.9, glassesY - 0.5))
        ctx.stroke(bridge, with: ink, style: StrokeStyle(lineWidth: 1.0, lineCap: .round))

        // Eyes peeking over glasses on hover or click
        if isHovering || pose.reaction > 0.1 {
            let eyeInk = inkAlpha(0.9)
            // Eye-roll: pupil looking up or sideways
            for x in [-3.3, 3.3] as [CGFloat] {
                let pupil = faceOffset(x, -3.2)
                ctx.fill(Path(ellipseIn: CGRect(x: pupil.x - 0.8, y: pupil.y - 0.8, width: 1.6, height: 1.6)), with: eyeInk)
            }
            var brows = Path()
            brows.move(to: faceOffset(-5.0, -4.8))
            brows.addLine(to: faceOffset(-1.8, -4.5))
            brows.move(to: faceOffset(1.8, -4.5))
            brows.addLine(to: faceOffset(5.0, -5.2))
            ctx.stroke(brows, with: eyeInk, style: fineStyle)
        }

        // Smug / confident mouth
        var mouth = Path()
        mouth.move(to: faceOffset(-1.6, 3.5))
        mouth.addQuadCurve(to: faceOffset(3.0, 2.4), control: faceOffset(1.0, 4.8))
        ctx.stroke(mouth, with: ink, style: fineStyle)

        // 6. Speech bubble (softly fades in at peak choreographic moments)
        var currentBubble: String? = nil
        var bubbleOpacity: Double = 0.0

        if pose.hover != .none, let text = pose.hover.bubble {
            currentBubble = text
            bubbleOpacity = min(1.0, pose.hoverEnv * 1.5)
        } else if pose.cling > 0.3 {
            currentBubble = "uh-oh."
            bubbleOpacity = min(1.0, (pose.cling - 0.3) / 0.4)
        } else {
            // Subtly timed ironic lines flowing seamlessly with the dance
            let phrases: [(range: ClosedRange<Double>, text: String)] = [
                (2.0...4.5, "liquid groove."),
                (8.0...10.5, "smooth as butter."),
                (14.0...16.5, "still sitting? watch this."),
                (20.0...22.5, "unbothered.")
            ]
            for phrase in phrases {
                if phrase.range.contains(cyclePhase) {
                    currentBubble = phrase.text
                    let mid = (phrase.range.lowerBound + phrase.range.upperBound) / 2.0
                    let radius = (phrase.range.upperBound - phrase.range.lowerBound) / 2.0
                    let norm = 1.0 - abs(cyclePhase - mid) / radius
                    bubbleOpacity = sin(norm * .pi / 2.0)
                    break
                }
            }
        }

        if let text = currentBubble, bubbleOpacity > 0.05 {
            var bctx = ctx
            bctx.opacity = bubbleOpacity
            let resolved = bctx.resolve(
                Text(text)
                    .font(.system(size: 9.5, weight: .semibold, design: .rounded))
                    .foregroundColor(.primary)
            )
            let textSize = resolved.measure(in: CGSize(width: 170, height: 40))
            let halfW = textSize.width * 0.5
            let halfH = textSize.height * 0.5
            let bubbleCenterX = headCenter.x + 12.0 + halfW
            let bubbleCenterY = headCenter.y - 18.0
            let bubbleCenter = CGPoint(x: bubbleCenterX, y: bubbleCenterY)
            let rectX = bubbleCenterX - halfW - 6.0
            let rectY = bubbleCenterY - halfH - 3.0
            let rectW = textSize.width + 12.0
            let rectH = textSize.height + 6.0
            let capsuleRect = CGRect(x: rectX, y: rectY, width: rectW, height: rectH)
            var bubble = Path(roundedRect: capsuleRect, cornerRadius: capsuleRect.height / 2.0)
            let tailStart = CGPoint(x: capsuleRect.minX + 6.0, y: capsuleRect.maxY)
            bubble.move(to: tailStart)
            bubble.addLine(to: tailStart + (headCenter - tailStart).normalized * 5.0)
            bctx.stroke(bubble, with: .color(Color.primary.opacity(0.50)), style: StrokeStyle(lineWidth: 0.9, lineCap: .round))
            bctx.draw(resolved, at: bubbleCenter)
        }
    }
}

// MARK: - Vector math helpers

fileprivate extension CGPoint {
    static func + (lhs: CGPoint, rhs: CGPoint) -> CGPoint {
        CGPoint(x: lhs.x + rhs.x, y: lhs.y + rhs.y)
    }

    static func - (lhs: CGPoint, rhs: CGPoint) -> CGPoint {
        CGPoint(x: lhs.x - rhs.x, y: lhs.y - rhs.y)
    }

    static func * (lhs: CGPoint, rhs: CGFloat) -> CGPoint {
        CGPoint(x: lhs.x * rhs, y: lhs.y * rhs)
    }

    var length: CGFloat {
        (x * x + y * y).squareRoot()
    }

    var normalized: CGPoint {
        let len = length
        return len > 0.0001 ? CGPoint(x: x / len, y: y / len) : .zero
    }

    func rotated(by radians: Double) -> CGPoint {
        let cosA = CGFloat(cos(radians))
        let sinA = CGFloat(sin(radians))
        return CGPoint(x: x * cosA - y * sinA, y: x * sinA + y * cosA)
    }

    func lerp(_ to: CGPoint, _ t: CGFloat) -> CGPoint {
        CGPoint(x: x + (to.x - x) * t, y: y + (to.y - y) * t)
    }
}
