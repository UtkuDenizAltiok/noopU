import SwiftUI

/// The noopU mark as a vector at every size. Geometry matches Tools/render-brand.swift.
public struct BrandMark: View {
    public var size: CGFloat

    public init(size: CGFloat = 120) {
        self.size = size
    }

    public var body: some View {
        ZStack {
            Circle().fill(LinearGradient(colors: StrandPalette.brandTile,
                                        startPoint: .topLeading, endPoint: .bottomTrailing))
            Path { path in
                let scale = size / 1000
                let point: (CGFloat, CGFloat) -> CGPoint = { CGPoint(x: $0 * scale, y: $1 * scale) }
                path.move(to: point(252, 222))
                path.addLine(to: point(252, 527))
                path.addCurve(to: point(500, 775), control1: point(252, 664), control2: point(363, 775))
                path.addCurve(to: point(748, 527), control1: point(637, 775), control2: point(748, 664))
                path.addLine(to: point(748, 436))
            }
            .stroke(LinearGradient(colors: StrandPalette.brandStroke,
                                   startPoint: .topLeading, endPoint: .bottomTrailing),
                    style: StrokeStyle(lineWidth: size * 0.156, lineCap: .round))
            Circle()
                .fill(StrandPalette.brandPoint)
                .frame(width: size * 0.156, height: size * 0.156)
                .offset(x: size * 0.248, y: -size * 0.278)
        }
        .frame(width: size, height: size)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: "noopU"))
    }
}

#if DEBUG
#Preview("BrandMark — sizes") {
    VStack(spacing: 40) {
        BrandMark(size: 120)
        HStack(spacing: 28) {
            BrandMark(size: 72)
            BrandMark(size: 44)
            BrandMark(size: 28)
        }
    }
    .padding(48)
    .frame(width: 420, height: 460)
    .background(StrandPalette.surfaceBase)
    .preferredColorScheme(.dark)
}
#endif
