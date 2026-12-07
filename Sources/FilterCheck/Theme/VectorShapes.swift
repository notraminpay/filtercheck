import FilterCheckCore
import SwiftUI

/// Exact camel silhouette matching FilterCheck.Native Overview & Menu Bar branding.
struct CamelSilhouetteShape: Shape {
    func path(in rect: CGRect) -> Path {
        // Original coordinate space: x in 4...40.5 (w: 36.5), y in 4...28 (h: 24)
        let sx = rect.width / 36.5
        let sy = rect.height / 24.0
        let scale = min(sx, sy)
        let ox = rect.minX + (rect.width - 36.5 * scale) * 0.5 - 4.0 * scale
        let oy = rect.minY + (rect.height - 24.0 * scale) * 0.5 - 4.0 * scale

        func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
            CGPoint(x: ox + x * scale, y: oy + y * scale)
        }

        var path = Path()
        path.move(to: p(4, 20))
        path.addCurve(to: p(7, 13.5), control1: p(4, 16), control2: p(5.5, 14))
        path.addCurve(to: p(13, 8), control1: p(8, 10.5), control2: p(10.5, 8))
        path.addCurve(to: p(17.8, 11), control1: p(15, 8), control2: p(16.5, 9.5))
        path.addCurve(to: p(23.5, 7.5), control1: p(19.2, 9.2), control2: p(21, 7.5))
        path.addCurve(to: p(28.5, 12), control1: p(26, 7.5), control2: p(27.5, 9.5))
        path.addCurve(to: p(33, 6.5), control1: p(30, 11.5), control2: p(31.8, 9.5))
        path.addCurve(to: p(37.5, 4.2), control1: p(33.8, 4.8), control2: p(35.5, 4))
        path.addCurve(to: p(40.5, 6.8), control1: p(39.2, 4.4), control2: p(40.5, 5.5))
        path.addCurve(to: p(37.5, 8.8), control1: p(40.5, 8), control2: p(39.2, 8.8))
        path.addLine(to: p(36.2, 8.8))
        path.addCurve(to: p(31.5, 16.5), control1: p(35.5, 11.5), control2: p(33.8, 14.5))
        path.addLine(to: p(31.2, 26.5))
        path.addCurve(to: p(29.7, 28), control1: p(31.2, 27.3), control2: p(30.5, 28))
        path.addCurve(to: p(28.2, 26.5), control1: p(28.9, 28), control2: p(28.2, 27.3))
        path.addLine(to: p(28.2, 19.5))
        path.addLine(to: p(26, 19.5))
        path.addLine(to: p(25.5, 26.5))
        path.addCurve(to: p(24, 28), control1: p(25.5, 27.3), control2: p(24.8, 28))
        path.addCurve(to: p(22.5, 26.5), control1: p(23.2, 28), control2: p(22.5, 27.3))
        path.addLine(to: p(22.5, 19.5))
        path.addCurve(to: p(13.5, 19.5), control1: p(19.5, 20), control2: p(16, 20))
        path.addLine(to: p(13.5, 26.5))
        path.addCurve(to: p(12, 28), control1: p(13.5, 27.3), control2: p(12.8, 28))
        path.addCurve(to: p(10.5, 26.5), control1: p(11.2, 28), control2: p(10.5, 27.3))
        path.addLine(to: p(10.5, 19.2))
        path.addLine(to: p(8.8, 19.2))
        path.addLine(to: p(8.3, 26.5))
        path.addCurve(to: p(6.8, 28), control1: p(8.3, 27.3), control2: p(7.6, 28))
        path.addCurve(to: p(5.3, 26.5), control1: p(6, 28), control2: p(5.3, 27.3))
        path.addLine(to: p(5.3, 19))
        path.addCurve(to: p(4, 20), control1: p(4.4, 19.2), control2: p(4, 19.6))
        path.closeSubpath()
        return path
    }
}

/// Shared 44×35 coordinate mapper matching the WPF AI Sanctions camel canvas.
private func mapAiCanvasPoint(_ x: CGFloat, _ y: CGFloat, in rect: CGRect) -> CGPoint {
    let sx = rect.width / 44.0
    let sy = rect.height / 35.0
    let scale = min(sx, sy)
    let ox = rect.minX + (rect.width - 44.0 * scale) * 0.5
    let oy = rect.minY + (rect.height - 35.0 * scale) * 0.5
    return CGPoint(x: ox + x * scale, y: oy + y * scale)
}

/// Standing camel positioned in the 44×35 AI Sanctions canvas (Canvas.Top = 6).
struct AiStandingCamelShape: Shape {
    func path(in rect: CGRect) -> Path {
        func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
            mapAiCanvasPoint(x, y + 6.0, in: rect)
        }

        var path = Path()
        path.move(to: p(4, 20))
        path.addCurve(to: p(7, 13.5), control1: p(4, 16), control2: p(5.5, 14))
        path.addCurve(to: p(13, 8), control1: p(8, 10.5), control2: p(10.5, 8))
        path.addCurve(to: p(17.8, 11), control1: p(15, 8), control2: p(16.5, 9.5))
        path.addCurve(to: p(23.5, 7.5), control1: p(19.2, 9.2), control2: p(21, 7.5))
        path.addCurve(to: p(28.5, 12), control1: p(26, 7.5), control2: p(27.5, 9.5))
        path.addCurve(to: p(33, 6.5), control1: p(30, 11.5), control2: p(31.8, 9.5))
        path.addCurve(to: p(37.5, 4.2), control1: p(33.8, 4.8), control2: p(35.5, 4))
        path.addCurve(to: p(40.5, 6.8), control1: p(39.2, 4.4), control2: p(40.5, 5.5))
        path.addCurve(to: p(37.5, 8.8), control1: p(40.5, 8), control2: p(39.2, 8.8))
        path.addLine(to: p(36.2, 8.8))
        path.addCurve(to: p(31.5, 16.5), control1: p(35.5, 11.5), control2: p(33.8, 14.5))
        path.addLine(to: p(31.2, 26.5))
        path.addCurve(to: p(29.7, 28), control1: p(31.2, 27.3), control2: p(30.5, 28))
        path.addCurve(to: p(28.2, 26.5), control1: p(28.9, 28), control2: p(28.2, 27.3))
        path.addLine(to: p(28.2, 19.5))
        path.addLine(to: p(26, 19.5))
        path.addLine(to: p(25.5, 26.5))
        path.addCurve(to: p(24, 28), control1: p(25.5, 27.3), control2: p(24.8, 28))
        path.addCurve(to: p(22.5, 26.5), control1: p(23.2, 28), control2: p(22.5, 27.3))
        path.addLine(to: p(22.5, 19.5))
        path.addCurve(to: p(13.5, 19.5), control1: p(19.5, 20), control2: p(16, 20))
        path.addLine(to: p(13.5, 26.5))
        path.addCurve(to: p(12, 28), control1: p(13.5, 27.3), control2: p(12.8, 28))
        path.addCurve(to: p(10.5, 26.5), control1: p(11.2, 28), control2: p(10.5, 27.3))
        path.addLine(to: p(10.5, 19.2))
        path.addLine(to: p(8.8, 19.2))
        path.addLine(to: p(8.3, 26.5))
        path.addCurve(to: p(6.8, 28), control1: p(8.3, 27.3), control2: p(7.6, 28))
        path.addCurve(to: p(5.3, 26.5), control1: p(6, 28), control2: p(5.3, 27.3))
        path.addLine(to: p(5.3, 19))
        path.addCurve(to: p(4, 20), control1: p(4.4, 19.2), control2: p(4, 19.6))
        path.closeSubpath()
        return path
    }
}

/// Royal gold crown positioned on the standing camel's head in the 44×35 canvas.
struct AiCamelCrownShape: Shape {
    func path(in rect: CGRect) -> Path {
        func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
            mapAiCanvasPoint(x, y, in: rect)
        }

        var path = Path()
        path.move(to: p(33.2, 8.8))
        path.addLine(to: p(32.3, 3.5))
        path.addLine(to: p(35.0, 6.0))
        path.addLine(to: p(37.0, 2.2))
        path.addLine(to: p(39.0, 6.0))
        path.addLine(to: p(41.7, 3.5))
        path.addLine(to: p(40.8, 8.8))
        path.closeSubpath()
        return path
    }
}

/// Folded tucked legs beneath the seated camel in the 44×35 canvas.
struct AiSeatedCamelLegsShape: Shape {
    func path(in rect: CGRect) -> Path {
        func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
            mapAiCanvasPoint(x, y, in: rect)
        }

        var path = Path()
        path.move(to: p(7.5, 25.5))
        path.addQuadCurve(to: p(12.5, 29.5), control: p(5.5, 29.5))
        path.addLine(to: p(20.5, 29.5))
        path.addQuadCurve(to: p(22.0, 27.2), control: p(22.0, 29.5))
        path.addLine(to: p(18.5, 25.5))
        path.closeSubpath()

        path.move(to: p(23.0, 25.5))
        path.addLine(to: p(29.5, 25.5))
        path.addQuadCurve(to: p(33.0, 28.2), control: p(33.0, 25.5))
        path.addQuadCurve(to: p(29.5, 29.5), control: p(33.0, 29.5))
        path.addLine(to: p(21.5, 29.5))
        path.addQuadCurve(to: p(21.5, 27.0), control: p(20.5, 29.5))
        path.closeSubpath()
        return path
    }
}

/// Seated camel body, dual humps, neck & head in the 44×35 canvas.
struct AiSeatedCamelBodyShape: Shape {
    func path(in rect: CGRect) -> Path {
        func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint {
            mapAiCanvasPoint(x, y, in: rect)
        }

        var path = Path()
        path.move(to: p(6.5, 22.5))
        path.addCurve(to: p(4.8, 26.8), control1: p(5.0, 22.8), control2: p(3.8, 24.5))
        path.addCurve(to: p(6.2, 26.2), control1: p(5.3, 27.5), control2: p(6.4, 27.2))
        path.addCurve(to: p(7.2, 24.0), control1: p(5.8, 25.0), control2: p(6.3, 24.2))
        path.addCurve(to: p(20.5, 28.0), control1: p(8.5, 27.4), control2: p(13.5, 28.0))
        path.addCurve(to: p(32.5, 25.5), control1: p(26.0, 28.0), control2: p(30.2, 27.6))
        path.addCurve(to: p(37.8, 14.5), control1: p(35.2, 22.5), control2: p(37.0, 18.2))
        path.addLine(to: p(39.4, 14.5))
        path.addCurve(to: p(42.6, 12.2), control1: p(41.2, 14.5), control2: p(42.6, 13.6))
        path.addCurve(to: p(39.4, 9.4), control1: p(42.6, 10.8), control2: p(41.3, 9.6))
        path.addCurve(to: p(34.4, 12.4), control1: p(37.2, 9.2), control2: p(35.3, 10.2))
        path.addCurve(to: p(30.0, 19.0), control1: p(33.2, 15.8), control2: p(31.6, 18.2))
        path.addCurve(to: p(23.8, 13.5), control1: p(28.8, 16.2), control2: p(26.8, 13.5))
        path.addCurve(to: p(17.5, 17.8), control1: p(21.0, 13.5), control2: p(19.3, 15.5))
        path.addCurve(to: p(12.4, 14.6), control1: p(16.0, 16.5), control2: p(14.7, 14.6))
        path.addCurve(to: p(6.5, 22.5), control1: p(9.2, 14.6), control2: p(6.5, 17.5))
        path.closeSubpath()
        return path
    }
}

/// 240-degree speedometer arc starting at 150° clockwise (matching MainWindow.xaml.cs).
struct SpeedGaugeArcShape: Shape {
    var fraction: Double

    var animatableData: Double {
        get { fraction }
        set { fraction = newValue }
    }

    func path(in rect: CGRect) -> Path {
        let clamped = min(1.0, max(0.0, fraction))
        guard clamped > 0.004 else { return Path() }

        let center = CGPoint(x: rect.midX, y: rect.midY)
        let radius = min(rect.width, rect.height) * 0.5 - 8.0
        let startAngle = Angle.degrees(150.0)
        let endAngle = Angle.degrees(150.0 + clamped * 240.0)

        var path = Path()
        path.addArc(
            center: center,
            radius: radius,
            startAngle: startAngle,
            endAngle: endAngle,
            clockwise: false
        )
        return path
    }
}

struct SparklineStrokeShape: Shape {
    let points: [SparklinePoint]

    func path(in rect: CGRect) -> Path {
        guard points.count >= 2 else { return Path() }
        var path = Path()
        path.move(to: CGPoint(x: points[0].x, y: points[0].y))
        for pt in points.dropFirst() {
            path.addLine(to: CGPoint(x: pt.x, y: pt.y))
        }
        return path
    }
}

struct SparklineFillShape: Shape {
    let points: [SparklinePoint]

    func path(in rect: CGRect) -> Path {
        guard points.count >= 3 else { return Path() }
        var path = Path()
        path.move(to: CGPoint(x: points[0].x, y: points[0].y))
        for pt in points.dropFirst() {
            path.addLine(to: CGPoint(x: pt.x, y: pt.y))
        }
        path.closeSubpath()
        return path
    }
}
