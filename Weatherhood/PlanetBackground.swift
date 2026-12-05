import SwiftUI

/// All pixel plates share the same 224 × 438 grid, horizon and crater coordinates.
/// Stars and falling precipitation are exclusively animated by SpriteKit.
struct PlanetBackground: View {
    let asset: String
    nonisolated static let skyHeightScale: CGFloat = 1

    var body: some View {
        GeometryReader { geometry in
            Image(asset)
                .resizable()
                .interpolation(.none)
                .frame(width: geometry.size.width, height: geometry.size.height)
                .clipped()
        }
        .accessibilityHidden(true)
    }
}
