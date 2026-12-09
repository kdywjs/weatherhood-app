import AppKit

// Run from the app root. Keep the first frame of each weekly icon, including its original outline.
let assets = URL(fileURLWithPath: "Weatherhood/Assets.xcassets")
let source = try Data(contentsOf: assets.appendingPathComponent("WeeklyForecastSprites.imageset/forecast.png"))
let atlas = NSBitmapImageRep(data: source)!
let cell = 28
let glyphs = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: cell, pixelsHigh: 8 * cell,
                              bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                              colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 32)!
glyphs.bitmapData!.initialize(repeating: 0, count: glyphs.bytesPerRow * glyphs.pixelsHigh)
for y in 0..<32 {
    for x in 0..<32 {
        var backing = [Int](repeating: 0, count: 4)
        // The "missing" frame is the bare disc except for its central two-pixel-high dash.
        let underDash = (12..<20).contains(x) && (15...16).contains(y)
        atlas.getPixel(&backing, atX: underDash ? 11 : x, y: 8 * 32 + y)
        for row in 0..<8 {
            var pixel = [Int](repeating: 0, count: 4)
            atlas.getPixel(&pixel, atX: x, y: row * 32 + y)
            // The two moon frames use a darker fill on the same disc.
            guard pixel != backing, pixel != [57, 57, 85, 255] else { continue }
            precondition((2..<30).contains(x) && (2..<30).contains(y))
            glyphs.setPixel(&pixel, atX: x - 2, y: row * cell + y - 2)
        }
    }
}
try glyphs.representation(using: .png, properties: [:])!.write(
    to: assets.appendingPathComponent("PlaybackWeatherGlyphs.imageset/glyphs.png"))
