import SwiftUI

/// One ground texture and one horizon for every sky, precipitation and time of day.
/// Source skies are reframed so their original, inconsistent ground stays behind this layer.
struct PlanetBackground: View {
    let asset: String
    nonisolated static let skyHeightScale: CGFloat = 1.30

    private var groundLight: Color {
        if asset.hasPrefix("PlanetNight") {
            if asset.hasSuffix("Clear") { return Color(red: 0.36, green: 0.35, blue: 0.60) }
            if asset.hasSuffix("Clouds") { return Color(red: 0.30, green: 0.31, blue: 0.49) }
            return Color(red: 0.26, green: 0.28, blue: 0.42)
        }
        if asset.hasSuffix("Clouds") { return Color(red: 0.88, green: 0.91, blue: 0.98) }
        if asset.hasSuffix("Overcast") { return Color(red: 0.76, green: 0.81, blue: 0.92) }
        return .white
    }

    var body: some View {
        GeometryReader { geometry in
            ZStack(alignment: .top) {
                Image(asset).resizable()
                    .frame(width: geometry.size.width,
                           height: geometry.size.height * Self.skyHeightScale)
                Image("PlanetGround").resizable()
                    .frame(width: geometry.size.width, height: geometry.size.height)
                    .colorMultiply(groundLight)
                    .clipShape(PlanetHorizon())
            }
            .frame(width: geometry.size.width, height: geometry.size.height, alignment: .top)
            .clipped()
        }
        .accessibilityHidden(true)
    }
}

/// Normalized, immutable curve also trims extraction fringe above the ground layer.
private struct PlanetHorizon: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.minX, y: rect.minY + rect.height * 0.69))
        path.addQuadCurve(to: CGPoint(x: rect.maxX, y: rect.minY + rect.height * 0.69),
                          control: CGPoint(x: rect.midX, y: rect.minY + rect.height * 0.658))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
        path.addLine(to: CGPoint(x: rect.minX, y: rect.maxY))
        path.closeSubpath()
        return path
    }
}
