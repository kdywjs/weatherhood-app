import Foundation

enum StreetActionCategory: CaseIterable {
    case clothing, accessory, weather
}

/// A delayed chase in page widths. Retarget from the position already reached when a drag reverses.
struct StreetPageFollow {
    private(set) var target = 0.0
    private var origin = 0.0
    private var departure = -Double.infinity
    private let speed = 0.96
    var arrival: TimeInterval { departure + abs(target - origin) / speed }
    var facesLeft: Bool { target < origin }

    func position(at time: TimeInterval) -> Double {
        let travelled = min(abs(target - origin), max(0, time - departure) * speed)
        return origin + (facesLeft ? -travelled : travelled)
    }

    mutating func follow(_ page: Double, at time: TimeInterval, still: Bool) {
        let goal = min(1, max(0, page))
        if still {
            origin = goal
            target = goal
            departure = -Double.infinity
        } else if target != goal {
            let current = position(at: time)
            // A continuous drag keeps its first reaction beat. A jog in progress turns immediately.
            let start = time > arrival + 0.12 ? time + 0.13 : max(time, departure)
            origin = current
            target = goal
            departure = start
        }
    }

    func isJogging(at time: TimeInterval) -> Bool { time >= departure && time < arrival }

    func breathing(at time: TimeInterval) -> Double {
        let seconds = time - arrival
        guard seconds >= 0, seconds < 1.2 else { return 0 }
        return (1 - cos(seconds * .pi / 0.3)) / 2 * (1 - seconds / 1.2)
    }
}

struct StreetNPCPose {
    var beatTick = 0
    var forwardLean = 0.0
    var breathing = 0.0
    var reachTarget: CGPoint? = nil
    let offsetPixels: Int
    let facesLeft: Bool
    let front: Bool
    let walkFrame: Int?
    let turning: Bool
    let blinking: Bool
    var bodyAsset: String {
        if turning { return "PlatypusTurning" }
        if front { return blinking ? "PlatypusBlink" : "PlatypusIdle" }
        return "PlatypusWalk\(walkFrame ?? 0)"
    }
    let handLift: Int
    let gesture: String
    let bobPixels: Int
    let subject: String
    let category: StreetActionCategory
    let actionID: Int
}

/// Builds a daily wardrobe, then plays a deterministic sequence of short visits along the pavement.
struct StreetNPC {
    static let cycleDuration: TimeInterval = 24
    let items: [WardrobeItem]
    var subjects: [String] { performers.map(\.name) }
    private let performers: [Performer]
    private let firstAction: Int
    private let startingDirection: Int

    init(temperature: Double?, precipitation: String?, sunnyDay: Bool, overcast: Bool = false, windy: Bool,
         poorAir: Bool, seed: String, previewHeldFamily: Int? = nil) {
        let precip = WeatherEffectConfiguration.normalizedPrecipitation(precipitation)
        let dry = precip == "none"
        let wet = precip == "rain" || precip == "rain_snow"
        let snow = precip == "snow"
        let sun = dry && sunnyDay
        let outfit = StreetOutfit(temperature: temperature)
        var wardrobe: [WardrobeItem] = []
        var actors: [Performer] = []

        // Swift's Hasher is randomized between launches. Each independent slot uses a stable salt.
        func choice(_ salt: String, _ count: Int) -> Int {
            var hash: UInt64 = 14695981039346656037
            for byte in (seed + "|" + salt).utf8 { hash = (hash ^ UInt64(byte)) &* 1099511628211 }
            return Int(hash % UInt64(count))
        }
        func equip(_ slot: WardrobeSlot, _ category: StreetActionCategory, _ vocabulary: Vocabulary,
                   index: Int? = nil, visible: Bool = true) {
            wardrobe.append(WardrobeItem(slot: slot, index: index ?? choice(slot.rawValue, slot.count)))
            if visible { actors.append(Performer(slot.rawValue, category, vocabulary)) }
        }

        switch outfit {
        case .tee: equip(.tee, .clothing, .summerShirt, visible: !wet)
        case .longSleeve: equip(.longSleeve, .clothing, .sleeves, visible: !wet)
        case .jacket: equip(.jacket, .clothing, .jacket, visible: !wet)
        case .puffer: equip(.puffer, .clothing, .puffer, visible: !wet)
        case nil: break
        }
        if wet { equip(.raincoat, .clothing, .raincoat) }
        if sun { equip(.eyes, .accessory, .glasses) }
        if poorAir { equip(.lowerFace, .accessory, .mask) }
        if outfit == .puffer {
            // The first five neck tiles are light cowls. The remaining tiles include a wool hat.
            equip(.neck, .accessory, .scarf, index: 5 + choice("neck", WardrobeSlot.neck.count - 5))
            equip(.hands, .accessory, .gloves)
        } else if dry && overcast && outfit == .jacket {
            equip(.neck, .accessory, .scarf, index: choice("cloud scarf", 5))
        }
        if dry && choice("bag", 3) != 0 { equip(.back, .accessory, .bag) }

        let families: [Int]
        if wet { families = [6] }
        else if snow { families = [8] }
        else if !dry { families = [] }
        else {
            switch outfit {
            case .puffer: families = poorAir ? [7] : [0, 1, 7, 9]
            case .tee: families = poorAir ? [4, 5] : [2, 3, 4, 5]
            case .jacket, .longSleeve: families = poorAir ? [] : [1, 3, 9]
            case nil: families = []
            }
        }
        if !families.isEmpty {
            let family = previewHeldFamily.flatMap { families.contains($0) ? $0 : nil }
                ?? families[choice("held family", families.count)]
            let index = family * 5 + choice("held design", 5)
            equip(.held, .accessory, Self.heldVocabulary[family], index: index)
            // Show the prop in use on the first visit instead of delaying it behind other subjects.
            actors.insert(actors.removeLast(), at: 0)
        }

        let weather: Vocabulary
        if wet { weather = windy ? .windRain : .rain }
        else if snow { weather = .snow }
        else if windy { weather = .wind }
        else if poorAir { weather = .dust }
        else if sun { weather = .sun }
        else if outfit == .puffer { weather = .cold }
        else if outfit == .tee { weather = .heat }
        else { weather = .street }
        actors.append(Performer("weather", .weather, weather))
        items = wardrobe
        performers = actors
        firstAction = choice("first performance", 64)
        startingDirection = choice("initial direction", 2) == 0 ? 1 : -1
    }

    /// Per eligible subject: eight distinct arrival beats and eight interaction scores.
    static func actionCount(per category: StreetActionCategory) -> Int { routes.count * scores.count }

    func pose(elapsed: TimeInterval, reducedMotion: Bool = false) -> StreetNPCPose {
        let period = Self.cycleDuration * Double(performers.count * 64)
        let time = elapsed.isFinite && !reducedMotion ? max(0, elapsed).truncatingRemainder(dividingBy: period) : 0
        let visit = Int(time / Self.cycleDuration)
        let actorIndex = visit % performers.count
        let actor = performers[actorIndex]
        // 17 and 64 are coprime: each subject receives every score before repeating.
        let actionID = (firstAction + actorIndex * 11 + (visit / performers.count) * 17) % 64
        let route = Self.routes[actionID / 8]
        let score = Self.scores[actionID % 8]
        let facing = startingDirection * (visit.isMultiple(of: 2) ? 1 : -1)
        let tick = Int(time.truncatingRemainder(dividingBy: Self.cycleDuration) * 12)
        let v = actor.vocabulary

        func make(_ action: Beat, _ offset: Int, _ direction: Int, walk: Int? = nil,
                  front: Bool = true, beatTime: Int = 0, from previous: Beat? = nil,
                  turning: Bool = false, blinking: Bool = false) -> StreetNPCPose {
            var lift = action.lift(at: beatTime)
            if let previous, beatTime < 3 {
                let origin = previous.lift(at: 10)
                lift = origin + Int((Double(lift - origin) * Double(beatTime + 1) / 4).rounded())
            }
            return StreetNPCPose(beatTick: beatTime, offsetPixels: offset, facesLeft: direction < 0, front: front, walkFrame: walk,
                                 turning: turning, blinking: blinking, handLift: lift, gesture: action.rawValue, bobPixels: 0,
                                 subject: actor.name, category: actor.category, actionID: actionID)
        }
        if reducedMotion { return make(.rest, 0, 1) }

        let out = tick < 48
        let returning = (144..<192).contains(tick)
        let destination = route.legs.reduce(0, +) * 8 * facing
        if out || returning {
            let walkingTick = out ? tick : tick - 144
            let step = walkingTick / 2
            let segment = step / 4
            let direction = out ? route.legs[segment] : -route.legs[5 - segment]
            let previous = out ? route.legs.prefix(segment).reduce(0, +) : -route.legs.suffix(segment).reduce(0, +)
            let x = (out ? 0 : destination) + (previous * 8 + direction * (step % 4) * 2) * facing
            if direction == 0 {
                let prior = out ? route.legs.prefix(segment).last(where: { $0 != 0 })
                    : route.legs.suffix(segment).first(where: { $0 != 0 }).map { -$0 }
                return make(.look, x, (prior ?? 1) * facing, front: false)
            }
            return make(.stroll, x, direction * facing, walk: step % 4, front: false)
        }

        let atDestination = tick < 144
        let offset = atDestination ? destination : 0
        let local = atDestination ? tick - 48 : tick - 192
        let arrival = atDestination ? (route.legs.last(where: { $0 != 0 }) ?? 1) :
            -(route.legs.first(where: { $0 != 0 }) ?? 1)
        // The 8-second stop has two arrival beats, six related gestures, then a low-hand departure.
        let steps = atDestination ? score : Self.scores[(actionID + 3) % 8]
        func beat(_ slot: Int) -> Beat {
            switch slot {
            case 0: route.arrival
            case 1: route.settle
            case 2...7: v.beat(steps[slot - 2])
            default: .lower
            }
        }
        let slot = min(8, local / 11)
        // Turn to the viewer once, hold that stance, then rotate back to profile for the first
        // directed action (e.g. sipping). Individual hand gestures do not flip the whole body.
        let directedBeat = steps.firstIndex { !v.beat($0).facesFront }
        let profileStart = directedBeat.map { 11 * (2 + $0) } ?? 77
        let front = (3..<profileStart).contains(local)
        let turning = (3..<5).contains(local) || (profileStart - 2..<profileStart).contains(local)
        let blinking = front && !turning && (local == 17 || local == 18)
        let direction = (local < profileStart - 2 ? arrival : -arrival) * facing
        return make(beat(slot), offset, direction, front: front, beatTime: local % 11,
                    from: slot == 0 ? .stroll : beat(slot - 1), turning: turning, blinking: blinking)
    }

    private struct Performer {
        let name: String
        let category: StreetActionCategory
        let vocabulary: Vocabulary
        init(_ name: String, _ category: StreetActionCategory, _ vocabulary: Vocabulary) {
            self.name = name
            self.category = category
            self.vocabulary = vocabulary
        }
    }

    private enum Beat: String {
        case warm, sip, lift, lower, fan, fanSwitch, shade, brace, shake, adjust, collar, pocket
        case wipe, look, checkBag, zip, stretch, breathe, stroll, rest

        var facesFront: Bool {
            switch self {
            case .sip, .fan, .shade, .brace, .checkBag, .pocket, .stroll: false
            default: true
            }
        }

        func lift(at tick: Int) -> Int {
            switch self {
            case .fan: [1, 3, 5, 3][tick % 4]
            case .shake: [1, 2, 3, 2][tick % 4]
            case .wipe: [3, 4, 5, 4][(tick / 2) % 4]
            case .warm, .breathe: 2 + (tick / 6) % 2
            case .lift, .zip: min(4, 1 + tick / 2)
            case .lower: max(0, 3 - tick / 3)
            case .sip, .shade: 5
            case .collar, .stretch: 4
            case .adjust, .brace, .checkBag, .fanSwitch: 3
            case .look: 1
            case .rest, .pocket, .stroll: 0
            }
        }
    }

    private struct Route {
        let legs: [Int]
        let arrival, settle: Beat
        init(_ legs: [Int], _ arrival: Beat, _ settle: Beat) {
            self.legs = legs
            self.arrival = arrival
            self.settle = settle
        }
    }
    private static let routes = [
        Route([1, 1, 0, -1, 1, 1], .look, .stretch),
        Route([-1, 1, 1, 0, 1, 0], .stretch, .adjust),
        Route([1, 0, 1, 0, -1, 0], .adjust, .breathe),
        Route([-1, -1, 0, 1, 0, 1], .breathe, .look),
        Route([1, -1, 0, -1, -1, 0], .shake, .lower),
        Route([0, -1, 0, 1, 1, 1], .lower, .stretch),
        Route([1, 0, -1, -1, 0, -1], .stretch, .shake),
        Route([0, 1, 1, -1, 0, 1], .look, .adjust)
    ]

    /// Ordered gesture roles in an interaction. Their meanings come from the item being used.
    private enum Role { case ready, use, inspect, finish, look, relax }
    private static let scores: [[Role]] = [
        [.ready,.inspect,.use,.use,.finish,.relax], [.look,.ready,.use,.finish,.inspect,.relax],
        [.inspect,.ready,.use,.look,.use,.finish], [.ready,.use,.finish,.look,.inspect,.relax],
        [.relax,.inspect,.ready,.use,.finish,.look], [.ready,.look,.inspect,.use,.finish,.relax],
        [.look,.inspect,.ready,.use,.use,.finish], [.inspect,.ready,.use,.finish,.relax,.look]
    ]

    private struct Vocabulary {
        let ready, use, inspect, finish: Beat
        init(_ ready: Beat, _ use: Beat, _ inspect: Beat, _ finish: Beat) {
            self.ready = ready
            self.use = use
            self.inspect = inspect
            self.finish = finish
        }
        func beat(_ role: Role) -> Beat {
            switch role {
            case .ready: ready
            case .use: use
            case .inspect: inspect
            case .finish: finish
            case .look: .look
            case .relax: .breathe
            }
        }
        static let summerShirt = Self(.lift, .wipe, .adjust, .lower)
        static let sleeves = Self(.lift, .adjust, .stretch, .lower)
        static let jacket = Self(.collar, .zip, .pocket, .lower)
        static let puffer = Self(.collar, .warm, .zip, .pocket)
        static let raincoat = Self(.collar, .shake, .zip, .lower)
        static let glasses = Self(.lift, .shade, .adjust, .lower)
        static let mask = Self(.lift, .adjust, .breathe, .lower)
        static let scarf = Self(.lift, .collar, .warm, .lower)
        static let gloves = Self(.lift, .warm, .adjust, .pocket)
        static let bag = Self(.adjust, .checkBag, .zip, .lower)
        static let drink = Self(.lift, .sip, .warm, .lower)
        static let icedDrink = Self(.lift, .sip, .adjust, .lower)
        static let foldingFan = Self(.lift, .fan, .adjust, .lower)
        // Switch on the motor and lift it towards the face. Only a folding fan needs a sweeping wrist.
        static let motorFan = Self(.fanSwitch, .lift, .adjust, .lower)
        static let umbrella = Self(.lift, .brace, .adjust, .shake)
        static let warmer = Self(.lift, .warm, .pocket, .lower)
        static let thermos = Self(.adjust, .sip, .lift, .lower)
        static let sun = Self(.lift, .shade, .wipe, .lower)
        static let heat = Self(.stretch, .wipe, .lift, .lower)
        static let cold = Self(.collar, .warm, .shake, .lower)
        static let rain = Self(.lift, .brace, .shake, .lower)
        static let windRain = Self(.lift, .brace, .collar, .lower)
        static let snow = Self(.lift, .brace, .shake, .adjust)
        static let wind = Self(.adjust, .brace, .stretch, .lower)
        static let dust = Self(.lift, .adjust, .breathe, .lower)
        static let street = Self(.stretch, .breathe, .adjust, .lower)
    }
    private static let heldVocabulary: [Vocabulary] = [
        .drink, .drink, .icedDrink, .icedDrink, .foldingFan, .motorFan, .umbrella, .warmer, .umbrella, .thermos
    ]
}
