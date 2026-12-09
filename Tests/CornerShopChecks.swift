import Foundation
import ImageIO

@main
struct CornerShopChecks {
    static let known = ShopSignals(precipitation: true, temperature: true)

    static func outfit(_ degrees: Double?, _ precipitation: String?, seed: String = "district|today") -> [WardrobeItem] {
        StreetNPC(temperature: degrees, precipitation: precipitation, sunnyDay: false,
                  windy: false, poorAir: false, seed: seed).items
    }

    static func main() throws {
        let dry = outfit(13, "none")
        let rainy = outfit(13, "rain")
        let cold = outfit(2, "none")
        let wetCold = outfit(2, "rain")
        let landmarks = HomeBackground.cornerShop.sceneLandmarks!
        let home = landmarks.pavement
        func trip(_ previous: [WardrobeItem], _ next: [WardrobeItem], signals: ShopSignals = known) -> CornerShopVisit? {
            CornerShopVisit(previous: previous, next: next, origin: home, signals: signals, landmarks: landmarks)
        }
        let fetch = trip(dry, rainy)!
        precondition(!fetch.start.carriesUmbrella && fetch.foldedUmbrella(at: fetch.start) == nil)
        let fetched = fetch.sample(elapsed: fetch.duration + 1).0
        precondition(fetched.carriesUmbrella && fetched.spread == 1 && fetched.place == home)
        precondition(Set(fetch.items(at: fetched)) == Set(rainy))
        let enteringTime = fetch.steps.prefix { $0.action != .enter }.reduce(0) { $0 + $1.duration } + 0.19
        let halfway = fetch.sample(elapsed: enteringTime).0
        for target in [dry, cold] {
            let redirected = fetch.retargetBeforeExchange(to: target, elapsed: enteringTime)!
            let same = redirected.sample(elapsed: enteringTime).0
            precondition(same.place == halfway.place && same.visible == halfway.visible && same.door == halfway.door)
            precondition(Set(redirected.items(at: redirected.sample(elapsed: redirected.duration+1).0)) == Set(target))
        }
        precondition(fetch.retargetBeforeExchange(to: dry, elapsed: fetch.duration) == nil)
        let giveBack = trip(rainy, dry)!
        let returned = giveBack.sample(elapsed: giveBack.duration + 1).0
        precondition(!returned.carriesUmbrella && returned.spread == 0 && Set(giveBack.items(at: returned)) == Set(dry))
        let dress = trip(dry, cold)!
        precondition(!dress.changesUmbrella)
        let combined = trip(dry, wetCold)!
        let stow = trip(rainy, wetCold)!
        for change in [dress, combined, stow] {
            precondition(change.steps.filter { $0.action == .inside }.count == 1)
            let entering = change.steps.first { $0.action == .enter }!.end
            let inside = change.steps.first { $0.action == .inside }!.end
            precondition(entering.visible == 0 && !entering.dressed)
            precondition(inside.visible == 0 && inside.dressed)
            precondition(change.items(at: inside).contains { $0.slot == .puffer })
            precondition(!change.items(at: entering).contains { $0.slot == .puffer })
        }
        precondition(trip(dry, outfit(12, "none", seed: "district|tomorrow")) == nil)
        let noPrecip = ShopSignals(precipitation: false, temperature: true).continuous(since: known)
        precondition(trip(rainy, outfit(13, nil), signals: noPrecip) == nil)
        precondition(trip(outfit(13, nil), rainy, signals: noPrecip) == nil)
        let colderDuringMissingRain = trip(rainy, outfit(2, nil), signals: noPrecip)!
        precondition(!colderDuringMissingRain.changesUmbrella && colderDuringMissingRain.steps.contains { $0.action == .inside })
        precondition(!colderDuringMissingRain.items(at: colderDuringMissingRain.start).contains { $0.slot == .raincoat })
        let noTemp = ShopSignals(precipitation: true, temperature: false).continuous(since: known)
        let rainDuringMissingTemp = trip(dry, outfit(nil, "rain"), signals: noTemp)!
        precondition(rainDuringMissingTemp.changesUmbrella)
        precondition(!rainDuringMissingTemp.items(at: rainDuringMissingTemp.start).contains { $0.slot == .jacket })
        precondition(trip(outfit(nil, "none"), cold, signals: noTemp) == nil)
        let selectable = HomeBackground.selectable
        let expected: Set<String> = [
            "cornerShop", "hanokLane", "bakery", "bookshop", "jejuLane", "myeongdong", "seongsu", "lampAlley",
            "florist", "recordShop", "laundromat", "bathhouse", "cinema", "postOffice", "potteryStudio",
            "harborTackle", "rangerLodge", "seasideCafe", "stationOffice", "cycleWorkshop"
        ]
        precondition(selectable.count == expected.count && Set(selectable.map(\.rawValue)) == expected)
        for background in selectable {
            precondition(HomeBackground.restored(from: background.rawValue) == background)
            let landmarks = background.sceneLandmarks!
            let night = background.artwork(for: .night, effects: .init(), sunnySky: false)
            precondition(night != background.thumbnail)
            let dayPlate = try catalogImage(background.thumbnail)
            let nightPlate = try catalogImage(night)
            precondition(dayPlate.width == nightPlate.width && dayPlate.height == nightPlate.height)
            for (name, plate) in [(background.thumbnail, dayPlate), (night, nightPlate)] {
                let mask = try catalogImage(name + "SkyMask")
                precondition(plate.width > 0 && plate.height == 720)
                precondition(plate.width == mask.width && plate.height == mask.height)
                checkSkyMask(mask)
                let right = try catalogImage(name + "Extension")
                let rightMask = try catalogImage(name + "ExtensionSkyMask")
                for (left, extensionImage) in [(plate, right), (mask, rightMask)] {
                    precondition(left.width == extensionImage.width && left.height == extensionImage.height, name)
                }
                checkSkyMask(rightMask)
            }
            checkScene(landmarks, dry: dry, wet: rainy, cold: cold)

        }
        for light in [SkyLighting.daylight, .night] {
            for level in [SkyPreviewLevel.sunny, .partlyCloudy, .overcast] {
                let name = HomeBackground.cornerShop.skyArtwork(for: light, sky: level)!
                let image = try catalogImage(name)
                precondition(image.width > 0 && image.height > image.width)
            }
        }
        for background in HomeBackground.allCases where !expected.contains(background.rawValue) {
            precondition(background.sceneLandmarks == nil)
            precondition(HomeBackground.restored(from: background.rawValue) == .cornerShop)
        }
        precondition(HomeBackground.restored(from: nil) == .cornerShop)
        precondition(HomeBackground.restored(from: "removed-background") == .cornerShop)
        print("Weather-scene pickup, return, wardrobe, boundaries and independent missing signals passed")
    }

    private static func catalogImage(_ name: String) throws -> CGImage {
        struct Manifest: Decodable {
            struct Image: Decodable { let filename: String? }
            let images: [Image]
        }
        let directory = URL(fileURLWithPath: "Weatherhood/Assets.xcassets/\(name).imageset")
        let manifest = try JSONDecoder().decode(Manifest.self, from: Data(contentsOf: directory.appendingPathComponent("Contents.json")))
        let file = directory.appendingPathComponent(manifest.images.compactMap(\.filename).first!)
        return CGImageSourceCreateImageAtIndex(CGImageSourceCreateWithURL(file as CFURL, nil)!, 0, nil)!
    }

    private static func checkSkyMask(_ mask: CGImage) {
        var rgba = [UInt8](repeating: 0, count: mask.width * mask.height * 4)
        rgba.withUnsafeMutableBytes { buffer in
            let canvas = CGContext(data: buffer.baseAddress, width: mask.width, height: mask.height,
                                   bitsPerComponent: 8, bytesPerRow: mask.width * 4, space: CGColorSpaceCreateDeviceRGB(),
                                   bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
            canvas.draw(mask, in: CGRect(x: 0, y: 0, width: mask.width, height: mask.height))
        }
        let alpha = stride(from: 3, to: rgba.count, by: 4).map { rgba[$0] }
        precondition(alpha.contains(255) && alpha.contains(0))
        precondition(alpha.suffix(mask.width).allSatisfy { $0 == 0 }, "Pavement must retain the street artwork")
    }

    private static func checkScene(_ landmarks: WeatherSceneLandmarks, dry: [WardrobeItem],
                                   wet: [WardrobeItem], cold: [WardrobeItem]) {
        for location in [landmarks.pavement, landmarks.doorstep, landmarks.inside] {
            precondition((0...1).contains(location.x) && (0...1).contains(location.feet))
        }
        let canvas = CGRect(x: 0, y: 0, width: 358, height: 720)
        precondition(canvas.contains(landmarks.doorRect) && !landmarks.doorRect.isEmpty)
        precondition(landmarks.doorstep != landmarks.inside)
        for viewport in [CGSize(width: 375, height: 667), CGSize(width: 402, height: 874), CGSize(width: 768, height: 1024)] {
            checkPanelClearance(landmarks, viewport: viewport)
            let height = min(viewport.height * 0.17, viewport.width * 0.34)
            let fitted = landmarks.fittingDoor(spriteHeight: height, viewportWidth: viewport.width,
                                                plateHeight: viewport.height)
            precondition(fitted.doorstepScale > 0 && fitted.doorstepScale <= 1)
            precondition(height * fitted.doorstepScale <= landmarks.doorRect.height / canvas.height * viewport.height + 0.01)
            precondition(0.72 * height * fitted.doorstepScale <= landmarks.doorRect.width / canvas.width * viewport.width + 0.01)
        }

        func trip(_ from: [WardrobeItem], _ to: [WardrobeItem]) -> CornerShopVisit {
            CornerShopVisit(previous: from, next: to, origin: landmarks.pavement,
                            signals: known, landmarks: landmarks)!
        }
        for visit in [trip(dry, wet), trip(wet, dry), trip(dry, cold)] {
            precondition(visit.start.place == landmarks.pavement)
            let final = visit.sample(elapsed: visit.duration + 1).0
            precondition(final.place == landmarks.pavement && final.visible == 1 && final.door == 0)
            precondition(visit.steps.filter { $0.action == .inside }.count == 1)
            let fetch = visit.next.contains { $0.slot == .held && StreetUmbrella.matches($0.index / 5) }
            for elapsed in stride(from: 0.0, through: visit.duration, by: 1.0 / 60) {
                let frame = visit.sample(elapsed: elapsed).0
                let drawnOpen = visit.items(at: frame).filter { $0.slot == .held && StreetUmbrella.matches($0.index / 5) }.count
                let drawnFolded = visit.foldedUmbrella(at: frame) == nil ? 0 : 1
                precondition(drawnOpen + drawnFolded == (frame.carriesUmbrella ? 1 : 0))
            }
            var start = visit.start
            var elapsed: TimeInterval = 0
            for step in visit.steps {
                precondition(step.duration > 0)
                let (mid, pose) = visit.sample(elapsed: elapsed + step.duration / 2)
                switch step.action {
                case .enter:
                    precondition(start.place == landmarks.doorstep && step.end.place == landmarks.inside)
                    precondition(start.visible == 1 && step.end.visible == 0 && (0..<1).contains(mid.visible))
                    precondition(pose.facesLeft == (landmarks.inside.x < landmarks.doorstep.x))
                case .inside:
                    precondition(mid.visible == 0 && mid.place == landmarks.inside)
                    precondition(!start.dressed && step.end.dressed)
                    precondition(step.end.carriesUmbrella == fetch)
                    precondition(start.door == 1 && step.end.door == 1)
                case .leave:
                    precondition(start.place == landmarks.inside && step.end.place == landmarks.doorstep)
                    precondition(start.visible == 0 && step.end.visible == 1 && (0..<1).contains(mid.visible))
                case .fold, .unfold:
                    precondition(mid.place == landmarks.doorstep && mid.carriesUmbrella)
                    precondition(visit.foldedUmbrella(at: mid) != nil)
                case .openDoor, .closeDoor:
                    precondition(mid.visible == 1 && mid.place == landmarks.doorstep)
                    precondition(mid.door > 0 && mid.door < 1)
                default:
                    break
                }
                start = step.end
                elapsed += step.duration
            }
        }
    }

    private static func checkPanelClearance(_ landmarks: WeatherSceneLandmarks, viewport: CGSize) {
        precondition(landmarks.displayHeight(fullHeight: viewport.height, panelTop: nil) == viewport.height)
        for controlsHeight: CGFloat in [125, 165, 230] {
            let panelTop = viewport.height - controlsHeight
            let plateHeight = landmarks.displayHeight(fullHeight: viewport.height, panelTop: panelTop)
            precondition(plateHeight > 0 && plateHeight <= viewport.height)
            let fitted = landmarks.fittingDoor(spriteHeight: min(plateHeight * 0.17, viewport.width * 0.34),
                                                viewportWidth: viewport.width, plateHeight: plateHeight)
            let feet = [fitted.pavement.feet, fitted.doorstep.feet, fitted.inside.feet]
            let lowest = feet.max()!
            precondition(lowest * plateHeight <= panelTop - 12 + 0.01)
        }
    }
}
