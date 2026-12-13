import CoreGraphics
import Foundation
import ImageIO
import SwiftUI

/// Run from the app checkout; the atlas checks examine the exact PNGs shipped by the app.
@main
struct StreetNPCChecks {
    @MainActor static func main() throws {
        var chase = StreetPageFollow()
        chase.follow(0.1, at: 10, still: false)
        chase.follow(1, at: 10.04, still: false)
        precondition(chase.position(at: 10.12) == 0)
        let middle = chase.position(at: 10.55)
        precondition(middle > 0 && middle < 1 && chase.isJogging(at: 10.55))
        chase.follow(0, at: 10.55, still: false)
        precondition(chase.facesLeft && chase.position(at: 10.55) == middle)
        precondition(chase.position(at: 10.65) < middle)
        precondition(chase.position(at: chase.arrival + 0.1) == 0)
        precondition(chase.breathing(at: chase.arrival + 0.3) > 0 && chase.breathing(at: chase.arrival + 1.3) == 0)
        chase.follow(1, at: 20, still: true)
        precondition(chase.position(at: 20) == 1 && !chase.isJogging(at: 20) && chase.breathing(at: 20) == 0)

        try checkBodyFrames()
        try checkArt()
        checkUmbrellaDepth()
        checkSelection()
        checkDrinkContact()
        checkMotion()
        checkSequenceCoverage()
    }

    private static func checkDrinkContact() {
        let lips: [(Int, CGPoint)] = [(0, CGPoint(x: 66, y: 54)), (1, CGPoint(x: 66, y: 54)),
                                      (2, CGPoint(x: 97, y: 51)), (3, CGPoint(x: 74, y: 50)),
                                      (9, CGPoint(x: 74, y: 50))]
        for pose in WardrobePose.allCases {
            for (family, lip) in lips {
                for tick in 0...10 {
                    let motion = DrinkContact(family: family, gesture: "sip", subject: "held", pose: pose, tick: tick)!
                    precondition(motion.swallow == (5...6).contains(tick))
                    if tick == 0 || tick == 10 { precondition(motion.translation == DrinkContact.carry && motion.angle == 0) }
                    if (3...7).contains(tick) {
                        let a = motion.angle * .pi / 180, x = lip.x * 0.36 - 26, y = lip.y * 0.36 - 25
                        let tipX = 26 + motion.translation.x + x * cos(a) - y * sin(a)
                        let tipY = 25 + motion.translation.y + x * sin(a) + y * cos(a)
                        let billX: CGFloat = pose == .front ? 89 : (pose == .turn ? 91 : 97)
                        precondition(abs(tipX - billX * 0.36 - motion.headOffset.width) < 0.01 && abs(tipY - 52 * 0.36 - motion.headOffset.height) < 0.01)
                        if family == 2 { precondition(a == 0) }
                    }
                }
            }
        }
        precondition(DrinkContact(family: 5, gesture: "sip", subject: "held", pose: .front, tick: 5) == nil)
        print("PASS drink contact: five drinks approach, hold, swallow and release")
    }

    private static func checkBodyFrames() throws {
        let poses = ["Idle", "Blink", "Turning", "Walk0", "Walk1", "Walk2", "Walk3"]
        for pose in poses {
            let directory = URL(fileURLWithPath: "Weatherhood/Assets.xcassets/Platypus\(pose).imageset")
            let manifest = try JSONDecoder().decode(AssetManifest.self,
                from: Data(contentsOf: directory.appendingPathComponent("Contents.json")))
            let imageURL = directory.appendingPathComponent(manifest.images[0].filename)
            let source = CGImageSourceCreateWithURL(imageURL as CFURL, nil)!
            let frame = CGImageSourceCreateImageAtIndex(source, 0, nil)!
            precondition(frame.width == 100 && frame.height == 100, "Incorrect body frame dimensions for \(pose)")
        }
    }

    private static let slotNames: [WardrobeSlot: String] = [
        .tee: "Tee", .longSleeve: "LongSleeve", .jacket: "Jacket", .puffer: "Puffer",
        .raincoat: "Raincoat", .eyes: "Eyes", .lowerFace: "LowerFace", .neck: "Neck",
        .hands: "Hands", .back: "Back", .held: "Held"
    ]

    private static func expectedCount(_ slot: WardrobeSlot) -> Int {
        switch slot {
        case .tee, .longSleeve, .jacket, .puffer, .raincoat: 100
        default: 50
        }
    }

    /// A nearest-neighbor enlargement is constant within every original rig pixel.
    private static func hasFineDetail(_ tile: Data.SubSequence, size: Int) -> Bool {
        tile.withUnsafeBytes { raw in
            let colors = raw.bindMemory(to: UInt32.self)
            for y in 0..<size {
                for x in 0..<size {
                    let cellX = (2 * x + 1) * 36 / (size * 2)
                    let cellY = (2 * y + 1) * 36 / (size * 2)
                    let centerX = (cellX * 2 + 1) * size / 72
                    let centerY = (cellY * 2 + 1) * size / 72
                    if colors[y * size + x] != colors[centerY * size + centerX] { return true }
                }
            }
            return false
        }
    }

    private static func checkArt() throws {
        var identifiers = Set<String>()
        for slot in WardrobeSlot.allCases {
            let name = slotNames[slot]!
            let count = expectedCount(slot)
            precondition(slot.count == count)
            var drawings = Set<Data>()
            var colorIndependentDrawings = Set<Data>()
            var bytes = [UInt8]()
            var width = 0, height = 0
            for index in 0..<count {
                let item = WardrobeItem(slot: slot, index: index)
                if index.isMultiple(of: WardrobeAtlas.itemsPerPage) {
                    let folder = WardrobeAtlas.name(for: item)
                    let directory = URL(fileURLWithPath: "Weatherhood/Assets.xcassets/\(folder).imageset")
                    let manifest = try JSONDecoder().decode(AssetManifest.self, from: Data(contentsOf: directory.appendingPathComponent("Contents.json")))
                    let url = directory.appendingPathComponent(manifest.images[0].filename)
                    let source = CGImageSourceCreateWithURL(url as CFURL, nil)!
                    let atlas = CGImageSourceCreateImageAtIndex(source, 0, nil)!
                    width = atlas.width
                    height = atlas.height
                    precondition(width == 2000 && height == min(count - index, 20) * 6 * 100 / 20)
                    bytes = [UInt8](repeating: 0, count: width * height * 4)
                    bytes.withUnsafeMutableBytes { storage in
                        let context = CGContext(data: storage.baseAddress, width: width, height: height,
                                                bitsPerComponent: 8, bytesPerRow: width * 4,
                                                space: CGColorSpaceCreateDeviceRGB(),
                                                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue |
                                                    CGBitmapInfo.byteOrder32Big.rawValue)!
                        context.draw(atlas, in: CGRect(x: 0, y: 0, width: width, height: height))
                    }
                }
                precondition(identifiers.insert(item.id).inserted, "Duplicate item ID: \(item.id)")
                var drawing = Data()
                for pose in WardrobePose.allCases.map(\.rawValue) {
                    let cell = WardrobeAtlas.rect(index: index, pose: pose)
                    let x = Int(cell.minX), y = Int(cell.minY), size = Int(cell.width)
                    precondition(size == 100 && x + size <= width && y + size <= height)
                    for row in 0..<size {
                        let start = ((y + row) * width + x) * 4
                        drawing.append(contentsOf: bytes[start..<(start + size * 4)])
                    }
                    precondition(hasFineDetail(drawing.suffix(size * size * 4), size: size),
                                 "Missing fine pixel detail for \(item.id) pose \(pose)")
                    // Sample the center of each rig unit to verify the original hand/foot contract.
                    let centers = (0..<36).map { (2 * $0 + 1) * size / 72 }
                    var tile = [UInt8]()
                    tile.reserveCapacity(36 * 36 * 4)
                    for cy in centers {
                        for cx in centers {
                            let offset = ((y + cy) * width + x + cx) * 4
                            tile.append(contentsOf: bytes[offset..<offset + 4])
                        }
                    }
                    if slot == .held && StreetUmbrella.matches(index / 5) {
                        try checkUmbrella(pose: pose, tile: tile)
                    }
                    if slot.count == 100 {
                        checkCoatMask(tile, item: item, pose: WardrobePose(rawValue: pose)!)
                    }
                    if slot == .neck {
                        let crown = tile.prefix(8 * 36 * 4)
                        let hasCap = stride(from: 3, to: crown.count, by: 4).contains {
                            crown[crown.startIndex + $0] > 0
                        }
                        precondition(hasCap == (index >= 5), "Cool cowl and winter cap must be visually distinct")
                    }
                    precondition(stride(from: 3, to: tile.count, by: 4).filter { tile[$0] != 0 }.count >= 3, "Invisible pose \(pose) in \(item.id)")
                }
                precondition(drawings.insert(drawing).inserted, "Identical six-pose pixels: \(item.id)")
                // Compare artwork after mapping its colors to labels in first-appearance order.
                // Two items that differ only by a palette swap have the same signature.
                var labels: [UInt32: UInt8] = [:]
                var layout = Data()
                drawing.withUnsafeBytes { raw in
                    for color in raw.bindMemory(to: UInt32.self) {
                        let next = UInt8(labels.count)
                        layout.append(labels[color, default: next])
                        if labels[color] == nil { labels[color] = next }
                    }
                }
                colorIndependentDrawings.insert(layout)
            }
            precondition(colorIndependentDrawings.count == count, "Only palette swaps in \(name)")
            print("PASS \(name): \(count) distinct six-pose items, \(colorIndependentDrawings.count) palette-independent drawings")
        }
        precondition(identifiers.count == 800)
    }

    private static func bodyFile(_ pose: WardrobePose) -> URL {
        let folder = pose == .front ? "Idle" : (pose == .turn ? "Turning" : "Walk\(pose.rawValue - 1)")
        let png = pose == .turn ? "body.png" : "walk.png"
        return URL(fileURLWithPath: "Weatherhood/Assets.xcassets/Platypus\(folder).imageset/\(png)")
    }

    private static func checkCoatMask(_ pixels: [UInt8], item: WardrobeItem, pose: WardrobePose) {
        let painted = Set((0..<(36 * 36)).filter { pixels[$0 * 4 + 3] > 0 })
        var reached = Set<Int>(), queue = [painted.first!]
        while let point = queue.popLast() {
            if !reached.insert(point).inserted { continue }
            for neighbour in [point-1, point+1, point-36, point+36] where painted.contains(neighbour) {
                if !reached.contains(neighbour) { queue.append(neighbour) }
            }
        }
        precondition(reached == painted, "Detached clothing pixel in \(item), \(pose)")
        for y in 22...26 {
            for x in 15...21 {
                precondition(painted.contains((y + pose.bob) * 36 + x), "The old hand shows through \(item)")
            }
        }
        precondition(!painted.contains { $0 / 36 >= 32 + pose.bob }, "Hem overlaps the foot in \(item)")
        if item.slot == .raincoat {
            let eyes = pose == .front ? [18,19,24,25] : (pose == .turn ? [20,21,25] : [23,24])
            for x in eyes {
                precondition(!painted.contains((11 + pose.bob) * 36 + x), "Hood covers an eye in \(pose)")
            }
            let bill = pose == .front ? 19...31 : (pose == .turn ? 20...31 : 23...32)
            for x in bill {
                precondition(!painted.contains((15 + pose.bob) * 36 + x), "Hood covers the bill in \(pose)")
            }
        }
    }

    /// Use the shipped body and umbrella pixels to catch collisions during both opening and walking.
    private static func checkUmbrella(pose: Int, tile: [UInt8]) throws {
        let fitting = WardrobePose(rawValue: pose)!
        let front = fitting == .front, bob = fitting.bob
        let bodyURL = bodyFile(fitting)
        let body = CGImageSourceCreateImageAtIndex(CGImageSourceCreateWithURL(bodyURL as CFURL, nil)!, 0, nil)!
        var bodyBytes = [UInt8](repeating: 0, count: 36 * 36 * 4)
        bodyBytes.withUnsafeMutableBytes { storage in
            let context = CGContext(data: storage.baseAddress, width: 36, height: 36, bitsPerComponent: 8,
                                    bytesPerRow: 36 * 4, space: CGColorSpaceCreateDeviceRGB(),
                                    bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue)!
            context.draw(body, in: CGRect(x: 0, y: 0, width: 36, height: 36))
        }
        let mask = stride(from: 3, to: bodyBytes.count, by: 4).map { bodyBytes[$0] }
        func painted(_ x: Int, _ y: Int) -> Bool {
            tile[(y * 36 + x) * 4 + 3] > 0
        }
        let gripX = fitting.gripX, gripY = 25 + bob, crown = front ? 18 : (fitting == .turn ? 20 : 22)
        let handleY = gripY + StreetUmbrella.lift
        precondition((gripX-1...gripX+1).contains { painted($0, handleY) })
        let canopyBottom = bob + StreetUmbrella.canopyRows - 1
        precondition((0..<36).filter { painted($0, canopyBottom) }.count == 25)
        let headTop = (0..<17).first { row in mask[(row * 36)..<((row + 1) * 36)].contains { $0 != 0 } }!
        precondition(headTop - (canopyBottom - StreetUmbrella.lift) - 1 >= 2)
        for frame in 0...22 {
            let fold = StreetUmbrella.Fold(open: min(1, Double(frame) / 20))
            let degrees = frame <= 20 ? fold.tilt : (frame == 21 ? -2.0 : 2.0)
            let angle = degrees * .pi / 180
            for y in bob...canopyBottom {
                for x in 0..<36 where painted(x, y) {
                    let dx = (Double(x - crown) + 0.5) * fold.width + Double(crown - gripX)
                    let dy = (Double(y - bob) + 0.5) * fold.length + Double(bob - handleY)
                    let atX = Int(floor(Double(gripX) + dx * cos(angle) - dy * sin(angle)))
                    let atY = Int(floor(Double(gripY) + dx * sin(angle) + dy * cos(angle)))
                    if (0..<36).contains(atX), (0..<17).contains(atY) {
                        precondition(mask[atY * 36 + atX] == 0, "Canopy intersects head at pose \(pose), frame \(frame)")
                    }
                }
            }
        }
    }

    /// Render the same isolated SwiftUI layer used by both the atlas and the movable shop prop.
    @MainActor private static func checkUmbrellaDepth() {
        for pose in WardrobePose.allCases.map(\.rawValue) {
            let fitting = WardrobePose(rawValue: pose)!
            let file = bodyFile(fitting)
            let source = CGImageSourceCreateImageAtIndex(CGImageSourceCreateWithURL(file as CFURL, nil)!, 0, nil)!
            let body = Image(decorative: source, scale: 1).interpolation(.none)
            let bob = fitting.bob
            let gripX = fitting.gripX
            let renderer = ImageRenderer(content: Canvas { context, _ in
                context.drawLayer { layer in
                    let shaft = CGRect(x: gripX, y: 0, width: 1, height: 27 + bob)
                    layer.fill(Path(shaft), with: .color(.black))
                    StreetUmbrella.hideBehindHead(in: layer, bodyImage: body, headwear: nil, bob: bob)
                }
            }.frame(width: 36, height: 36))
            let composite = renderer.cgImage!
            var bytes = [UInt8](repeating: 0, count: 36 * 36 * 4)
            bytes.withUnsafeMutableBytes { storage in
                let bitmap = CGContext(data: storage.baseAddress, width: 36, height: 36, bitsPerComponent: 8,
                                       bytesPerRow: 144, space: CGColorSpaceCreateDeviceRGB(),
                                       bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue)!
                bitmap.draw(composite, in: CGRect(x: 0, y: 0, width: 36, height: 36))
            }
            func alpha(_ y: Int) -> UInt8 { bytes[(y * 36 + gripX) * 4 + 3] }
            precondition(alpha(0) == 255 && alpha(25 + bob) == 255, "Lost open shaft or grip at pose \(pose)")
            precondition((12...16).allSatisfy { alpha($0 + bob) == 0 }, "Shaft in front of bill at pose \(pose)")
        }
        print("PASS umbrella depth: shaft behind the face and bill, grip retained in all six poses")
    }

    private struct AssetManifest: Decodable {
        struct Image: Decodable { let filename: String }
        let images: [Image]
    }

    private static func checkSelection() {
        var seen = Set<String>()
        for seed in 0..<2048 {
            for (temperature, expected): (Double, WardrobeSlot) in [
                (4.99,.puffer), (5,.jacket), (16.99,.jacket), (17,.longSleeve), (24,.tee), (34,.tee)
            ] {
                for weather in ["none", "rain", "snow", "rain_snow"] {
                    let overcast = seed.isMultiple(of: 3)
                    let sunny = weather == "none" && !overcast
                    let npc = StreetNPC(temperature: temperature, precipitation: weather, sunnyDay: sunny, overcast: overcast,
                                        windy: seed.isMultiple(of: 3), poorAir: seed.isMultiple(of: 5), seed: "qa-\(seed)")
                    let slots = npc.items.map(\.slot)
                    let held = npc.items.first { $0.slot == .held }
                    precondition(Set(slots).count == slots.count)
                    precondition(slots.contains(.eyes) == sunny)
                    precondition(slots.contains(.lowerFace) == seed.isMultiple(of: 5))
                    let neck = npc.items.first { $0.slot == .neck }
                    let coolClouds = overcast && expected == .jacket && weather == "none"
                    precondition((neck != nil) == (expected == .puffer || coolClouds))
                    if let neck { precondition((neck.index < 5) == coolClouds) }
                    precondition(slots.contains(.hands) == (temperature < 5))
                    if weather != "none" { precondition(!slots.contains(.back)) }
                    let baseSlots = slots.filter { [.tee,.longSleeve,.jacket,.puffer].contains($0) }
                    precondition(baseSlots == [expected], "Invalid temperature base outfit")
                    switch weather {
                    case "rain", "rain_snow":
                        precondition(slots.contains(.raincoat) && held.map { $0.index / 5 } == 6)
                    case "snow": precondition(!slots.contains(.raincoat) && held.map { $0.index / 5 } == 8)
                    default:
                        precondition(!slots.contains(.raincoat))
                        if let family = held.map({ $0.index / 5 }) {
                            let allowed: Set<Int> = temperature < 5 ? [0,1,7,9] : temperature >= 24 ? [2,3,4,5] : [1,3,9]
                            precondition(allowed.contains(family), "Prop incompatible with temperature")
                            if slots.contains(.lowerFace) {
                                precondition(![0,1,2,3,9].contains(family), "Drinking prop overlaps face mask")
                            }
                        }
                    }
                    for item in npc.items {
                        precondition((0..<expectedCount(item.slot)).contains(item.index))
                        seen.insert(item.id)
                    }
                }
            }
        }
        let missing = StreetNPC(temperature: nil, precipitation: nil, sunnyDay: false, windy: false, poorAir: false, seed: "missing")
        precondition(missing.items.allSatisfy { [.back].contains($0.slot) }, "Missing data fabricated weather clothing")
        for weather in [nil, "unknown", "null"] as [String?] {
            let partial = StreetNPC(temperature: 29, precipitation: weather, sunnyDay: true,
                                    windy: false, poorAir: true, seed: "partial")
            precondition(Set(partial.items.map(\.slot)) == Set([.tee,.lowerFace]))
        }
        let allIDs = Set(WardrobeSlot.allCases.flatMap { slot in
            (0..<expectedCount(slot)).map { WardrobeItem(slot: slot, index: $0).id }
        })
        precondition(seen == allIDs, "Unreachable from weather selection: \(allIDs.subtracting(seen).sorted())")
        print("PASS weather selection reached all \(seen.count) items")
    }

    private static func checkMotion() {
        let npc = StreetNPC(temperature: 28, precipitation: "none", sunnyDay: true, windy: false, poorAir: false, seed: "QA|2026-12-09")
        let repeatNPC = StreetNPC(temperature: 28, precipitation: "none", sunnyDay: true, windy: false, poorAir: false, seed: "QA|2026-12-09")
        precondition(npc.items.map(\.id) == repeatNPC.items.map(\.id))
        let rest = npc.pose(elapsed: 0, reducedMotion: true)
        precondition(rest.front && rest.walkFrame == nil)
        var walksLeft = false
        var walksRight = false
        var sawTurn = false
        var sawBlink = false
        var rests = false
        var last = npc.pose(elapsed: 0)
        for tick in 0...3600 {
            let elapsed = Double(tick) / 30
            let p = npc.pose(elapsed: elapsed)
            let copy = repeatNPC.pose(elapsed: elapsed)
            precondition(p.front == copy.front && p.offsetPixels == copy.offsetPixels && p.gesture == copy.gesture && p.handLift == copy.handLift)
            precondition(abs(p.offsetPixels - last.offsetPixels) <= 2, "Pose teleports at \(elapsed)")
            precondition((0...5).contains(p.handLift))
            if p.turning {
                precondition(p.walkFrame == nil && p.bodyAsset == "PlatypusTurning")
                sawTurn = true
            }
            if p.blinking {
                precondition(p.front && !p.turning && p.bodyAsset == "PlatypusBlink")
                sawBlink = true
            }
            if let frame = p.walkFrame {
                precondition((0...3).contains(frame) && !p.front)
                walksLeft = walksLeft || p.facesLeft
                walksRight = walksRight || !p.facesLeft
            } else { rests = true }
            let frozen = npc.pose(elapsed: elapsed, reducedMotion: true)
            precondition(frozen.front == rest.front && frozen.walkFrame == nil && frozen.offsetPixels == rest.offsetPixels &&
                         frozen.handLift == rest.handLift && frozen.gesture == rest.gesture)
            precondition(!frozen.turning && !frozen.blinking)
            last = p
        }
        precondition(walksLeft && walksRight && rests && sawTurn && sawBlink)
        for asset in ["PlatypusTurning", "PlatypusBlink"] {
            precondition(FileManager.default.fileExists(atPath: "Weatherhood/Assets.xcassets/\(asset).imageset/Contents.json"))
        }
        print("PASS deterministic and bounded locomotion, rest and reduce motion")
    }

    private static func checkSequenceCoverage() {
        let samples: [(Double, String, Bool, Bool, Bool, Int?)] = [
            (-3,"none",true,false,false,0), (7,"none",false,false,false,1), (29,"none",true,false,false,2),
            (26,"none",false,false,false,3), (33,"none",true,false,true,4), (31,"none",false,true,false,5),
            (12,"rain",false,false,false,6), (2,"none",false,false,true,7), (-4,"snow",false,false,false,8),
            (19,"none",false,false,false,9), (-1,"rain_snow",false,true,true,nil), (8,"none",false,false,true,nil)
        ]
        for category in StreetActionCategory.allCases {
            precondition(StreetNPC.actionCount(per: category) >= 50)
        }
        var covered = Set<String>()
        var minimumUnique = Int.max
        for (temperature, precipitation, sunny, windy, poorAir, family) in samples {
            let npc = StreetNPC(temperature: temperature, precipitation: precipitation, sunnyDay: sunny,
                                windy: windy, poorAir: poorAir, seed: "sequence-qa", previewHeldFamily: family)
            if let family { precondition(npc.items.first { $0.slot == .held }.map { $0.index / 5 } == family) }
            var ids: [String: Set<Int>] = [:]
            var distinct: [String: Set<String>] = [:]
            for cycle in 0..<(64 * npc.subjects.count) {
                let start = Double(cycle) * StreetNPC.cycleDuration
                let first = npc.pose(elapsed: start)
                ids[first.subject, default: []].insert(first.actionID)
                var signature = [String]()
                // Strip out speed, repeated holds and distance. The gestures, their ordering
                // and front/side presentation must still describe different routines.
                for tick in 0..<Int(StreetNPC.cycleDuration * 12) {
                    let p = npc.pose(elapsed: start + Double(tick) / 12)
                    let held = npc.items.first { $0.slot == .held }.map { $0.index / 5 }
                    let wrist = StreetWristPose(gesture: p.gesture, handLift: p.handLift,
                                                front: p.front, subject: p.subject, heldFamily: held)
                    // Use the same transform that moves the rendered hands and held item.
                    // Action names, IDs, durations and route amplitudes are excluded.
                    let restingArm = held == nil && !npc.items.contains { $0.slot == .hands } && p.handLift == 0
                    let hand = restingArm ? "rest" : "\(wrist.dx),\(wrist.dy)"
                    let prop = held == nil ? "" : "\(wrist.propDX),\(wrist.propDY),\(wrist.propAngle)"
                    let visible = p.walkFrame == nil
                        ? "\(p.front ? "front" : "side")/\(hand)/\(prop)"
                        : (p.facesLeft ? "walkLeft" : "walkRight")
                    if signature.last != visible { signature.append(visible) }
                }
                distinct[first.subject, default: []].insert(signature.joined(separator: "|"))
            }
            for subject in npc.subjects {
                precondition(ids[subject]?.count == 64, "Only \(ids[subject]?.count ?? 0) IDs reached for \(subject)")
                let unique = distinct[subject]?.count ?? 0
                minimumUnique = min(minimumUnique, unique)
                precondition(unique >= 50, "Only \(unique) different ordered sequences for \(subject)")
                covered.insert(subject)
            }
        }
        precondition(covered == Set(WardrobeSlot.allCases.map(\.rawValue) + ["weather"]))
        print("PASS \(minimumUnique) or more distinct rendered-motion sequences per checked subject: \(covered.sorted())")
    }
}
