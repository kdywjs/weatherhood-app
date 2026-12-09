import SwiftUI

/// Scales the selected pixel artwork to the scene without smoothing its edges.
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

/// Animates small regions of the night plate at its logical pixel scale.
struct CornerShopDetails: View {
    let asset: String
    let active: Bool
    let windy: Bool

    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 12.0, paused: !active)) { timeline in
            Canvas { context, size in
                let time = timeline.date.timeIntervalSinceReferenceDate
                let frame = CGRect(origin: .zero, size: size)
                let pixel = CGSize(width: size.width / 224, height: size.height / 438)
                let plate = context.resolve(
                    Image(asset).resizable().interpolation(.none)
                )
                let wave = round(sin(time * 4.6)) * (windy ? 2 : 1)
                let swing = round(sin(time * 2.9)) * (windy ? 2 : 1)

                func shiftedRegion(_ bounds: CGRect, offset: CGSize) {
                    var copy = context
                    copy.clip(to: Path(bounds))
                    copy.draw(plate, in: frame.offsetBy(dx: offset.width, dy: offset.height))
                }

                shiftedRegion(CGRect(x: size.width * 0.11, y: size.height * 0.518,
                                     width: size.width * 0.585, height: size.height * 0.024),
                              offset: CGSize(width: 0, height: pixel.height * wave))
                shiftedRegion(CGRect(x: size.width * 0.72, y: size.height * 0.465,
                                     width: size.width * 0.132, height: size.height * 0.088),
                              offset: CGSize(width: pixel.width * swing, height: 0))

                let flicker = time.truncatingRemainder(dividingBy: 7)
                if flicker < 0.12 || (flicker > 0.25 && flicker < 0.40) {
                    let window = CGRect(x: size.width * 0.792, y: size.height * 0.605,
                                        width: size.width * 0.14, height: size.height * 0.085)
                    context.fill(Path(window), with: .color(.black.opacity(0.28)),
                                 style: FillStyle(antialiased: false))
                }

                for index in 0..<6 {
                    let phase = (time * 0.48 + Double(index) / 6).truncatingRemainder(dividingBy: 1)
                    let x = size.width * 0.832 - pixel.width * round(9 * phase)
                    let y = size.height * 0.224 - pixel.height * round(26 * phase)
                    let steam = CGRect(x: x, y: y, width: pixel.width * (2 + round(phase * 4)),
                                       height: pixel.height * (1 + round(phase * 2)))
                    context.fill(Path(steam), with: .color(.white.opacity(sin(phase * .pi) * 0.24)),
                                 style: FillStyle(antialiased: false))
                }
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// Mirrors narrow slices of the façade into broken horizontal puddles.
struct WetStreetReflection: View {
    let asset: String

    var body: some View {
        Canvas { context, size in
            let curb = size.height * 0.79
            let plate = context.resolve(Image(asset).resizable().interpolation(.none))
            for row in 0..<28 {
                let distance = CGFloat(row) / 28
                let y = curb + distance * (size.height - curb)
                for column in 0..<3 {
                    let seed = (row * 37 + column * 71) % 103
                    let width = size.width * CGFloat(8 + seed % 19) / 100
                    let x = size.width * CGFloat((column * 32 + seed % 19) - 8) / 100
                    var slice = context
                    slice.opacity = 0.40 - Double(distance) * 0.19
                    slice.clip(to: Path(CGRect(x: x, y: y, width: width,
                                               height: size.height * CGFloat(1 + seed % 3) / 240)))
                    slice.translateBy(x: 0, y: curb * 1.8)
                    slice.scaleBy(x: 1, y: -0.8)
                    slice.draw(plate, in: CGRect(origin: .zero, size: size))
                }
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}
