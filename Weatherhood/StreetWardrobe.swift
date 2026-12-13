import Foundation
#if canImport(UIKit)
import UIKit
#endif
#if canImport(SwiftUI)
import SwiftUI
#endif

/// An index identifies the same individual garment for every pose and facing direction.
enum WardrobeSlot: String, CaseIterable, Hashable {
    case tee, longSleeve, jacket, puffer, raincoat
    case eyes, lowerFace, neck, hands, back, held

    var count: Int {
        switch self {
        case .tee, .longSleeve, .jacket, .puffer, .raincoat: 100
        default: 50
        }
    }

    var asset: String { "Wardrobe" + rawValue.prefix(1).uppercased() + rawValue.dropFirst() }
}

/// The first five atlas rows retain the original hand and umbrella registration. Row 5 turns toward the viewer.
enum WardrobePose: Int, CaseIterable {
    case front, walk0, walk1, walk2, walk3, turn

    init(front: Bool, turning: Bool, walkFrame: Int?) {
        if turning { self = .turn }
        else if front { self = .front }
        else { self = Self(rawValue: 1 + (walkFrame ?? 0) % 4) ?? .walk0 }
    }

    var bob: Int { self == .walk1 || self == .walk3 ? 1 : 0 }
    var gripX: Int { self == .turn ? 23 : (self == .front ? 19 : 26) }
    var farShoulderX: Int { self == .turn ? 23 : (self == .front ? 24 : 22) }
}

/// 100-pixel drawings fit the 36-unit animation rig. Poses of each item are consecutive.
enum WardrobeAtlas {
    static let cellSize = 100
    static let columns = 20
    static let itemsPerPage = 20

    static func name(for item: WardrobeItem) -> String {
        let page = item.index / itemsPerPage
        return page == 0 ? item.slot.asset : "\(item.slot.asset)Page\(page + 1)"
    }

    static func rect(index: Int, pose: Int) -> CGRect {
        let cell = index % itemsPerPage * WardrobePose.allCases.count + pose
        return CGRect(x: cell % columns * cellSize, y: cell / columns * cellSize,
                      width: cellSize, height: cellSize)
    }
}

enum StreetUmbrella {
    // Only the umbrella cells use a raised registration point; all other atlas cells match the body.
    static let lift = 8
    static let headroom = 10
    static let canopyRows = 7
    static let headRows = 22

    static func matches(_ family: Int?) -> Bool { family == 6 || family == 8 }

    struct Fold {
        let width: Double
        let length: Double
        let tilt: Double

        init(open: Double) {
            // Raise the folded bundle outside the face before opening its ribs.
            let lifting = min(1, open / 0.35)
            let spreading = max(0, (open - 0.35) / 0.65)
            width = 0.20 + spreading * 0.80
            length = 2.1 - lifting * 1.1
            tilt = 65 * (1 - spreading)
        }
    }
}

struct WardrobeItem: Identifiable, Hashable {
    let slot: WardrobeSlot
    let index: Int
    var id: String { "\(slot.rawValue)-\(index)" }
}

/// Register the actual straw tip, mug rim or spout to the bill during a sip.
struct DrinkContact {
    static let carry = CGPoint(x: -1.8, y: 2.88)
    let translation: CGPoint
    let angle: Double
    let swallow: Bool
    let headOffset: CGSize

    init?(family: Int?, gesture: String, subject: String, pose: WardrobePose, tick: Int) {
        guard gesture == "sip", subject == "held", let family else { return nil }
        let lip: CGPoint
        let tilt: Double
        switch family {
        case 0, 1: lip = CGPoint(x: 66, y: 54); tilt = -17
        case 2: lip = CGPoint(x: 97, y: 51); tilt = 0
        case 3, 9: lip = CGPoint(x: 74, y: 50); tilt = -28
        default: return nil
        }
        let t = min(1, max(0, min(Double(tick) / 3, Double(10 - tick) / 3)))
        let progress = t * t * (3 - 2 * t)
        swallow = (5...6).contains(tick)
        // Lean by two art pixels, then dip one pixel on the held swallow.
        headOffset = CGSize(width: 0.72 * progress, height: (swallow ? 0.72 : 0.36) * progress)
        angle = tilt * progress
        let radians = angle * .pi / 180
        let dx = lip.x * 0.36 - 26, dy = lip.y * 0.36 - 25
        let billX: Double = pose == .front ? 89 : (pose == .turn ? 91 : 97)
        translation = CGPoint(x: Self.carry.x * (1 - progress) + headOffset.width + progress * (billX * 0.36 - 26 - dx * cos(radians) + dy * sin(radians)),
                              y: Self.carry.y * (1 - progress) + headOffset.height + progress * (52 * 0.36 - 25 - dx * sin(radians) - dy * cos(radians)))
    }
}

/// Screen-space source pixels, before the whole rig is mirrored. The two grips separate
/// for a worn-item interaction, e.g. a cup stays at waist level while glasses are straightened.
struct StreetWristPose: Equatable {
    let dx: Int
    let dy: Int
    let propDX: Int
    let propDY: Int
    let propAngle: Double

    init(gesture: String, handLift: Int, front: Bool, subject: String, heldFamily: Int?) {
        let lift = min(5, max(0, handLift))
        var x = 0
        var y = -lift * 2
        var angle = 0.0
        switch gesture {
        case "sip":
            x = front ? 0 : 1
            y = -(heldFamily == 2 ? lift / 2 : lift)
            angle = Double(-lift * 2)
        case "warm": x = front ? -1 : -2; y = -lift
            if heldFamily == 7 && subject == "held" { x -= lift; angle = Double((lift - 2) * 8) }
        case "fan": x = lift % 3 - 1; y = -lift; angle = Double(-22 + lift * 9)
        case "fanSwitch": x = 1; y = -lift; angle = Double(-10 + lift * 4)
        case "shade": x = 2; y -= 3
        case "brace": x = -2; y = -lift
        case "shake": x = lift.isMultiple(of: 2) ? -2 : 2; y = -lift; angle = Double(x * 5)
        case "adjust":
            x = front ? 1 : -2
            if subject == "eyes" { y = -13 }
            else if subject == "lowerFace" { y = -10 }
            else { y -= 1 }
        case "collar": x = front ? 1 : -4; y = -min(7,lift+2)
        case "pocket": x = -4; y = 2-lift/2
        case "wipe": x = lift-3; y -= 2
        case "look": x = 2; y = -lift
        case "checkBag": x = front ? -6 : -12; y = -lift/2
        case "zip": x = -3; y = 1-lift
        case "stretch": x = 2; y -= 2
        case "breathe": x = -1; y = -lift/2
        case "lower": x = 1
        default: break
        }
        if heldFamily == 6 || heldFamily == 8 {
            // The prop pivots around its grip; the second hand may reach up the shaft.
            propDX = 0
            propDY = 0
            propAngle = subject == "held" ? max(-2, min(2, Double(x))) : 0
        } else if subject == "held" {
            propDX = x; propDY = y; propAngle = angle
        } else {
            propDX = front ? 3 : 0; propDY = 0; propAngle = 0
        }
        dx = x
        dy = y
    }
}

#if canImport(SwiftUI)
/// The head and drink meet while the body and both feet stay planted.
struct StreetDuckBody: View {
    let asset: String
    let drink: DrinkContact?

    private var sprite: some View {
        Image(asset).resizable().interpolation(.none)
    }

    var body: some View {
        if let drink, drink.headOffset != .zero {
            GeometryReader { geometry in
                let unit = geometry.size.height / 36
                let neck = 22 * unit
                ZStack(alignment: .topLeading) {
                    sprite.mask(alignment: .bottom) { Rectangle().frame(height: geometry.size.height - neck) }
                    sprite.mask(alignment: .top) { Rectangle().frame(height: neck) }
                        .offset(x: drink.headOffset.width * unit, y: drink.headOffset.height * unit)
                }
            }
        } else {
            sprite
        }
    }
}

extension StreetUmbrella {
    /// Erase only the umbrella layer where opaque face, bill or cap pixels cover its shaft.
    /// The palm and grip are below the neckline and are painted in the foreground.
    static func hideBehindHead(in bodyCoordinates: GraphicsContext, bodyImage: Image, headwear: Image?, bob: Int) {
        var eraser = bodyCoordinates
        let tile = CGRect(x: 0, y: 0, width: 36, height: 36)
        eraser.clip(to: Path(CGRect(x: 0, y: 0, width: 36, height: headRows + bob)),
                    style: FillStyle(antialiased: false))
        eraser.blendMode = .destinationOut
        eraser.draw(eraser.resolve(bodyImage), in: tile)
        if let headwear { eraser.draw(eraser.resolve(headwear), in: tile) }
    }
}

#endif

#if canImport(UIKit)
@MainActor
enum WardrobeCells {
    private static let cache: NSCache<NSString, UIImage> = {
        let cache = NSCache<NSString, UIImage>()
        cache.totalCostLimit = 6 * 1024 * 1024
        cache.countLimit = 128
        return cache
    }()

    static func frame(_ item: WardrobeItem, pose: Int) -> Image? {
        guard (0..<item.slot.count).contains(item.index), WardrobePose(rawValue: pose) != nil else { return nil }
        let key = "\(item.id)-\(pose)" as NSString
        if let hit = cache.object(forKey: key) { return Image(uiImage: hit).interpolation(.none) }
        guard let atlas = UIImage(named: WardrobeAtlas.name(for: item))?.cgImage else { return nil }
        let cell = WardrobeAtlas.rect(index: item.index, pose: pose)
        guard let pixels = atlas.cropping(to: cell) else { return nil }
        let image = UIImage(cgImage: pixels, scale: 1, orientation: .up)
        cache.setObject(image, forKey: key, cost: pixels.bytesPerRow * pixels.height)
        return Image(uiImage: image).interpolation(.none)
    }
}

/// Clothes and both hands use the same 36×36 coordinate system as the underlying platypus.
/// The outer character view mirrors the complete rig when it walks to the left.
struct StreetWardrobeOverlay: View {
    let bodyAsset: String
    let items: [WardrobeItem]
    let front: Bool
    let walkFrame: Int?
    let handLift: Int
    let gesture: String

    private struct Cell {
        let item: WardrobeItem
        let image: Image
    }

    var beatTick = 0
    var subject: String = "held"
    var turning = false
    var reachTarget: CGPoint?

    var body: some View {
        let pose = WardrobePose(front: front, turning: turning, walkFrame: walkFrame)
        let bob = pose.bob
        let cells = items.compactMap { item in
            WardrobeCells.frame(item, pose: pose.rawValue).map { Cell(item: item, image: $0) }
        }
        let held = cells.first { $0.item.slot == .held }
        let gloves = cells.first { $0.item.slot == .hands }
        // A missing reading can merge old and new pieces in either order. The rain shell is always outermost.
        let outer = cells.first { $0.item.slot == .raincoat } ?? cells.first { $0.item.slot.count == 100 }
        let sleeve = outer?.item
        let family = held.map { $0.item.index / 5 }
        let wrist = StreetWristPose(gesture: gesture, handLift: handLift,
                                    front: front, subject: subject, heldFamily: family)
        let carriesUmbrella = StreetUmbrella.matches(family)
        let baseX = held != nil && !carriesUmbrella ? 26 : pose.gripX
        let sip = DrinkContact(family: family, gesture: gesture, subject: subject, pose: pose, tick: beatTick)
        let portable = held != nil && !carriesUmbrella
        let carry = portable ? DrinkContact.carry : CGPoint.zero
        let propDX = sip?.translation.x ?? (carry.x + CGFloat(wrist.propDX))
        let propDY = sip?.translation.y ?? (carry.y + CGFloat(wrist.propDY))
        let carrying = portable && subject == "held"
        let fingerInset = family == 5 ? 0 : 2
        let palmX = reachTarget.map { Int($0.x.rounded()) }
            ?? (carrying ? baseX + Int(propDX.rounded()) - fingerInset : baseX + wrist.dx)
        let palmY = reachTarget.map { Int($0.y.rounded()) }
            ?? (carrying ? 25 + bob + Int(propDY.rounded()) : 25 + bob + wrist.dy)
        return GeometryReader { geometry in
            let extra = carriesUmbrella ? geometry.size.height * CGFloat(StreetUmbrella.headroom) / 36 : 0
            Canvas { context, size in
                context.translateBy(x: 0, y: extra)
                context.scaleBy(x: geometry.size.width / 36, y: geometry.size.height / 36)
                let frame = CGRect(x: 0, y: 0, width: 36, height: 36)
                func draw(_ cell: Cell) {
                    context.draw(context.resolve(cell.image), in: frame)
                }
                // Tint the body's actual foot pixels so the leather boots keep each planted sole.
                if outer?.item.slot == .raincoat {
                    var boots = context
                    boots.clip(to: Path(CGRect(x: 0, y: 31 + bob, width: 36, height: 5)))
                    boots.addFilter(.colorMultiply(Color(red: 0.65, green: 0.41, blue: 0.30)))
                    boots.draw(boots.resolve(Image(bodyAsset).interpolation(.none)), in: frame)
                }
                if let outer { draw(outer) }
                let neckwear = cells.first { $0.item.slot == .neck }
                for slot in [WardrobeSlot.back, .neck, .lowerFace, .eyes] {
                    guard let cell = cells.first(where: { $0.item.slot == slot }) else { continue }
                    if slot == .eyes, neckwear != nil {
                        // Only one scarf can occupy the neck. Keep the glasses over the winter set.
                        var glasses = context
                        glasses.clip(to: Path(CGRect(x: 0, y: 0, width: 36, height: 18 + bob)))
                        glasses.draw(glasses.resolve(cell.image), in: frame)
                    } else {
                        if slot == .eyes, let sip {
                            var moving = context
                            moving.translateBy(x: sip.headOffset.width, y: sip.headOffset.height)
                            moving.draw(moving.resolve(cell.image), in: frame)
                        } else {
                            draw(cell)
                        }
                    }
                }
                guard outer != nil || held != nil || gloves != nil else { return }
                let restingArm = held == nil && (gesture == "stroll" || gesture == "rest")
                let shoulder = (front ? 13 : 15, 25 + bob)
                let swing = [0, 1, 2, 1][walkFrame ?? 0]
                let wristX = restingArm ? shoulder.0 + swing : palmX
                let wristY = restingArm ? 28 + bob : palmY
                let skin = Color(red: 171.0 / 255, green: 109.0 / 255, blue: 163.0 / 255)
                let fabric = sleeve.map(Self.sleeveColor) ?? skin
                let ink = Color(red: 0.16, green: 0.09, blue: 0.18)
                let palm = (wristX, wristY)

                func stroke(_ p: (Int,Int), _ q: (Int,Int), width: Int, color: Color) {
                    // Trace a capsule in the clothing pixel grid, retaining the original joint centers.
                    let scale = CGFloat(WardrobeAtlas.cellSize) / 36
                    let start = CGPoint(x: CGFloat(p.0) + 0.5, y: CGFloat(p.1) + 0.5)
                    let dx = CGFloat(q.0 - p.0), dy = CGFloat(q.1 - p.1)
                    let lengthSquared = dx * dx + dy * dy
                    let radius = CGFloat(width) / 2 - (color == ink ? 0.35 : 0)
                    let xRange = Int(floor((min(start.x, start.x + dx) - radius) * scale))..<Int(ceil((max(start.x, start.x + dx) + radius) * scale))
                    let yRange = Int(floor((min(start.y, start.y + dy) - radius) * scale))..<Int(ceil((max(start.y, start.y + dy) + radius) * scale))
                    var path = Path()
                    for y in yRange {
                        var first: Int?
                        var last = 0
                        for x in xRange {
                            let rx = (CGFloat(x) + 0.5) / scale - start.x
                            let ry = (CGFloat(y) + 0.5) / scale - start.y
                            let projection = lengthSquared > 0 ? min(1, max(0, (rx * dx + ry * dy) / lengthSquared)) : 0
                            let ex = rx - projection * dx, ey = ry - projection * dy
                            if ex * ex + ey * ey <= radius * radius {
                                if first == nil { first = x }
                                last = x
                            }
                        }
                        if let first {
                            path.addRect(CGRect(x: CGFloat(first) / scale, y: CGFloat(y) / scale,
                                                width: CGFloat(last - first + 1) / scale, height: 1 / scale))
                        }
                    }
                    context.fill(path, with:.color(color), style:FillStyle(antialiased:false))
                }
                // When adjusting a scarf or spectacles the far hand continues carrying the prop.
                let propGrip = (baseX + Int(propDX.rounded()), 25 + bob + Int(propDY.rounded()))
                let freeingHand = held != nil && (subject != "held" || gesture == "warm" || gesture == "brace")
                let palmSpacing = family == 7 && gesture == "warm" ? 5 : (front ? 3 : 2)
                let secondPalm = freeingHand ? (propGrip.0 + palmSpacing, propGrip.1 - 1) : (24, 25+bob)
                // A far glove behind the near grip is occluded. Painting both there creates a second cuff
                // poking out of the hand when the view changes from profile to three-quarter.
                let handsApart = max(abs(secondPalm.0 - palm.0), abs(secondPalm.1 - palm.1)) > 3
                let secondHand = (freeingHand || (front && gloves != nil)) && handsApart
                if secondHand {
                    let farShoulder = (pose.farShoulderX, 21 + bob)
                    stroke(farShoulder, secondPalm, width: 4, color: ink)
                    stroke(farShoulder, secondPalm, width: 2, color: fabric)
                }
                drawSleeve(in: context, from: shoulder, to: palm, fabric: fabric,
                           short: sleeve?.slot == .tee, skin: skin, ink: ink)
                if let held {
                    func atGrip(_ source: GraphicsContext) -> GraphicsContext {
                        var prop = source
                        prop.translateBy(x: CGFloat(baseX) + propDX, y: CGFloat(25 + bob) + propDY)
                        prop.rotate(by: .degrees(sip?.angle ?? wrist.propAngle))
                        prop.translateBy(x: CGFloat(-baseX), y: CGFloat(-25-bob))
                        return prop
                    }
                    if carriesUmbrella {
                        context.drawLayer { layer in
                            let prop = atGrip(layer)
                            prop.draw(prop.resolve(held.image), in: frame.offsetBy(dx: 0, dy: -CGFloat(StreetUmbrella.lift)))
                            StreetUmbrella.hideBehindHead(in: layer, bodyImage: Image(bodyAsset).interpolation(.none),
                                                        headwear: neckwear?.image, bob: bob)
                        }
                    } else {
                        let prop = atGrip(context)
                        prop.draw(prop.resolve(held.image), in: frame)
                    }
                    let prop = atGrip(context)
                    if family == 5 && subject == "held" && ["fanSwitch", "lift"].contains(gesture) {
                        // Replace only the rotor face; the casing and switch stay fixed in the hand.
                        var rotor = prop
                        rotor.translateBy(x: 83 * 0.36, y: 53 * 0.36 + CGFloat(bob))
                        rotor.fill(Path(ellipseIn: CGRect(x: -3.5, y: -3.5, width: 7, height: 7)),
                                   with: .color(Color(red: 0.88, green: 0.95, blue: 0.85)))
                        rotor.rotate(by: .degrees(Double(beatTick) * 43))
                        for _ in 0..<3 {
                            rotor.fill(Path(roundedRect: CGRect(x: -0.8, y: -3.1, width: 1.8, height: 2.9),
                                            cornerRadius: 0.55), with: .color(Color(red: 0.26, green: 0.50, blue: 0.53)))
                            rotor.rotate(by: .degrees(120))
                        }
                        rotor.fill(Path(ellipseIn: CGRect(x: -0.65, y: -0.65, width: 1.3, height: 1.3)),
                                   with: .color(.yellow))
                    }
                    if family == 7 && subject == "held" && gesture == "warm" {
                        // A small puff rises as the duck rolls the warmer between its palms.
                        let rise = CGFloat(beatTick % 6) * 0.45
                        prop.fill(Path(CGRect(x: 29, y: 20 - rise, width: 0.6, height: 1.2)),
                                  with: .color(.white.opacity(0.65)))
                    }
                    if carriesUmbrella && subject == "held" && gesture == "shake" {
                        let fall = CGFloat(beatTick % 6)
                        for edge in [-10, 10] {
                            prop.fill(Path(CGRect(x: CGFloat(front ? 18 : 22) + CGFloat(edge),
                                                  y: CGFloat(bob) - 1 + fall, width: 0.65, height: 1.2)),
                                      with: .color(family == 8 ? .white : .cyan))
                        }
                    }
                    if sip?.swallow == true {
                        // A brief feather fold under the jaw reads as a gulp while the lip stays planted.
                        let x = front ? 20 : 23
                        stroke((x,20 + bob), (x + 2,21 + bob), width: 1,
                               color: Color(red: 0.52, green: 0.32, blue: 0.49))
                    }
                }
                if secondHand {
                    if let gloves {
                        var farHand = context
                        farHand.translateBy(x: CGFloat(secondPalm.0-pose.gripX), y: CGFloat(secondPalm.1-25-bob))
                        farHand.draw(farHand.resolve(gloves.image), in: frame)
                    } else {
                        stroke(secondPalm, (secondPalm.0,secondPalm.1+1), width: 3, color: ink)
                        stroke(secondPalm, (secondPalm.0,secondPalm.1+1), width: 1, color: skin)
                    }
                }
                if let gloves {
                    var hand = context
                    hand.translateBy(x: CGFloat(wristX-pose.gripX), y: CGFloat(wristY-25-bob))
                    hand.draw(hand.resolve(gloves.image), in: frame)
                } else {
                    stroke(palm, (palm.0,palm.1+1), width:4, color:ink)
                    stroke(palm, (palm.0,palm.1+1), width:2, color:skin)
                }
            }
            .frame(width: geometry.size.width * 1.4, height: geometry.size.height + extra)
            .offset(y: -extra)
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    /// The shoulder stays round while the cuff follows the grip at any angle.
    private func drawSleeve(in context: GraphicsContext, from shoulder: (Int, Int), to palm: (Int, Int),
                            fabric: Color, short: Bool, skin: Color, ink: Color) {
        var layer = context
        let dx = CGFloat(palm.0 - shoulder.0)
        let dy = CGFloat(palm.1 - shoulder.1)
        let length = max(3, hypot(dx, dy))
        layer.translateBy(x: CGFloat(shoulder.0) + 0.5, y: CGFloat(shoulder.1) + 0.5)
        layer.rotate(by: .radians(atan2(dy, dx)))
        let end = short ? length * 0.62 : length - 0.6
        func panel(_ points: [CGPoint], _ color: Color, outline: Bool = false) {
            var path = Path()
            path.addLines(points)
            path.closeSubpath()
            layer.fill(path, with: .color(color), style: FillStyle(antialiased: false))
            if outline {
                layer.stroke(path, with: .color(ink), style: StrokeStyle(lineWidth: 0.36, lineJoin: .round))
            }
        }
        if short {
            panel([CGPoint(x: 0, y: -1.4), CGPoint(x: length, y: -1.2),
                   CGPoint(x: length, y: 1.2), CGPoint(x: 0, y: 1.4)], skin, outline: true)
        }
        panel([CGPoint(x: -2.8,y: 0), CGPoint(x: -2,y: -2), CGPoint(x: 0,y: -2.9),
               CGPoint(x: end * 0.6,y: -2.5), CGPoint(x: end,y: -1.9), CGPoint(x: end,y: 2),
               CGPoint(x: end * 0.5,y: 2.8), CGPoint(x: 0,y: 2.9), CGPoint(x: -2,y: 2)], fabric, outline: true)
        panel([CGPoint(x: -2,y: 0), CGPoint(x: -1,y: -1.8), CGPoint(x: 0.5,y: -2.3),
               CGPoint(x: 1.3,y: -1.5), CGPoint(x: -0.5,y: -1.2)], .white.opacity(0.32))
        panel([CGPoint(x: -2,y: 1), CGPoint(x: 0,y: 1.8), CGPoint(x: end,y: 1),
               CGPoint(x: end,y: 1.9), CGPoint(x: 0,y: 2.7)], ink.opacity(0.38))
        panel([CGPoint(x: end - 1.2,y: -2.1), CGPoint(x: end,y: -2),
               CGPoint(x: end,y: 2), CGPoint(x: end - 1.2,y: 2.2)],
              Color(red: 1, green: 0.87, blue: 0.56), outline: true)
    }

    // RGB triplets are exported alongside the five garment atlases, in catalog order.
    private static let fabricColors = NSDataAsset(name: "WardrobeFabrics")?.data

    private static func sleeveColor(_ garment: WardrobeItem) -> Color {
        guard let family = WardrobeSlot.allCases.firstIndex(of: garment.slot),
              let data = fabricColors, (0..<garment.slot.count).contains(garment.index) else { return .clear }
        let start = (family * 100 + garment.index) * 3
        guard start + 2 < data.count else { return .clear }
        return Color(red: Double(data[start]) / 255, green: Double(data[start + 1]) / 255,
                     blue: Double(data[start + 2]) / 255)
    }
}
#endif
