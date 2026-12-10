import SwiftUI
import SpriteKit

/// Sky and precipitation effects only; rates and ground placement are visual demo values.
struct RainBackground: UIViewRepresentable {
    var active: Bool
    var rain: RainPreviewLevel = .moderate
    var wind: WindPreviewLevel = .light
    var effects: WeatherEffectConfiguration? = nil
    var showsPlanetStars = true

    func makeUIView(context: Context) -> SKView {
        let view = SKView()
        view.backgroundColor = .clear
        view.allowsTransparency = true
        view.isUserInteractionEnabled = false
        view.preferredFramesPerSecond = 30
        let scene = RainParticleScene(size: CGSize(width: 390, height: 844))
        scene.scaleMode = .resizeFill
        if effects == nil { scene.configure(rain: rain, wind: wind) }
        scene.configureAtmosphere(effects, showsPlanetStars: showsPlanetStars)
        view.presentScene(scene)
        view.isPaused = !active
        return view
    }

    func updateUIView(_ view: SKView, context: Context) {
        if effects == nil { (view.scene as? RainParticleScene)?.configure(rain: rain, wind: wind) }
        (view.scene as? RainParticleScene)?.configureAtmosphere(effects, showsPlanetStars: showsPlanetStars)
        view.isPaused = !active
    }

    static func dismantleUIView(_ view: SKView, coordinator: ()) {
        view.isPaused = true
        view.presentScene(nil)
    }
}

private final class RainParticleScene: SKScene {
    private let distantRain = SKEmitterNode()
    private let nearbyRain = SKEmitterNode()
    private let ripples = SKEmitterNode()
    private let groundSpray = SKEmitterNode()
    private let foregroundRain = SKNode()
    private let snow = SKEmitterNode()
    private let distantSnow = SKEmitterNode()
    private let foregroundSnow = SKEmitterNode()
    private let windDust = SKEmitterNode()
    private let atmosphere = SKNode()
    private let stars = SKNode()
    private var effects: WeatherEffectConfiguration?
    private var baseDistantRate: CGFloat = 0
    private var baseNearbyRate: CGFloat = 0
    private var rainFactor: CGFloat { effects?.rainFactor ?? 1 }
    private var streakTexture: SKTexture?
    private var lastFrameTime: TimeInterval?
    private var spawnCredit: Double = 0
    private var particlesConfigured = false
    private var rainLevel: RainPreviewLevel = .moderate
    private var windLevel: WindPreviewLevel = .light
    private var showsPlanetStars = true

    func configureAtmosphere(_ newValue: WeatherEffectConfiguration?, showsPlanetStars: Bool) {
        guard effects != newValue || self.showsPlanetStars != showsPlanetStars else { return }
        self.showsPlanetStars = showsPlanetStars
        let resetParticles = effects?.rain != newValue?.rain || effects?.wind != newValue?.wind
            || effects?.precipitation != newValue?.precipitation
        effects = newValue
        if let newValue { rainLevel = newValue.rain; windLevel = newValue.wind }
        if resetParticles {
            foregroundRain.removeAllChildren()
            spawnCredit = 0
            layoutParticles()
        }
        layoutAtmosphere()
    }
    func configure(rain: RainPreviewLevel, wind: WindPreviewLevel) {
        guard rain != rainLevel || wind != windLevel else { return }
        rainLevel = rain
        windLevel = wind
        layoutParticles()
        if rain == .none {
            foregroundRain.removeAllChildren()
            spawnCredit = 0
            ripples.resetSimulation()
            groundSpray.resetSimulation()
        }
    }

    override init(size: CGSize) {
        super.init(size: size)
        backgroundColor = .clear
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let streak = SKTexture(image: UIGraphicsImageRenderer(size: CGSize(width: 8, height: 32), format: format).image { renderer in
            let canvas = renderer.cgContext
            canvas.setShouldAntialias(false)
            // A cool dark edge reads on the sky; a pale center reads on brick and night plates.
            canvas.setFillColor(UIColor(red: 0.22, green: 0.24, blue: 0.40, alpha: 0.82).cgColor)
            canvas.fill(CGRect(x: 0, y: 3, width: 7, height: 26))
            canvas.fill(CGRect(x: 2, y: 0, width: 4, height: 32))
            canvas.setFillColor(UIColor(red: 0.72, green: 0.88, blue: 0.95, alpha: 0.98).cgColor)
            canvas.fill(CGRect(x: 3, y: 3, width: 4, height: 23))
            canvas.fill(CGRect(x: 3, y: 26, width: 2, height: 4))
        })
        streak.filteringMode = .nearest
        streakTexture = streak
        configureRain(distantRain, texture: streak, speed: 330, scale: 0.68, alpha: 0.52)
        configureRain(nearbyRain, texture: streak, speed: 570, scale: 1, alpha: 0.81)
        foregroundRain.zPosition = 2
        addChild(foregroundRain)

        let ripple = SKTexture(image: UIGraphicsImageRenderer(size: CGSize(width: 32, height: 12), format: format).image { renderer in
            let canvas = renderer.cgContext
            canvas.setShouldAntialias(false)
            canvas.setFillColor(UIColor(red: 0.82, green: 0.92, blue: 0.94, alpha: 1).cgColor)
            for y in [2, 8] { canvas.fill(CGRect(x: 8, y: y, width: 16, height: 2)) }
            for x in [3, 24] {
                for y in [4, 6] { canvas.fill(CGRect(x: x, y: y, width: 5, height: 2)) }
            }
        })
        ripple.filteringMode = .nearest
        ripples.particleTexture = ripple
        ripples.particleLifetime = 0.65
        ripples.particleScale = 0.30
        ripples.particleScaleSpeed = 1.25
        ripples.particleAlpha = 0.38
        ripples.particleAlphaSpeed = -0.58
        addChild(ripples)
        let splash = SKTexture(image: UIGraphicsImageRenderer(size: CGSize(width: 4, height: 4), format: format).image { renderer in
            renderer.cgContext.setFillColor(UIColor.white.cgColor)
            renderer.fill(CGRect(x: 0, y: 0, width: 2, height: 2))
            renderer.fill(CGRect(x: 2, y: 2, width: 2, height: 2))
        })
        splash.filteringMode = .nearest
        groundSpray.particleTexture = splash
        groundSpray.emissionAngle = .pi / 2
        groundSpray.emissionAngleRange = .pi * 0.7
        groundSpray.particleSpeed = 42
        groundSpray.particleSpeedRange = 24
        groundSpray.yAcceleration = -220
        groundSpray.particleLifetime = 0.35
        groundSpray.particleScale = 0.45
        groundSpray.particleAlpha = 0.4
        groundSpray.particleAlphaSpeed = -1.1
        addChild(groundSpray)
        let flake = SKTexture(image: UIGraphicsImageRenderer(size: CGSize(width: 8, height: 8), format: format).image { renderer in
            renderer.cgContext.setShouldAntialias(false)
            UIColor.white.withAlphaComponent(0.9).setFill()
            renderer.cgContext.fill(CGRect(x: 3, y: 0, width: 2, height: 8))
            renderer.cgContext.fill(CGRect(x: 0, y: 3, width: 8, height: 2))
            renderer.cgContext.fill(CGRect(x: 2, y: 2, width: 4, height: 4))
        })
        flake.filteringMode = .nearest
        for (emitter, scale, alpha, depth) in [
            (distantSnow, CGFloat(0.22), CGFloat(0.35), CGFloat(0)),
            (snow, CGFloat(0.48), CGFloat(0.72), CGFloat(1)),
            (foregroundSnow, CGFloat(0.90), CGFloat(0.82), CGFloat(3))
        ] {
            emitter.particleTexture = flake
            emitter.particleAlpha = alpha
            emitter.particleAlphaRange = 0.18
            emitter.particleScale = scale
            emitter.particleScaleRange = scale * 0.65
            emitter.particleRotationRange = 0
            emitter.particleAction = .repeatForever(.sequence([
                .moveBy(x: 7 + scale * 10, y: 0, duration: 1.8),
                .moveBy(x: -7 - scale * 10, y: 0, duration: 1.8)
            ]))
            emitter.zPosition = depth
            addChild(emitter)
        }
        windDust.particleTexture = SKTexture(image: UIGraphicsImageRenderer(size: CGSize(width: 4, height: 60)).image { renderer in
            UIColor.white.withAlphaComponent(0.55).setFill()
            renderer.fill(CGRect(x: 1, y: 2, width: 2, height: 56))
        })
        windDust.particleScale = 0.16
        windDust.particleScaleRange = 0.12
        windDust.particleAlpha = 0.18
        windDust.particleAlphaSpeed = -0.09
        windDust.particleRotation = .pi / 2
        windDust.particleLifetime = 2
        addChild(windDust)
        stars.zPosition = -2
        addChild(stars)
        atmosphere.zPosition = -1
        addChild(atmosphere)
        particlesConfigured = true
        layoutParticles()
    }

    required init?(coder: NSCoder) { fatalError("Use init(size:)") }

    private func configureRain(_ emitter: SKEmitterNode, texture: SKTexture, speed: CGFloat, scale: CGFloat, alpha: CGFloat) {
        emitter.particleTexture = texture
        emitter.particleBlendMode = .alpha
        emitter.emissionAngle = -.pi / 2 - 0.12
        emitter.particleRotation = -0.12
        emitter.particleSpeed = speed
        emitter.particleSpeedRange = speed * 0.1
        emitter.particleScale = scale
        emitter.particleScaleRange = scale * 0.2
        emitter.particleAlpha = alpha
        addChild(emitter)
    }

    override func didChangeSize(_ oldSize: CGSize) {
        layoutParticles()
        layoutAtmosphere()
        foregroundRain.removeAllChildren()
        spawnCredit = 0
    }

    override func update(_ currentTime: TimeInterval) {
        defer { lastFrameTime = currentTime }
        guard let previous = lastFrameTime else { return }
        // Do not catch up with a burst after returning from the background.
        let delta = min(1.0 / 15.0, max(0, currentTime - previous))
        distantRain.particleBirthRate = baseDistantRate
        nearbyRain.particleBirthRate = baseNearbyRate
        guard rainLevel != .none, rainFactor > 0 else { return }
        spawnCredit += delta * Double(6 * rainLevel.density * rainFactor * min(2, size.width / 390))
        while spawnCredit >= 1 {
            spawnCredit -= 1
            if foregroundRain.children.count < 40 { spawnPerspectiveStreak() }
        }
    }

    private func spawnPerspectiveStreak() {
        guard let texture = streakTexture, size.width > 0, size.height > 0 else { return }
        let drop = SKSpriteNode(texture: texture)
        let startX = CGFloat.random(in: -0.08...1.08) * size.width
        let start = CGPoint(x: startX, y: size.height * CGFloat.random(in: 0.72...1.08))
        // Outward spread is subtle; gravity remains the dominant direction.
        let end = CGPoint(x: startX + (startX - size.width / 2) * 0.48 - size.height * tan(windLevel.angle) * 0.55,
                          y: -100)
        let duration = Double.random(in: 1.05...1.65)
        let profile = rainLevel.streakSize
        let width = profile.width * CGFloat.random(in: 1.0...1.35)
        let length = profile.height * CGFloat.random(in: 1.7...2.45)
        drop.position = start
        drop.alpha = 0
        drop.zRotation = atan2(end.x - start.x, start.y - end.y)
        foregroundRain.addChild(drop)
        drop.run(.sequence([
            .customAction(withDuration: duration) { node, elapsed in
                guard let sprite = node as? SKSpriteNode else { return }
                let t = min(1, CGFloat(elapsed) / CGFloat(duration))
                let distance = 0.30 * t + 0.70 * t * t
                sprite.position = CGPoint(x: start.x + (end.x - start.x) * distance,
                                          y: start.y + (end.y - start.y) * distance)
                sprite.size = CGSize(width: width * (0.35 + 0.65 * t),
                                     height: length * (0.18 + 0.82 * t * t))
                sprite.alpha = min(1, t / 0.12) * min(1, (1 - t) / 0.16) * (0.25 + 0.40 * t)
            },
            .removeFromParent()
        ]))
    }

    private func layoutParticles() {
        // SKScene.init(size:) can invoke didChangeSize before emitter setup.
        guard particlesConfigured, size.width > 0, size.height > 0 else { return }
        for (emitter, rate) in [(distantRain, CGFloat(48)), (nearbyRain, CGFloat(32))] {
            let drift = size.height * tan(windLevel.angle)
            emitter.emissionAngle = -.pi / 2 - windLevel.angle
            emitter.particleRotation = -windLevel.angle
            emitter.position = CGPoint(x: size.width / 2 + drift / 2, y: size.height + 32)
            emitter.particlePositionRange = CGVector(dx: size.width + drift + 64, dy: 0)
            emitter.particleSize = rainLevel.streakSize
            emitter.particleLifetime = (size.height + 80) / (emitter.particleSpeed * 0.95 * cos(windLevel.angle))
            emitter.particleBirthRate = rate * rainLevel.density * rainFactor * min(2, size.width / 390)
            if emitter === distantRain { baseDistantRate = emitter.particleBirthRate }
            else { baseNearbyRate = emitter.particleBirthRate }
            emitter.resetSimulation()
            if emitter.particleBirthRate > 0 {
                // A direct timeline seek should already show rain at street level in its first frame.
                emitter.advanceSimulationTime(TimeInterval(emitter.particleLifetime))
            }
        }
        ripples.position = CGPoint(x: size.width / 2, y: size.height * 0.12)
        ripples.particlePositionRange = CGVector(dx: size.width, dy: size.height * 0.15)
        ripples.particleBirthRate = 8 * rainLevel.density * rainFactor * min(2, size.width / 390)
        groundSpray.position = ripples.position
        groundSpray.particlePositionRange = ripples.particlePositionRange
        groundSpray.particleBirthRate = 24 * rainLevel.density * rainFactor * min(2, size.width / 390)
        if rainFactor == 0 { ripples.resetSimulation(); groundSpray.resetSimulation() }
        for (emitter, speed, fraction) in [
            (distantSnow, CGFloat(48), CGFloat(0.45)),
            (snow, CGFloat(85), CGFloat(0.40)),
            (foregroundSnow, CGFloat(135), CGFloat(0.15))
        ] {
            emitter.position = CGPoint(x: size.width / 2 + size.height * windLevel.angle / 2, y: size.height + 15)
            emitter.particlePositionRange = CGVector(dx: size.width + size.height * windLevel.angle + 40, dy: 25)
            emitter.emissionAngle = -.pi / 2 - windLevel.angle
            emitter.particleSpeed = speed + windLevel.angle * 70
            emitter.particleSpeedRange = speed * 0.2
            emitter.particleLifetime = min(28, (size.height + 65) / max(20, (emitter.particleSpeed - speed * 0.1) * cos(windLevel.angle)))
            emitter.particleBirthRate = (effects?.snowRate ?? 0) * fraction * min(2, size.width / 390)
            emitter.resetSimulation()
        }
        windDust.position = CGPoint(x: size.width + 20, y: size.height * 0.45)
        windDust.particlePositionRange = CGVector(dx: 0, dy: size.height * 0.7)
        windDust.emissionAngle = .pi + 0.10
        windDust.particleSpeed = size.width / 1.5
        windDust.particleBirthRate = effects == nil ? 0 : windLevel.angle * 15
        windDust.resetSimulation()
    }

    private func layoutStars() {
        stars.removeAllChildren()
        guard showsPlanetStars, let effect = effects, effect.starCount > 0 else { return }
        let mask = PlanetSkyMask(asset: effect.backgroundAsset)
        // A deterministic distribution keeps stars in place during weather refreshes.
        for index in 0..<256 {
            if stars.children.count >= effect.starCount { break }
            let x = CGFloat((index * 73 + 19) % 257) / 257
            let topY = 0.07 + CGFloat((index * 97 + 31) % 251) / 251 * 0.51
            if !(mask?.isOpenSky(x: x, y: topY, viewport: size) ?? false) { continue }
            let prominent = index % 7 == 0
            let pixel = max(1, size.width / 224)
            let path = CGMutablePath()
            if prominent {
                // Crisp pixel cross, animated by opacity instead of a blurred halo.
                path.addRect(CGRect(x: -pixel, y: -3 * pixel, width: 2 * pixel, height: 6 * pixel))
                path.addRect(CGRect(x: -3 * pixel, y: -pixel, width: 6 * pixel, height: 2 * pixel))
            } else {
                path.addRect(CGRect(x: -pixel / 2, y: -pixel / 2, width: pixel, height: pixel))
            }
            let star = SKShapeNode(path: path)
            star.isAntialiased = false
            star.fillColor = prominent ? UIColor(red: 1, green: 0.94, blue: 0.76, alpha: 1)
                                       : UIColor(red: 0.77, green: 0.73, blue: 0.94, alpha: 1)
            star.strokeColor = .clear
            star.lineWidth = 0
            star.glowWidth = 0
            star.position = CGPoint(x: (x * size.width / pixel).rounded() * pixel,
                                    y: ((1 - topY) * size.height / pixel).rounded() * pixel)
            let low: CGFloat = prominent ? 0.08 : 0.12
            let high: CGFloat = effect.sky == .partlyCloudy ? 0.85 : 1.0
            let duration = 0.55 + Double(index % 7) * 0.13
            star.alpha = low
            star.setScale(1)
            let brighten = SKAction.group([
                .fadeAlpha(to: high, duration: duration),
                .scale(to: 1, duration: duration)
            ])
            let dim = SKAction.group([
                .fadeAlpha(to: low, duration: duration * 1.5),
                .scale(to: 1, duration: duration * 1.5)
            ])
            brighten.timingMode = .easeInEaseOut
            dim.timingMode = .easeInEaseOut
            star.run(.sequence([
                .wait(forDuration: Double(index % 13) * 0.10),
                .repeatForever(.sequence([brighten, dim, .wait(forDuration: 0.2)]))
            ]), withKey: "twinkle")
            stars.addChild(star)
        }
    }

    private func layoutAtmosphere() {
        guard particlesConfigured, size.width > 0, size.height > 0 else { return }
        atmosphere.removeAllChildren()
        layoutStars()
        // Clouds belong to the fixed pixel plate. Keep SpriteKit precipitation,
        // wind and twinkling stars, without the old soft cloud/glow overlays.
    }
}

/// Sample the approved night plate so stars do not appear on its baked cloud shapes.
private struct PlanetSkyMask {
    private let pixels: [UInt8]
    private let imageSize: CGSize
    private let width = 128
    private let height = 256

    init?(asset: String) {
        guard let image = UIImage(named: asset)?.cgImage else { return nil }
        imageSize = CGSize(width: image.width, height: image.height)
        var bytes = [UInt8](repeating: 0, count: 128 * 256 * 4)
        let rendered = bytes.withUnsafeMutableBytes { buffer -> Bool in
            guard let context = CGContext(data: buffer.baseAddress, width: 128, height: 256,
                bitsPerComponent: 8, bytesPerRow: 128 * 4, space: CGColorSpaceCreateDeviceRGB(),
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return false }
            context.draw(image, in: CGRect(x: 0, y: 0, width: 128, height: 256))
            return true
        }
        guard rendered else { return nil }
        pixels = bytes
    }

    func isOpenSky(x: CGFloat, y: CGFloat, viewport: CGSize) -> Bool {
        // Match PlanetBackground's top-aligned, normalized sky framing.
        let u = x
        let v = y / PlanetBackground.skyHeightScale
        let px = min(width - 1, max(0, Int(u * CGFloat(width))))
        let py = min(height - 1, max(0, Int(v * CGFloat(height))))
        // Include a small margin around clouds rather than placing stars on bright rims.
        for dy in -2...2 {
            for dx in -2...2 {
                let offset = (min(height - 1, max(0, py + dy)) * width + min(width - 1, max(0, px + dx))) * 4
                let brightness = (Double(pixels[offset]) * 0.2126 + Double(pixels[offset + 1]) * 0.7152 + Double(pixels[offset + 2]) * 0.0722) / 255
                if brightness > 0.25 { return false }
            }
        }
        return true
    }
}
