import AppKit

// Weekly icons have a transparent margin. Playback uses each first frame without that margin.
let assets = URL(fileURLWithPath: "Weatherhood/Assets.xcassets")
let source = try Data(contentsOf: assets.appendingPathComponent("WeeklyForecastSprites.imageset/forecast.png"))
let atlas = NSBitmapImageRep(data: source)!
let cell = 28
let glyphs = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: cell, pixelsHigh: 8 * cell,
                              bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                              colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 32)!
for row in 0..<8 {
    for y in 0..<cell {
        for x in 0..<cell {
            var pixel = [Int](repeating: 0, count: 4)
            atlas.getPixel(&pixel, atX: x + 2, y: row * 32 + y + 2)
            glyphs.setPixel(&pixel, atX: x, y: row * cell + y)
        }
    }
}
try glyphs.representation(using: .png, properties: [:])!.write(
    to: assets.appendingPathComponent("PlaybackWeatherGlyphs.imageset/glyphs.png"))
