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
