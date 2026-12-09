import SwiftUI

/// Foot positions use fractions so they follow the same stretching as the painted background.
struct ShopLocation: Equatable {
    var x: Double
    var feet: Double

    init(x: Double, feet: Double) {
        self.x = x
        self.feet = feet
    }

    init(pixelX: Double, pixelFeet: Double) {
        self.init(x: pixelX / WeatherSceneLandmarks.plate.width, feet: pixelFeet / WeatherSceneLandmarks.plate.height)
    }

    func toward(_ other: Self, by fraction: Double) -> Self {
        Self(x: x + (other.x - x) * fraction, feet: feet + (other.feet - feet) * fraction)
    }
}

struct WeatherSceneLandmarks {
    static let plate = CGSize(width: 358, height: 720)
    enum Hinge { case left, right }

    let pavement: ShopLocation
    let doorstep: ShopLocation
    let inside: ShopLocation
    let doorRect: CGRect
    let hinge: Hinge
    var doorstepScale = 1.0

    var entersLeft: Bool { inside.x < doorstep.x }

    /// Keep the street and its cast in one coordinate system above the measured playback panel.
    func displayHeight(fullHeight: CGFloat, panelTop: CGFloat?) -> CGFloat {
        guard let panelTop, panelTop > 12 else { return fullHeight }
        let lowest = max(pavement.feet, doorstep.feet, inside.feet)
        return max(1, min(fullHeight, (panelTop - 12) / lowest))
    }

    /// Fit through the painted opening at both compact and regular display widths.
    func fittingDoor(spriteHeight: CGFloat, viewportWidth: CGFloat, plateHeight: CGFloat) -> Self {
        var result = self
        let heightScale = doorRect.height / Self.plate.height * plateHeight * 0.90 / spriteHeight
        let widthScale = doorRect.width / Self.plate.width * viewportWidth / (spriteHeight * 0.72)
        result.doorstepScale = min(1, heightScale, widthScale)
        return result
    }
}

private extension Array where Element == WardrobeItem {
    var umbrella: WardrobeItem? {
        first { $0.slot == .held && StreetUmbrella.matches($0.index / 5) }
    }
    var shirt: WardrobeSlot? {
        first { [.tee, .longSleeve, .jacket, .puffer].contains($0.slot) }?.slot
    }
}

/// Each signal must be present in both adjacent readings to describe a change.
struct ShopSignals: Equatable {
    let precipitation: Bool
    let temperature: Bool

    func continuous(since previous: Self) -> Self {
        Self(precipitation: previous.precipitation && precipitation,
             temperature: previous.temperature && temperature)
    }

    func startingItems(from previous: [WardrobeItem], to next: [WardrobeItem]) -> [WardrobeItem] {
        func synchronize(_ slot: WardrobeSlot) -> Bool {
            switch slot {
            case .tee, .longSleeve, .jacket, .puffer, .neck, .hands: return !temperature
            case .raincoat, .eyes, .back, .held: return !precipitation
            case .lowerFace: return false
            }
        }
        return previous.filter { !synchronize($0.slot) } + next.filter { synchronize($0.slot) }
    }
}

enum ShopAction {
    case notice, walk, openDoor, enter, inside, leave, closeDoor, unfold, fold, zip
}

struct ShopFrame {
    var place: ShopLocation
    var scale = 1.0
    var visible = 1.0
    var door = 0.0
    var dressed = false
    var carriesUmbrella = false
    var spread = 0.0
}

struct CornerShopVisit {
    struct Step {
        let action: ShopAction
        let duration: TimeInterval
        let end: ShopFrame
    }

    let landmarks: WeatherSceneLandmarks
    let previous: [WardrobeItem]
    let next: [WardrobeItem]
    let start: ShopFrame
    let steps: [Step]
    let changesUmbrella: Bool
    var duration: TimeInterval { steps.reduce(0) { $0 + $1.duration } }

    init?(previous observed: [WardrobeItem], next: [WardrobeItem], origin: ShopLocation,
          signals: ShopSignals, landmarks: WeatherSceneLandmarks, finishingEntry: Bool = false) {
        let previous = signals.startingItems(from: observed, to: next)
        let oldUmbrella = previous.umbrella
        let newUmbrella = next.umbrella
        let coatChanged = previous.shirt != nil && next.shirt != nil && previous.shirt != next.shirt
        let raincoatChanged = previous.contains { $0.slot == .raincoat } != next.contains { $0.slot == .raincoat }
        guard finishingEntry || (oldUmbrella == nil) != (newUmbrella == nil) || coatChanged || raincoatChanged else { return nil }
        self.landmarks = landmarks
        self.previous = previous
        self.next = next
        changesUmbrella = (oldUmbrella == nil) != (newUmbrella == nil)
        var frame = ShopFrame(place: origin, carriesUmbrella: oldUmbrella != nil, spread: oldUmbrella == nil ? 0 : 1)
        start = frame
        var plan: [Step] = []
        func step(_ action: ShopAction, _ duration: TimeInterval, _ update: (inout ShopFrame) -> Void = { _ in }) {
            update(&frame)
            plan.append(Step(action: action, duration: duration, end: frame))
        }
        func walk(to place: ShopLocation, scale: Double = 1) {
            let distance = hypot(frame.place.x - place.x, (frame.place.feet - place.feet) * 2)
            step(.walk, max(0.22, min(0.8, distance / 0.36))) {
                $0.place = place
                $0.scale = scale
            }
        }

        step(.notice, 0.18)
        walk(to: landmarks.doorstep, scale: landmarks.doorstepScale)
        if oldUmbrella != nil { step(.fold, 0.34) { $0.spread = 0 } }
        step(.openDoor, 0.24) { $0.door = 1 }
        step(.enter, 0.56) {
            $0.place = landmarks.inside
            $0.visible = 0
            $0.scale = landmarks.doorstepScale * 0.78
        }
        // Exchange every item together only after the last pixel has crossed the jamb.
        step(.inside, 0.32) {
            $0.dressed = true
            $0.carriesUmbrella = newUmbrella != nil
        }
        step(.leave, 0.56) {
            $0.place = landmarks.doorstep
            $0.visible = 1
            $0.scale = landmarks.doorstepScale
        }
        step(.closeDoor, 0.24) { $0.door = 0 }
        if newUmbrella != nil { step(.unfold, 0.40) { $0.spread = 1 } }
        if coatChanged { step(.zip, 0.24) }
        walk(to: landmarks.pavement)
        steps = plan
    }

    /// The route through the entrance depends only on the outfit already worn. A new selection
    /// can change what is fetched without teleporting the actor or replaying the approach.
    func retargetBeforeExchange(to outfit: [WardrobeItem], elapsed: TimeInterval) -> Self? {
        guard !sample(elapsed: elapsed).0.dressed else { return nil }
        return Self(previous: previous, next: outfit, origin: start.place,
                    signals: ShopSignals(precipitation: true, temperature: true),
                    landmarks: landmarks, finishingEntry: true)
    }

    func sample(elapsed: TimeInterval) -> (ShopFrame, StreetNPCPose) {
        var begin = start
        var remainder = max(0, elapsed)
        for (index, step) in steps.enumerated() {
            if remainder < step.duration || index == steps.count - 1 {
                let t = min(remainder / step.duration, 1)
                let end = step.end
                let blend = { (a: Double, b: Double) in a + (b - a) * t }
                var frame = t < 1 ? begin : end
                frame.place = begin.place.toward(end.place, by: t)
                frame.scale = blend(begin.scale, end.scale)
                frame.visible = blend(begin.visible, end.visible)
                frame.door = blend(begin.door, end.door)
                frame.spread = blend(begin.spread, end.spread)
                let walking = [.walk, .enter, .leave].contains(step.action)
                let dx = end.place.x - begin.place.x
                let facingLeft = walking ? dx < 0 : (step.action == .openDoor || step.action == .fold ? landmarks.entersLeft : !landmarks.entersLeft)
                let travel = hypot(frame.place.x - begin.place.x, (frame.place.feet - begin.place.feet) * 2)
                let walkFrame = walking ? Int(travel * 60) % 4 : 0
                let gesture: String
                let hand: Int
                switch step.action {
                case .fold, .unfold: gesture = "brace"; hand = 2
                case .zip: gesture = "zip"; hand = Int((t * 4).rounded())
                case .notice: gesture = "look"; hand = 1
                default: gesture = "stroll"; hand = 0
                }
                let pose = StreetNPCPose(offsetPixels: 0, facesLeft: facingLeft, front: step.action == .zip,
                                         walkFrame: walkFrame, turning: false, blinking: false, handLift: hand,
                                         gesture: gesture, bobPixels: 0, subject: "held", category: .weather,
                                         actionID: index)
                return (frame, pose)
            }
            remainder -= step.duration
            begin = step.end
        }
        preconditionFailure("A shop visit always contains a walk home")
    }

    func items(at frame: ShopFrame) -> [WardrobeItem] {
        let outfit = frame.dressed ? next : previous
        guard frame.spread < 1 else { return outfit }
        return outfit.filter { !($0.slot == .held && StreetUmbrella.matches($0.index / 5)) }
    }

    func foldedUmbrella(at frame: ShopFrame) -> WardrobeItem? {
        guard frame.carriesUmbrella, frame.spread < 1 else { return nil }
        return (frame.dressed ? next : previous).umbrella
    }
}

#if canImport(UIKit)
/// All twenty streets share this visit; each supplies its own painted entrance.
struct StreetWeatherScene<Actor: View>: View {
    let landmarks: WeatherSceneLandmarks
    let npc: StreetNPC
    let signals: ShopSignals
    let still: Bool
    let page: Double
    let artwork: String
    let viewport: CGSize
    let plateHeight: CGFloat
    let topInset: CGFloat
    let height: CGFloat
    @ViewBuilder let actor: (CGFloat, [WardrobeItem], StreetNPCPose) -> Actor

    @State private var worn: StreetNPC?
    @State private var latest: StreetNPC?
    @State private var latestSignals = ShopSignals(precipitation: false, temperature: false)
    @State private var visit: CornerShopVisit?
    @State private var visitStart: Date?
    @State private var settled = Date()
    @State private var follow = StreetPageFollow()
    @State private var departureOffset: CGFloat = 0
    @State private var leftHomeAt: TimeInterval = 0
    @State private var restingOnWeekly = false

    private struct Input: Equatable {
        let items: [WardrobeItem]
        let signals: ShopSignals
        let still: Bool
    }
    var body: some View {
        let chasing = follow.target != 0 || Date.timeIntervalSinceReferenceDate < follow.arrival + 1.2
        let paused = still || restingOnWeekly || (follow.target == 1 && !follow.arrival.isFinite)
        TimelineView(.animation(minimumInterval: (chasing || visit != nil) ? 1 / 30 : 1 / 12, paused: paused)) { tick in
            stage(at: tick.date)
        }
        .onChange(of: page, initial: true) { _, goal in
            let now = Date()
            let time = now.timeIntervalSinceReferenceDate
            if follow.target == 0, follow.position(at: time) == 0, goal > 0 {
                leftHomeAt = time
                let active = worn ?? npc
                let pose = active.pose(elapsed: max(0, now.timeIntervalSince(settled)), reducedMotion: still)
                departureOffset = CGFloat(pose.offsetPixels) * height / 36
                if let current = visit, let start = visitStart {
                    let sample = current.sample(elapsed: now.timeIntervalSince(start)).0
                    departureOffset = (sample.place.x - landmarks.pavement.x) * viewport.width
                    worn = destination ?? npc
                    visit = nil
                    visitStart = nil
                }
            }
            restingOnWeekly = false
            follow.follow(goal, at: time, still: still)
            if goal == 0, follow.arrival.isFinite {
                settled = Date(timeIntervalSinceReferenceDate: follow.arrival + 1.2)
            }
        }
        .task(id: follow.arrival) {
            guard follow.target == 1, follow.arrival.isFinite else { return }
            do {
                try await Task.sleep(for: .seconds(max(0, follow.arrival + 1.2 - Date.timeIntervalSinceReferenceDate)))
            } catch { return }
            if follow.target == 1 { restingOnWeekly = true }
        }
        .onChange(of: Input(items: npc.items, signals: signals, still: still), initial: true) { before, after in
            let now = Date()
            latest = npc
            latestSignals = after.signals.continuous(since: before.signals)
            if still { follow.follow(page, at: now.timeIntervalSinceReferenceDate, still: true) }
            if still || worn == nil {
                worn = npc
                visit = nil
                visitStart = nil
                settled = now
            }
        }
        .task(id: Input(items: npc.items, signals: signals, still: still)) {
            guard !still else { return }
            // While scrubbing, display the weather immediately and walk only to the last chosen outfit.
            do { try await Task.sleep(for: .milliseconds(180)) } catch { return }
            let now = Date()
            if let current = visit, let start = visitStart,
               let redirected = current.retargetBeforeExchange(to: npc.items, elapsed: now.timeIntervalSince(start)) {
                visit = redirected
                destination = npc
            } else if visit == nil {
                beginIfNeeded(to: npc, signals: latestSignals, at: now)
            }
        }
        .task(id: visitEnd) {
            guard let end = visitEnd else { return }
            do { try await Task.sleep(for: .seconds(max(0, end.timeIntervalSinceNow))) }
            catch { return }
            guard visitEnd == end else { return }
            worn = destination
            self.visit = nil
            visitStart = nil
            let now = Date()
            settled = now
            if let latest { beginIfNeeded(to: latest, signals: latestSignals, at: now) }
        }
        .frame(width: viewport.width, height: viewport.height)
    }

    @State private var destination: StreetNPC?
    private var visitEnd: Date? {
        guard let start = visitStart, let visit else { return nil }
        return start.addingTimeInterval(visit.duration)
    }

    private func beginIfNeeded(to npc: StreetNPC, signals: ShopSignals, at now: Date) {
        guard page == 0, Date.timeIntervalSinceReferenceDate >= follow.arrival else { self.worn = npc; return }
        guard let worn, viewport.width > 0, height > 0, plateHeight > 0 else { self.worn = npc; return }
        let pose = worn.pose(elapsed: max(0, now.timeIntervalSince(settled)))
        let origin = ShopLocation(x: landmarks.pavement.x + Double(pose.offsetPixels) * height / 36 / viewport.width,
                                  feet: landmarks.pavement.feet)
        let route = landmarks.fittingDoor(spriteHeight: height, viewportWidth: viewport.width, plateHeight: plateHeight)
        guard let trip = CornerShopVisit(previous: worn.items, next: npc.items, origin: origin,
                                         signals: signals, landmarks: route) else {
            self.worn = npc
            return
        }
        destination = npc
        visit = trip
        visitStart = now
    }

    @ViewBuilder private func stage(at date: Date) -> some View {
        let time = date.timeIntervalSinceReferenceDate
        let progress = follow.position(at: time)
        if follow.target > 0 || progress > 0 || time < follow.arrival + 1.2 {
            followingActor(progress: progress, time: time)
        } else if let visit, let start = visitStart {
            let (frame, pose) = visit.sample(elapsed: date.timeIntervalSince(start))
            let actorSize = height * frame.scale
            let items = visit.items(at: frame)
            let headroom = actorSize * CGFloat(StreetUmbrella.headroom) / 36
            let x = viewport.width * frame.place.x
            let feet = plateHeight * frame.place.feet - topInset
            ZStack(alignment: .topLeading) {
                doorway(open: frame.door)
                ZStack(alignment: .bottom) {
                    actor(actorSize, items, pose)
                        .frame(width: actorSize, height: actorSize)
                    if let umbrella = visit.foldedUmbrella(at: frame) {
                        let direction: CGFloat = pose.facesLeft ? -1 : 1
                        let localFeet = CGPoint(x: actorSize / 2, y: actorSize + headroom)
                        let grip = CGPoint(x: localFeet.x + actorSize * (pose.front ? 1 : 8) * direction / 36,
                                           y: localFeet.y - actorSize * (11 - CGFloat((pose.walkFrame ?? 0) % 2)) / 36)
                        shopUmbrella(umbrella, grip: grip, open: frame.spread, pose: pose,
                                     actorSize: actorSize, feet: localFeet,
                                     raincoat: items.first { $0.slot == .raincoat })
                    }
                }
                .frame(width: actorSize, height: actorSize + headroom, alignment: .bottom)
                .brightness(-0.18 * (1 - frame.visible))
                .mask { doorwayMask(visible: frame.visible, pixel: actorSize / 36) }
                .allowsHitTesting(frame.visible > 0.85)
                .accessibilityHidden(frame.visible < 0.85)
                .position(x: x, y: feet - (actorSize + headroom) / 2)
            }
        } else {
            let active = worn ?? npc
            let pose = active.pose(elapsed: max(0, date.timeIntervalSince(settled)), reducedMotion: still)
            ZStack(alignment: .topLeading) {
                actor(height, active.items, pose)
                    .position(x: viewport.width * landmarks.pavement.x + CGFloat(pose.offsetPixels) * height / 36,
                              y: plateHeight * landmarks.pavement.feet - topInset - height / 2)
            }
        }
    }

    private func followingActor(progress: Double, time: TimeInterval) -> some View {
        let active = worn ?? npc
        let jogging = !still && follow.isJogging(at: time)
        let pixel = max(height / 36, 1)
        let homeX = viewport.width * landmarks.pavement.x
        // Return to the center of the home pavement so the ordinary idle animation can continue there.
        let homeOffset = departureOffset * max(0, 1 - (time - leftHomeAt) / 0.7)
        let weeklyX = viewport.width * 1.54
        let x = (homeX + homeOffset) * (1 - progress) + weeklyX * progress
        let homeFeet = plateHeight * landmarks.pavement.feet - topInset
        let feet = homeFeet * (1 - progress) + (viewport.height - 9) * progress
        let stride = Int(abs(x / pixel / 3.5))
        let walk = follow.facesLeft ? 3 - stride % 4 : stride % 4
        let pose = StreetNPCPose(forwardLean: jogging ? (follow.facesLeft ? -0.13 : 0.13) : 0,
                                 breathing: still ? 0 : follow.breathing(at: time),
                                 offsetPixels: 0, facesLeft: jogging && follow.facesLeft, front: !jogging,
                                 walkFrame: jogging ? walk : nil, turning: false, blinking: false, handLift: 0,
                                 gesture: jogging ? "stroll" : "rest", bobPixels: jogging && walk % 2 == 1 ? -1 : 0,
                                 subject: "weather", category: .weather, actionID: 0)
        return actor(height, active.items, pose)
            .frame(width: height, height: height)
            .position(x: x, y: feet - height / 2)
    }

    /// A staggered, two-pixel edge passes over the sprite, clothing and carried prop together.
    private func doorwayMask(visible: Double, pixel: CGFloat) -> some View {
        Canvas { ctx, size in
            guard visible > 0, pixel > 0, size.width > 0, size.height > 0 else { return }
            if visible >= 1 {
                ctx.fill(Path(CGRect(origin: .zero, size: size)), with: .color(.white))
                return
            }
            let columns = Int((size.width / pixel).rounded())
            let progress = visible * Double(columns + 1)
            for row in 0..<Int(ceil(size.height / pixel)) {
                let count = min(columns, max(0, Int(progress) - row % 2))
                let width = CGFloat(count) * pixel
                let x = landmarks.entersLeft ? size.width - width : 0
                let band = CGRect(x: x, y: CGFloat(row) * pixel, width: width, height: pixel)
                ctx.fill(Path(band), with: .color(.white), style: FillStyle(antialiased: false))
            }
        }
    }

    private func doorway(open: Double) -> some View {
        Canvas { ctx, _ in
            guard open > 0 else { return }
            ctx.translateBy(x: 0, y: -topInset)
            ctx.scaleBy(x: viewport.width / WeatherSceneLandmarks.plate.width, y: plateHeight / WeatherSceneLandmarks.plate.height)
            let jamb = landmarks.doorRect
            ctx.clip(to: Path(jamb))
            ctx.fill(Path(jamb), with: .color(Color(red: 0.16, green: 0.12, blue: 0.16)))
            ctx.fill(Path(CGRect(x: jamb.minX + 2, y: jamb.minY + 4,
                                    width: jamb.width * 0.30, height: jamb.height * 0.86)), with: .color(Color(red: 0.28, green: 0.19, blue: 0.19)))
            ctx.fill(Path(CGRect(x: jamb.minX, y: jamb.maxY - jamb.height * 0.08,
                                    width: jamb.width, height: jamb.height * 0.08)), with: .color(Color(red: 0.34, green: 0.26, blue: 0.24)))
            // Compress the painted door about its own hinge.
            let scale = 1 - open * 0.88
            let hinge = landmarks.hinge == .right ? jamb.maxX : jamb.minX
            ctx.translateBy(x: hinge * (1 - scale), y: 0)
            ctx.scaleBy(x: scale, y: 1)
            let plate = ctx.resolve(Image(artwork).interpolation(.none))
            ctx.clip(to: Path(jamb))
            ctx.draw(plate, in: CGRect(origin: .zero, size: WeatherSceneLandmarks.plate))
        }.allowsHitTesting(false).accessibilityHidden(true)
    }

    /// The folded canopy leaves the doorway in the hand and opens from that same grip.
    private func shopUmbrella(_ item: WardrobeItem, grip: CGPoint, open: Double,
                              pose: StreetNPCPose, actorSize: CGFloat,
                              feet: CGPoint, raincoat: WardrobeItem?) -> some View {
        Canvas { ctx, _ in
            let front = pose.front
            let walkFrame = pose.walkFrame ?? 0
            let poseIndex = front ? 0 : walkFrame % 4 + 1
            guard let cell = WardrobeCells.frame(item, pose: poseIndex) else { return }
            let sprite = ctx.resolve(cell)
            let bob = CGFloat(front ? 0 : walkFrame % 2)
            let baseX: CGFloat = front ? 19 : 26
            let crownX: CGFloat = front ? 18 : 22
            let gripY = 25 + bob + CGFloat(StreetUmbrella.lift)
            let scale = actorSize / 36
            let mirror: CGFloat = pose.facesLeft ? -1 : 1
            let fold = StreetUmbrella.Fold(open: open)
            func atGrip(_ layer: GraphicsContext) -> GraphicsContext {
                var prop = layer
                prop.translateBy(x: grip.x, y: grip.y)
                prop.rotate(by: .degrees(mirror * fold.tilt))
                prop.scaleBy(x: scale * mirror, y: scale)
                prop.translateBy(x: -baseX, y: -gripY)
                return prop
            }
            let tile = CGRect(x: 0, y: 0, width: 36, height: 36)
            let seam = CGFloat(StreetUmbrella.canopyRows) + bob
            ctx.drawLayer { layer in
                var hardware = atGrip(layer)
                hardware.clip(to: Path(CGRect(x: 0, y: seam, width: 36, height: 36 - seam)))
                hardware.draw(sprite, in: tile)
                var body = layer
                body.translateBy(x: feet.x, y: feet.y - actorSize)
                body.scaleBy(x: actorSize / 36 * mirror, y: actorSize / 36)
                body.translateBy(x: -18, y: 0)
                StreetUmbrella.hideBehindHead(in: body, bodyImage: Image(pose.bodyAsset).interpolation(.none),
                                              hood: raincoat.flatMap { WardrobeCells.frame($0, pose: poseIndex) },
                                              bob: Int(bob))
            }

            // Open the same panels the character will carry, leaving the grip and shaft in place.
            var fabric = atGrip(ctx)
            fabric.translateBy(x: crownX, y: bob)
            fabric.scaleBy(x: fold.width, y: fold.length)
            fabric.translateBy(x: -crownX, y: -bob)
            fabric.clip(to: Path(CGRect(x: 0, y: bob, width: 36, height: CGFloat(StreetUmbrella.canopyRows))))
            fabric.draw(sprite, in: tile)
        }.allowsHitTesting(false).accessibilityHidden(true)
    }
}
#endif
