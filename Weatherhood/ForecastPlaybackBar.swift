import SwiftUI
import UIKit

struct ForecastPlaybackBar: View {
    let window: ForecastPlaybackWindow
    let selection: Date
    let onSeek: (Date) -> Void
    let onNow: () -> Void

    @State private var axisWidth: CGFloat = 320
    @State private var previousSample: DragGesture.Value?
    @State private var snap: Date?
    @State private var lastSeek: Date?

    private let caption = WeatherhoodTypography.font(.caption, family: .weeklyPixel)
    private let bold = WeatherhoodTypography.font(.caption, weight: .bold, family: .weeklyPixel)
    private var selectedInstant: Date { window.clamped(selection) }
    private var selectedEvents: [String] {
        window.events.filter { $0.instant == selectedInstant }.map(\.kind.label)
    }
    private var selectedLabel: String {
        ([window.label(selectedInstant)] + selectedEvents).joined(separator: " · ")
    }

    var body: some View {
        let inset = min(32, axisWidth / 8)
        let length = max(1, axisWidth - 2 * inset)
        return VStack(spacing: 0) {
            track(inset: inset, length: length)
                .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { axisWidth = $0 }
            if !window.events.isEmpty {
                markerRow(inset: inset, length: length, width: axisWidth)
            }
            timeLabels(inset: inset)
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 4) { selectedTime(singleLine: true); Spacer(minLength: 0); stepControls }
                VStack(alignment: .leading, spacing: 0) {
                    selectedTime(singleLine: false)
                    HStack { Spacer(); stepControls }
                }
            }
        }
        .padding(.horizontal, 8)
        .foregroundStyle(WeeklyPixel.ink)
    }

    private func selectedTime(singleLine: Bool) -> some View {
        let clock = window.label(selectedInstant)
        let description = selectedEvents.joined(separator: " · ")
        return Group {
            if singleLine || description.isEmpty {
                Text(verbatim: selectedLabel).fixedSize()
            } else {
                ViewThatFits(in: .horizontal) {
                    Text(verbatim: selectedLabel).fixedSize()
                    VStack(alignment: .leading, spacing: 0) {
                        Text(verbatim: clock).lineLimit(1).fixedSize()
                        Text(verbatim: description).fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
        }
        .font(bold)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(selectedLabel)
        .accessibilityIdentifier("forecast-selection")
    }

    @ViewBuilder private var stepControls: some View {
        stepButton(label: "한 시간 이전", hours: -1)
        stepButton(label: "한 시간 이후", hours: 1)
        Button(action: onNow) {
            Text("지금").font(bold).fixedSize()
                .padding(.horizontal, 5).padding(.vertical, 2)
                .weeklyPixelPanel(fill: WeeklyPixel.tile)
                .frame(minWidth: 44, minHeight: 44).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("현재 시각으로 돌아가기")
        .accessibilityIdentifier("forecast-now")
    }

    private func stepButton(label: String, hours: Int) -> some View {
        let target = window.clamped(selectedInstant.addingTimeInterval(Double(hours * 3600)))
        return Button { onSeek(target) } label: {
            PixelIcon(name: "chevron.right", size: 17)
                .scaleEffect(x: hours < 0 ? -1 : 1, y: 1)
                .frame(minWidth: 44, minHeight: 44).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(target == selectedInstant)
        .accessibilityLabel(label)
        .accessibilityIdentifier(hours < 0 ? "forecast-back-hour" : "forecast-forward-hour")
    }

    private static let touchHeight: CGFloat = 44

    private func track(inset: CGFloat, length: CGFloat) -> some View {
        Canvas { context, _ in
            func fill(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, _ color: Color) {
                context.fill(Path(CGRect(x: x, y: y, width: w, height: h)), with: .color(color),
                             style: FillStyle(antialiased: false))
            }
            let x = inset + length * window.fraction(at: selectedInstant)
            // Keep the glyphs close to the rail while giving the thumb its own full-height hit area.
            let y = Self.touchHeight - 12
            fill(inset, y, length, 4, WeeklyPixel.ink)
            fill(inset, y + 1, x - inset, 2, WeeklyPixel.highlight)
            for tick in window.ticks {
                let edge = inset + length * window.fraction(at: tick.instant)
                fill(edge - 1, y + 4, 2, tick.beginsTomorrow ? 6 : 3, WeeklyPixel.ink)
            }
            fill(x - 5, y - 6, 10, 17, WeeklyPixel.ink)
            fill(x - 2, y - 4, 4, 13, WeeklyPixel.highlight)
        }
        .frame(height: Self.touchHeight)
        .contentShape(Rectangle())
        .gesture(DragGesture(minimumDistance: 0)
            .onChanged { updateSeek($0, inset: inset, length: length) }
            .onEnded { value in
                updateSeek(value, inset: inset, length: length)
                previousSample = nil
                lastSeek = nil
                snap = nil
            })
        .accessibilityRepresentation {
            let offset = Binding<Double>(
                get: { selectedInstant.timeIntervalSince(window.start) / 60 },
                set: { minutes in onSeek(window.instant(at: minutes / Double(ForecastPlaybackWindow.minutes))) })
            Slider(value: offset, in: 0...Double(ForecastPlaybackWindow.minutes), step: 1)
                .accessibilityLabel("24시간 날씨 탐색")
                .accessibilityValue(selectedLabel)
                .accessibilityAdjustableAction { direction in
                    switch direction {
                    case .increment: onSeek(window.clamped(selectedInstant.addingTimeInterval(3600)))
                    case .decrement: onSeek(window.clamped(selectedInstant.addingTimeInterval(-3600)))
                    @unknown default: break
                    }
                }
                .accessibilityIdentifier("forecast-scrubber")
        }
    }

    private func updateSeek(_ sample: DragGesture.Value, inset: CGFloat, length: CGFloat) {
        let fraction = (sample.location.x - inset) / length
        var target = window.instant(at: fraction)
        let pointsPerSecond = length / window.end.timeIntervalSince(window.start)
        var nextSnap: Date?
        if fraction > 0, fraction < 1, let prior = previousSample, abs(sample.translation.width) > 2 {
            let distance = abs(sample.location.x - prior.location.x)
            let elapsed = max(sample.time.timeIntervalSince(prior.time), 0.001)
            if let snap, abs(snap.timeIntervalSince(target)) * pointsPerSecond < 9 {
                nextSnap = snap
            } else if distance / elapsed < 400,
                      let nearest = window.events.min(by: {
                        abs($0.instant.timeIntervalSince(target)) < abs($1.instant.timeIntervalSince(target))
                      }), abs(nearest.instant.timeIntervalSince(target)) * pointsPerSecond <= 4 {
                nextSnap = nearest.instant
            }
        }
        if let nextSnap {
            target = nextSnap
            if snap != nextSnap { UISelectionFeedbackGenerator().selectionChanged() }
        }
        snap = nextSnap
        previousSample = sample
        if lastSeek != target {
            lastSeek = target
            onSeek(target)
        }
    }

    private func timeLabels(inset: CGFloat) -> some View {
        // Size the row with the same Dynamic Type font used for drawing. Measuring the
        // resolved glyphs keeps Korean and numeric labels on the rail at their natural size.
        Text(verbatim: "내일 00:00")
            .font(caption)
            .lineLimit(1)
            .fixedSize()
            .hidden()
            .frame(maxWidth: .infinity)
            .overlay {
                Canvas { context, size in
                    func clockText(_ string: String) -> GraphicsContext.ResolvedText {
                        context.resolve(Text(verbatim: string).font(caption).foregroundStyle(WeeklyPixel.ink))
                    }
                    let clocks = window.ticks.map { clockText($0.clock) }
                    let midnight = clockText("내일 00:00")
                    let measured = CGSize(width: CGFloat.infinity, height: .infinity)
                    let labels = window.tickLabels(width: size.width, inset: inset,
                                                   clockWidths: clocks.map { $0.measure(in: measured).width },
                                                   midnightWidth: midnight.measure(in: measured).width)
                    for (tick, clock) in zip(window.ticks, clocks) {
                        guard let label = labels.first(where: { $0.id == tick.id }) else { continue }
                        context.draw(label.showsDay ? midnight : clock,
                                     at: CGPoint(x: label.x, y: size.height / 2), anchor: .center)
                    }
                }
            }
            .allowsHitTesting(false)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("예보 시각 눈금")
            .accessibilityValue(window.ticks.map { window.label($0.instant) }.joined(separator: ", "))
            .accessibilityIdentifier("forecast-axis-times")
    }

    private func markerRow(inset: CGFloat, length: CGFloat, width: CGFloat) -> some View {
        let centers = window.events.map { inset + length * CGFloat(window.fraction(at: $0.instant)) }
        return ZStack(alignment: .topLeading) {
            ForEach(window.events.indices, id: \.self) { index in
                marker(at: index, centers: centers, width: width)
            }
        }
        .frame(width: width, height: Self.touchHeight)
    }

    private func marker(at index: Int, centers: [CGFloat], width: CGFloat) -> some View {
        let event = window.events[index]
        let x = centers[index]
        let before = index == 0 ? CGFloat.infinity : x - centers[index - 1]
        let after = index + 1 == centers.count ? CGFloat.infinity : centers[index + 1] - x
        let size = min(30, max(1, min(before, after) - 1))
        // Neighbouring icons share the space at their midpoint, so every change remains selectable.
        let left = max(0, x - min(22, before / 2))
        let right = min(width, x + min(22, after / 2))
        return Button { onSeek(event.instant) } label: {
            Color.clear
                .frame(width: right - left, height: Self.touchHeight)
                .overlay(alignment: .topLeading) {
                    PlaybackMarkerIcon(event: event, size: size)
                        .offset(x: x - left - size / 2, y: 1)
                }
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(window.label(event.instant)) \(event.kind.label)")
        .accessibilityIdentifier("forecast-event-\(WeatherClock.dateKey(event.instant))-\(ForecastPlaybackWindow.clockLabel(event.instant))-\(event.kind.label)")
        .position(x: (left + right) / 2, y: Self.touchHeight / 2)
    }
}

private struct PlaybackMarkerIcon: View {
    let event: ForecastPlaybackEvent
    let size: CGFloat

    private var sprite: WeeklyForecastSprite {
        switch event.kind {
        case .begins(let type), .changesTo(let type), .ends(let type):
            WeeklyForecastSprite(WeatherEffectConfiguration(skyCode: nil, precipitationType: type.rawValue))
        case .sky(let sky):
            WeeklyForecastSprite(WeatherEffectConfiguration(skyCode: sky.rawValue, precipitationType: "none",
                                                           solarPhase: event.solarPhase))
        }
    }

    var body: some View {
        Image("PlaybackWeatherGlyphs")
            .resizable()
            .interpolation(.none)
            .frame(width: size, height: size * 8)
            .offset(y: -size * CGFloat(sprite.rawValue))
            .frame(width: size, height: size, alignment: .topLeading)
            .clipped()
            .overlay(alignment: .bottomTrailing) {
                if case .ends = event.kind {
                    Canvas { context, bounds in
                        let step = bounds.width / 6
                        for i in 0..<5 {
                            let rect = CGRect(x: CGFloat(i) * step, y: CGFloat(4 - i) * step,
                                              width: step * 2, height: step * 2)
                            context.fill(Path(rect), with: .color(WeeklyPixel.ink), style: FillStyle(antialiased: false))
                        }
                    }
                    .frame(width: size * 0.33, height: size * 0.33)
                }
            }
            .accessibilityHidden(true)
    }
}
