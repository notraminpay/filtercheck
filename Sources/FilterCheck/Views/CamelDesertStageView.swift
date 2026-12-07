import FilterCheckCore
import SwiftUI

/// 120Hz ProMotion Metal-backed SwiftUI Canvas rendering the scenic desert track
/// and articulated camel (resting sitting pose vs. speed-reactive 4-leg running gait).
/// Completely pauses rendering (0% CPU/GPU) whenever the user is off the Speed Test page.
struct CamelDesertStageView: View {
    @Environment(\.fluent) private var fluent
    let isRunning: Bool
    let phase: SpeedTestPhase
    let currentMbps: Double

    @State private var animState = CamelAnimationClock()

    var body: some View {
        ZStack {
            LinearGradient(
                colors: [
                    Color(argbHex: "#22FFB900"),
                    Color(argbHex: "#14D96B00"),
                    Color(argbHex: "#30D98A2B")
                ],
                startPoint: .top,
                endPoint: .bottom
            )

            TimelineView(.animation) { timeline in
                let sample = animState.advance(
                    to: timeline.date.timeIntervalSinceReferenceDate,
                    isRunning: isRunning,
                    phase: phase,
                    mbps: currentMbps
                )

                Canvas { ctx, size in
                    drawSun(in: &ctx, size: size)
                    drawDunes(in: &ctx, size: size)
                    drawTrailPebbles(in: &ctx, size: size, scrollX: sample.groundScrollX)

                    let camelLeft = max(24.0, (size.width - 116.0) * 0.5)
                    let camelTop: CGFloat = 16.0

                    if sample.isRunning {
                        drawSpeedLines(in: &ctx, left: max(8, camelLeft - 96), scrollX: sample.groundScrollX, speedFactor: sample.speedFactor)
                        drawDustPuffs(in: &ctx, left: camelLeft - 4, gaitPhase: sample.gaitPhase, speedFactor: sample.speedFactor)
                    }

                    // Ground shadow beneath camel
                    let shadowRect = CGRect(x: camelLeft + 16, y: camelTop + 80, width: 76, height: 10)
                    ctx.fill(Path(ellipseIn: shadowRect), with: .color(Color(argbHex: "#2E000000")))

                    if sample.isRunning {
                        drawRunningCamel(in: &ctx, origin: CGPoint(x: camelLeft, y: camelTop), sample: sample)
                    } else {
                        drawSittingCamel(in: &ctx, origin: CGPoint(x: camelLeft, y: camelTop), breathY: sample.breathY)
                    }
                }
            }
        }
        .frame(height: 118)
        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .strokeBorder(fluent.cardStroke, lineWidth: 1)
        )
    }

    private func drawSun(in ctx: inout GraphicsContext, size: CGSize) {
        let glowCenter = CGPoint(x: size.width - 73, y: 41)
        let glowRect = CGRect(x: glowCenter.x - 29, y: glowCenter.y - 29, width: 58, height: 58)
        ctx.fill(
            Path(ellipseIn: glowRect),
            with: .radialGradient(
                Gradient(colors: [Color(argbHex: "#38FFB900"), Color(argbHex: "#00FFB900")]),
                center: glowCenter,
                startRadius: 0,
                endRadius: 29
            )
        )
        let coreRect = CGRect(x: glowCenter.x - 11, y: glowCenter.y - 11, width: 22, height: 22)
        ctx.fill(Path(ellipseIn: coreRect), with: .color(Color(argbHex: "#88FFB900")))
    }

    private func drawDunes(in ctx: inout GraphicsContext, size: CGSize) {
        let w = max(size.width, 1120)

        var farDune = Path()
        farDune.move(to: CGPoint(x: 0, y: 118))
        farDune.addQuadCurve(to: CGPoint(x: 260, y: 102), control: CGPoint(x: 120, y: 82))
        farDune.addQuadCurve(to: CGPoint(x: 540, y: 94), control: CGPoint(x: 400, y: 122))
        farDune.addQuadCurve(to: CGPoint(x: 840, y: 106), control: CGPoint(x: 690, y: 66))
        farDune.addQuadCurve(to: CGPoint(x: w, y: 96), control: CGPoint(x: 980, y: 126))
        farDune.addLine(to: CGPoint(x: w, y: 123))
        farDune.addLine(to: CGPoint(x: 0, y: 123))
        farDune.closeSubpath()
        ctx.fill(farDune, with: .color(Color(argbHex: "#24D98A2B")))

        var nearSand = Path()
        nearSand.move(to: CGPoint(x: 0, y: 120))
        nearSand.addQuadCurve(to: CGPoint(x: 380, y: 108), control: CGPoint(x: 180, y: 100))
        nearSand.addQuadCurve(to: CGPoint(x: 780, y: 104), control: CGPoint(x: 580, y: 116))
        nearSand.addQuadCurve(to: CGPoint(x: w, y: 110), control: CGPoint(x: 960, y: 96))
        nearSand.addLine(to: CGPoint(x: w, y: 126))
        nearSand.addLine(to: CGPoint(x: 0, y: 126))
        nearSand.closeSubpath()
        ctx.fill(nearSand, with: .color(Color(argbHex: "#3CD98A2B")))
    }

    private func drawTrailPebbles(in ctx: inout GraphicsContext, size: CGSize, scrollX: CGFloat) {
        let pebbles: [(CGFloat, CGFloat, CGFloat, CGFloat, String)] = [
            (20, 104, 28, 3, "#55D96B00"),
            (110, 109, 16, 2.5, "#44D96B00"),
            (195, 103, 34, 3, "#55D96B00"),
            (290, 108, 22, 2.5, "#44D96B00"),
            (390, 104, 30, 3, "#55D96B00"),
            (485, 109, 18, 2.5, "#44D96B00"),
            (575, 103, 32, 3, "#55D96B00"),
            (680, 108, 24, 2.5, "#44D96B00"),
            (780, 104, 28, 3, "#55D96B00"),
            (885, 109, 16, 2.5, "#44D96B00"),
            (975, 103, 34, 3, "#55D96B00"),
            (1080, 108, 22, 2.5, "#44D96B00")
        ]
        for (x, y, w, h, hex) in pebbles {
            let rect = CGRect(x: x + scrollX, y: y, width: w, height: h)
            guard rect.maxX >= 0 && rect.minX <= size.width else { continue }
            ctx.fill(Path(roundedRect: rect, cornerRadius: h * 0.5), with: .color(Color(argbHex: hex)))
        }
    }

    private func drawSpeedLines(in ctx: inout GraphicsContext, left: CGFloat, scrollX: CGFloat, speedFactor: Double) {
        let opacity = min(0.85, max(0.0, (speedFactor - 0.18) * 1.15))
        guard opacity > 0.01 else { return }
        let shift = (scrollX * 0.45).truncatingRemainder(dividingBy: 36)

        var l1 = Path()
        l1.move(to: CGPoint(x: left + 10 + shift, y: 34))
        l1.addLine(to: CGPoint(x: left + 62 + shift, y: 34))
        ctx.stroke(l1, with: .color(fluent.accent.opacity(0.55 * opacity)), style: StrokeStyle(lineWidth: 2, lineCap: .round))

        let shift2 = (shift - 14).truncatingRemainder(dividingBy: 36)
        var l2 = Path()
        l2.move(to: CGPoint(x: left + 26 + shift2, y: 52))
        l2.addLine(to: CGPoint(x: left + 84 + shift2, y: 52))
        ctx.stroke(l2, with: .color(fluent.orange.opacity(0.45 * opacity)), style: StrokeStyle(lineWidth: 1.8, lineCap: .round))

        let shift3 = (shift - 24).truncatingRemainder(dividingBy: 36)
        var l3 = Path()
        l3.move(to: CGPoint(x: left + 8 + shift3, y: 68))
        l3.addLine(to: CGPoint(x: left + 54 + shift3, y: 68))
        ctx.stroke(l3, with: .color(fluent.accent.opacity(0.35 * opacity)), style: StrokeStyle(lineWidth: 1.6, lineCap: .round))
    }

    private func drawDustPuffs(in ctx: inout GraphicsContext, left: CGFloat, gaitPhase: Double, speedFactor: Double) {
        let opacity = min(0.92, max(0.0, 0.28 + speedFactor * 0.65))
        let twoPi = Double.pi * 2.0
        let p1 = (gaitPhase * 0.6).truncatingRemainder(dividingBy: twoPi)
        let p2 = (p1 + 2.1).truncatingRemainder(dividingBy: twoPi)
        let p3 = (p1 + 4.2).truncatingRemainder(dividingBy: twoPi)

        let r1 = CGRect(x: left - 4 - (p1 / twoPi) * 22, y: 90 - sin(p1) * 5, width: 11, height: 7)
        let r2 = CGRect(x: left - 16 - (p2 / twoPi) * 26, y: 87 - sin(p2) * 6, width: 15, height: 9)
        let r3 = CGRect(x: left - 24 - (p3 / twoPi) * 24, y: 93, width: 9, height: 6)

        ctx.fill(Path(ellipseIn: r1), with: .color(Color(argbHex: "#77D98A2B").opacity(opacity)))
        ctx.fill(Path(ellipseIn: r2), with: .color(Color(argbHex: "#55D98A2B").opacity(opacity)))
        ctx.fill(Path(ellipseIn: r3), with: .color(Color(argbHex: "#66D98A2B").opacity(opacity)))
    }

    private func drawSittingCamel(in ctx: inout GraphicsContext, origin: CGPoint, breathY: CGFloat) {
        var sub = ctx
        sub.translateBy(x: origin.x, y: origin.y + breathY)

        let darkOrange = Color(argbHex: "#B85C00")
        let bodyColor = fluent.orange

        // Folded legs
        var backLeg = Path()
        backLeg.move(to: CGPoint(x: 22, y: 74))
        backLeg.addQuadCurve(to: CGPoint(x: 34, y: 83), control: CGPoint(x: 18, y: 83))
        backLeg.addLine(to: CGPoint(x: 52, y: 83))
        backLeg.addQuadCurve(to: CGPoint(x: 56, y: 78), control: CGPoint(x: 56, y: 83))
        backLeg.addLine(to: CGPoint(x: 48, y: 74))
        backLeg.closeSubpath()
        sub.fill(backLeg, with: .color(darkOrange))

        var frontLeg = Path()
        frontLeg.move(to: CGPoint(x: 60, y: 74))
        frontLeg.addLine(to: CGPoint(x: 74, y: 74))
        frontLeg.addQuadCurve(to: CGPoint(x: 82, y: 80), control: CGPoint(x: 82, y: 74))
        frontLeg.addQuadCurve(to: CGPoint(x: 74, y: 83), control: CGPoint(x: 82, y: 83))
        frontLeg.addLine(to: CGPoint(x: 56, y: 83))
        frontLeg.addQuadCurve(to: CGPoint(x: 56, y: 77), control: CGPoint(x: 54, y: 83))
        frontLeg.closeSubpath()
        sub.fill(frontLeg, with: .color(darkOrange))

        // Tail
        var tail = Path()
        tail.move(to: CGPoint(x: 20, y: 62))
        tail.addQuadCurve(to: CGPoint(x: 14, y: 76), control: CGPoint(x: 11, y: 68))
        sub.stroke(tail, with: .color(darkOrange), style: StrokeStyle(lineWidth: 2.6, lineCap: .round))

        // Sitting body + dual humps + neck/head
        var body = Path()
        body.move(to: CGPoint(x: 19, y: 65))
        body.addCurve(to: CGPoint(x: 34, y: 46), control1: CGPoint(x: 19, y: 53), control2: CGPoint(x: 26, y: 46))
        body.addCurve(to: CGPoint(x: 47, y: 54), control1: CGPoint(x: 40, y: 46), control2: CGPoint(x: 43, y: 51))
        body.addCurve(to: CGPoint(x: 63, y: 43), control1: CGPoint(x: 52, y: 48), control2: CGPoint(x: 56, y: 43))
        body.addCurve(to: CGPoint(x: 79, y: 57), control1: CGPoint(x: 71, y: 43), control2: CGPoint(x: 76, y: 50))
        body.addCurve(to: CGPoint(x: 90, y: 39), control1: CGPoint(x: 83, y: 55), control2: CGPoint(x: 87, y: 48))
        body.addCurve(to: CGPoint(x: 103, y: 31), control1: CGPoint(x: 92, y: 33), control2: CGPoint(x: 97, y: 30))
        body.addCurve(to: CGPoint(x: 111, y: 39), control1: CGPoint(x: 108, y: 32), control2: CGPoint(x: 111, y: 35))
        body.addCurve(to: CGPoint(x: 102, y: 45), control1: CGPoint(x: 111, y: 43), control2: CGPoint(x: 107, y: 45))
        body.addLine(to: CGPoint(x: 98, y: 45))
        body.addCurve(to: CGPoint(x: 84, y: 74), control1: CGPoint(x: 96, y: 55), control2: CGPoint(x: 91, y: 66))
        body.addCurve(to: CGPoint(x: 54, y: 80), control1: CGPoint(x: 78, y: 79), control2: CGPoint(x: 68, y: 80))
        body.addCurve(to: CGPoint(x: 19, y: 65), control1: CGPoint(x: 37, y: 80), control2: CGPoint(x: 23, y: 79))
        body.closeSubpath()
        sub.fill(body, with: .color(bodyColor))

        // Subtle hump highlights
        var hl = Path()
        hl.move(to: CGPoint(x: 30, y: 52))
        hl.addCurve(to: CGPoint(x: 40, y: 52), control1: CGPoint(x: 33, y: 48), control2: CGPoint(x: 37, y: 48))
        hl.move(to: CGPoint(x: 58, y: 49))
        hl.addCurve(to: CGPoint(x: 69, y: 50), control1: CGPoint(x: 61, y: 45), control2: CGPoint(x: 66, y: 45))
        sub.stroke(hl, with: .color(Color.white.opacity(0.24)), style: StrokeStyle(lineWidth: 2, lineCap: .round))

        // Eye & Ear
        sub.fill(Path(ellipseIn: CGRect(x: 101, y: 34.5, width: 3.5, height: 3.5)), with: .color(Color(argbHex: "#2A1800")))
        var ear = Path()
        ear.move(to: CGPoint(x: 93, y: 31))
        ear.addLine(to: CGPoint(x: 96, y: 26))
        ear.addLine(to: CGPoint(x: 98.5, y: 31))
        ear.closeSubpath()
        sub.fill(ear, with: .color(darkOrange))
    }

    private func drawRunningCamel(in ctx: inout GraphicsContext, origin: CGPoint, sample: CamelFrameSample) {
        var sub = ctx
        sub.translateBy(x: origin.x, y: origin.y + sample.bounceY)
        sub.translateBy(x: 58, y: 52)
        sub.rotate(by: .degrees(sample.tiltDeg))
        sub.translateBy(x: -58, y: -52)

        let farLegColor = Color(argbHex: "#A85200")
        let darkOrange = Color(argbHex: "#B85C00")
        let bodyColor = fluent.orange

        // Far legs
        drawLeg(in: sub, xTop: 28, yTop: 54, width: 7, pivot: CGPoint(x: 31.5, y: 54), angleDeg: sample.legBackFarDeg, color: farLegColor)
        drawLeg(in: sub, xTop: 68, yTop: 54, width: 7, pivot: CGPoint(x: 71.5, y: 54), angleDeg: sample.legFrontFarDeg, color: farLegColor)

        // Flowing Tail
        var tailCtx = sub
        tailCtx.translateBy(x: 20, y: 44)
        tailCtx.rotate(by: .degrees(sample.tailDeg))
        tailCtx.translateBy(x: -20, y: -44)
        var tail = Path()
        tail.move(to: CGPoint(x: 20, y: 44))
        tail.addQuadCurve(to: CGPoint(x: 6, y: 54), control: CGPoint(x: 9, y: 46))
        tailCtx.stroke(tail, with: .color(darkOrange), style: StrokeStyle(lineWidth: 2.8, lineCap: .round))

        // Torso + Dual Humps
        var torso = Path()
        torso.move(to: CGPoint(x: 19, y: 46))
        torso.addCurve(to: CGPoint(x: 35, y: 26), control1: CGPoint(x: 19, y: 34), control2: CGPoint(x: 26, y: 26))
        torso.addCurve(to: CGPoint(x: 48, y: 35), control1: CGPoint(x: 41, y: 26), control2: CGPoint(x: 44, y: 31))
        torso.addCurve(to: CGPoint(x: 65, y: 23), control1: CGPoint(x: 53, y: 29), control2: CGPoint(x: 58, y: 23))
        torso.addCurve(to: CGPoint(x: 82, y: 39), control1: CGPoint(x: 73, y: 23), control2: CGPoint(x: 79, y: 31))
        torso.addLine(to: CGPoint(x: 83, y: 55))
        torso.addCurve(to: CGPoint(x: 50, y: 61), control1: CGPoint(x: 74, y: 60), control2: CGPoint(x: 62, y: 61))
        torso.addCurve(to: CGPoint(x: 19, y: 46), control1: CGPoint(x: 36, y: 61), control2: CGPoint(x: 23, y: 58))
        torso.closeSubpath()
        sub.fill(torso, with: .color(bodyColor))

        // Articulated Neck & Head
        var headCtx = sub
        headCtx.translateBy(x: 80, y: 44)
        headCtx.rotate(by: .degrees(sample.headDeg))
        headCtx.translateBy(x: -80, y: -44)

        var neck = Path()
        neck.move(to: CGPoint(x: 76, y: 42))
        neck.addCurve(to: CGPoint(x: 93, y: 19), control1: CGPoint(x: 83, y: 39), control2: CGPoint(x: 89, y: 29))
        neck.addCurve(to: CGPoint(x: 106, y: 11), control1: CGPoint(x: 95, y: 13), control2: CGPoint(x: 100, y: 10))
        neck.addCurve(to: CGPoint(x: 114, y: 19), control1: CGPoint(x: 111, y: 12), control2: CGPoint(x: 114, y: 15))
        neck.addCurve(to: CGPoint(x: 105, y: 25), control1: CGPoint(x: 114, y: 23), control2: CGPoint(x: 110, y: 25))
        neck.addLine(to: CGPoint(x: 101, y: 25))
        neck.addCurve(to: CGPoint(x: 83, y: 55), control1: CGPoint(x: 99, y: 36), control2: CGPoint(x: 93, y: 48))
        neck.addLine(to: CGPoint(x: 76, y: 50))
        neck.closeSubpath()
        headCtx.fill(neck, with: .color(bodyColor))
        headCtx.fill(Path(ellipseIn: CGRect(x: 104, y: 14.5, width: 3.6, height: 3.6)), with: .color(Color(argbHex: "#2A1800")))

        var ear = Path()
        ear.move(to: CGPoint(x: 96, y: 11))
        ear.addLine(to: CGPoint(x: 99, y: 6))
        ear.addLine(to: CGPoint(x: 101.5, y: 11))
        ear.closeSubpath()
        headCtx.fill(ear, with: .color(darkOrange))

        // Near legs
        drawLeg(in: sub, xTop: 22, yTop: 52, width: 7.5, pivot: CGPoint(x: 26, y: 52), angleDeg: sample.legBackNearDeg, color: bodyColor)
        drawLeg(in: sub, xTop: 73, yTop: 52, width: 7.5, pivot: CGPoint(x: 77, y: 52), angleDeg: sample.legFrontNearDeg, color: bodyColor)
    }

    private func drawLeg(
        in ctx: GraphicsContext,
        xTop: CGFloat,
        yTop: CGFloat,
        width: CGFloat,
        pivot: CGPoint,
        angleDeg: Double,
        color: Color
    ) {
        var legCtx = ctx
        legCtx.translateBy(x: pivot.x, y: pivot.y)
        legCtx.rotate(by: .degrees(angleDeg))
        legCtx.translateBy(x: -pivot.x, y: -pivot.y)

        var p = Path()
        p.move(to: CGPoint(x: xTop, y: yTop))
        p.addLine(to: CGPoint(x: xTop + width, y: yTop))
        p.addLine(to: CGPoint(x: xTop + width - 1.5, y: 83))
        p.addQuadCurve(to: CGPoint(x: xTop + width * 0.4, y: 86), control: CGPoint(x: xTop + width - 2, y: 86))
        p.addQuadCurve(to: CGPoint(x: xTop + 0.5, y: 83), control: CGPoint(x: xTop + 0.5, y: 86))
        p.closeSubpath()
        legCtx.fill(p, with: .color(color))
    }
}

private struct CamelFrameSample {
    let isRunning: Bool
    let breathY: CGFloat
    let gaitPhase: Double
    let groundScrollX: CGFloat
    let speedFactor: Double
    let legFrontNearDeg: Double
    let legBackNearDeg: Double
    let legFrontFarDeg: Double
    let legBackFarDeg: Double
    let bounceY: CGFloat
    let tiltDeg: Double
    let headDeg: Double
    let tailDeg: Double
}

@MainActor
private final class CamelAnimationClock {
    private var lastTime: TimeInterval?
    private var gaitPhase: Double = 0
    private var groundScrollX: Double = 0
    private var smoothedMbps: Double = 0

    func advance(to now: TimeInterval, isRunning: Bool, phase: SpeedTestPhase, mbps: Double) -> CamelFrameSample {
        let dt: Double
        if let lastTime {
            dt = min(0.06, max(0.001, now - lastTime))
        } else {
            dt = 0.016
        }
        lastTime = now

        let diff = mbps - smoothedMbps
        if abs(diff) > 0.02 {
            smoothedMbps += diff * min(1.0, dt * 11.0)
        } else {
            smoothedMbps = mbps
        }

        if !isRunning {
            return CamelFrameSample(
                isRunning: false,
                breathY: CGFloat(sin(now * 2.4) * 1.4),
                gaitPhase: gaitPhase,
                groundScrollX: CGFloat(groundScrollX),
                speedFactor: 0,
                legFrontNearDeg: 0,
                legBackNearDeg: 0,
                legFrontFarDeg: 0,
                legBackFarDeg: 0,
                bounceY: 0,
                tiltDeg: 0,
                headDeg: 0,
                tailDeg: 0
            )
        }

        let speedFactor: Double = (phase == .download || phase == .upload)
            ? min(1.35, max(0.08, smoothedMbps / 120.0))
            : 0.15

        let gaitFreq = 6.2 + speedFactor * 12.5
        let strideAmp = 18.0 + speedFactor * 16.0
        let bounceAmp = 2.0 + speedFactor * 4.0
        let groundSpeedPx = 65.0 + speedFactor * 260.0

        gaitPhase += dt * gaitFreq
        groundScrollX -= dt * groundSpeedPx
        if groundScrollX <= -370.0 {
            groundScrollX += 370.0
        }

        let nearSwing = sin(gaitPhase) * strideAmp
        let farSwing = sin(gaitPhase + .pi) * strideAmp
        let slightOffset = sin(gaitPhase - 0.35) * (strideAmp * 0.92)
        let farOffset = sin(gaitPhase + .pi - 0.35) * (strideAmp * 0.92)

        return CamelFrameSample(
            isRunning: true,
            breathY: 0,
            gaitPhase: gaitPhase,
            groundScrollX: CGFloat(groundScrollX),
            speedFactor: speedFactor,
            legFrontNearDeg: nearSwing,
            legBackNearDeg: slightOffset,
            legFrontFarDeg: farSwing,
            legBackFarDeg: farOffset,
            bounceY: CGFloat(-abs(sin(gaitPhase)) * bounceAmp),
            tiltDeg: speedFactor * 3.8 + cos(gaitPhase) * 1.6,
            headDeg: sin(gaitPhase - 0.6) * (3.5 + speedFactor * 3.0),
            tailDeg: -8.0 - speedFactor * 16.0 + sin(gaitPhase * 1.5) * 9.0
        )
    }
}
