#if canImport(SwiftUI)
import SwiftUI

/// One slice of a Lucky Wheel (D197).
public struct LuckyWheelSegment: Sendable, Equatable, Identifiable {
    public let id: String
    public let label: String
    public let weight: Int
    /// A "no prize" slice: drawn in a quiet grey.
    public let isLose: Bool
    public init(id: String, label: String, weight: Int, isLose: Bool = false) {
        self.id = id; self.label = label; self.weight = weight; self.isLose = isLose
    }
}

public enum LuckyWheelGeometry {
    /// Each segment's start and end angle, degrees clockwise from the top, sized by weight.
    public static func spans(_ segments: [LuckyWheelSegment]) -> [(start: Double, end: Double)] {
        let total = Double(max(segments.reduce(0) { $0 + max($1.weight, 0) }, 1))
        var start = 0.0
        return segments.map { segment in
            let end = start + Double(max(segment.weight, 0)) / total * 360
            defer { start = end }
            return (start, end)
        }
    }

    /// The angle on the wheel that ends under the pointer for `offset` (0…1) into segment `index`.
    public static func pointerAngle(index: Int, offset: Double, in segments: [LuckyWheelSegment]) -> Double {
        let spans = spans(segments)
        guard spans.indices.contains(index) else { return 0 }
        return spans[index].start + (spans[index].end - spans[index].start) * offset
    }
}

/// The wheel itself: weighted slices in distinct colours with their labels, a rim, a hub and a pointer at the top. `angle` is
/// how far it has turned (degrees clockwise). Labels show up to 16 slices; with more, the colours carry it and the screen lists
/// the items.
public struct LuckyWheelView: View {
    let segments: [LuckyWheelSegment]
    let angle: Double
    let highlighted: String?
    let showsLabels: Bool
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.colorSchemeContrast) private var colorSchemeContrast

    /// `showsLabels` false for small wheels (a chat card), where the colours carry it.
    public init(segments: [LuckyWheelSegment], angle: Double, highlighted: String? = nil, showsLabels: Bool = true) {
        self.segments = segments
        self.angle = angle
        self.highlighted = highlighted
        self.showsLabels = showsLabels
    }

    /// Distinct, saturated slice colours that read in light and dark mode, with white labels.
    public static let palette: [Color] = [
        Color(red: 0.93, green: 0.30, blue: 0.36),  // coral red
        Color(red: 0.98, green: 0.62, blue: 0.16),  // amber
        Color(red: 0.20, green: 0.69, blue: 0.47),  // green
        Color(red: 0.16, green: 0.53, blue: 0.93),  // blue
        Color(red: 0.58, green: 0.36, blue: 0.89),  // violet
        Color(red: 0.95, green: 0.38, blue: 0.68),  // pink
        Color(red: 0.10, green: 0.66, blue: 0.75),  // teal
        Color(red: 0.86, green: 0.47, blue: 0.20),  // orange
    ]
    static let loseColor = Color(red: 0.45, green: 0.48, blue: 0.54)

    public static func color(for index: Int, of segments: [LuckyWheelSegment]) -> Color {
        guard segments.indices.contains(index) else { return palette[0] }
        if segments[index].isLose { return loseColor }
        var colour = index % palette.count
        // The last slice touches the first: avoid the same colour side by side.
        if index == segments.count - 1, index > 0, colour == 0 { colour = 1 }
        return palette[colour]
    }

    public var body: some View {
        GeometryReader { proxy in
            let side = min(proxy.size.width, proxy.size.height)
            let radius = side / 2
            let spans = LuckyWheelGeometry.spans(segments)
            ZStack {
                ZStack {
                    ForEach(Array(segments.enumerated()), id: \.element.id) { index, segment in
                        let span = spans[index]
                        Slice(start: span.start, end: span.end)
                            .fill(Self.color(for: index, of: segments))
                            .overlay {
                                if highlighted != nil, highlighted != segment.id {
                                    Slice(start: span.start, end: span.end).fill(Color.black.opacity(0.35))
                                }
                            }
                        if showsLabels, segments.count <= 16 {
                            label(segment, span: span, radius: radius)
                        }
                    }
                    ForEach(spans.indices, id: \.self) { index in
                        SliceEdge(angle: spans[index].start).stroke(Color.white.opacity(0.85), lineWidth: 1.5)
                    }
                }
                .rotationEffect(.degrees(angle))
                Circle().strokeBorder(Color.white, lineWidth: max(side * 0.025, 3))
                Circle().strokeBorder(Color.black.opacity(0.12), lineWidth: 1)
                let wheelAccent = FeatureIconTone.orange.foregroundColor(
                    dark: colorScheme == .dark,
                    highContrast: colorSchemeContrast == .increased
                )
                Circle()
                    .fill(Color.white)
                    .frame(width: side * 0.16, height: side * 0.16)
                    .shadow(color: .black.opacity(0.25), radius: 3, y: 1)
                    .overlay { Circle().fill(wheelAccent).frame(width: side * 0.07, height: side * 0.07) }
                Pointer()
                    .fill(wheelAccent)
                    .overlay { Pointer().stroke(Color.white, lineWidth: 2) }
                    .frame(width: side * 0.11, height: side * 0.13)
                    .shadow(color: .black.opacity(0.3), radius: 2, y: 1)
                    .offset(y: -radius + side * 0.045)
            }
            .frame(width: side, height: side)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .aspectRatio(1, contentMode: .fit)
        .accessibilityHidden(true)  // the screen around it says what the wheel shows
    }

    private func label(_ segment: LuckyWheelSegment, span: (start: Double, end: Double), radius: CGFloat) -> some View {
        let middle = (span.start + span.end) / 2
        let sweep = span.end - span.start
        let width = radius * 0.62
        // Text runs along the radius, reading outwards; its height is limited by the slice's width at mid-radius.
        let height = max(min(2 * .pi * radius * 0.6 * sweep / 360 * 0.8, radius * 0.24), 8)
        return Text(segment.label)
            .font(.caption2.weight(.bold))
            .foregroundStyle(Color.white)
            .shadow(color: .black.opacity(0.35), radius: 1, y: 0.5)
            .lineLimit(1)
            .minimumScaleFactor(0.45)
            .frame(width: width, height: height, alignment: .trailing)
            .offset(x: radius * 0.18 + width / 2)
            .rotationEffect(.degrees(middle - 90))
    }
}

private struct Slice: Shape {
    let start: Double
    let end: Double
    func path(in rect: CGRect) -> Path {
        let center = CGPoint(x: rect.midX, y: rect.midY), radius = min(rect.width, rect.height) / 2
        var path = Path()
        path.move(to: center)
        path.addArc(center: center, radius: radius, startAngle: .degrees(start - 90), endAngle: .degrees(end - 90), clockwise: false)
        path.closeSubpath()
        return path
    }
}

private struct SliceEdge: Shape {
    let angle: Double
    func path(in rect: CGRect) -> Path {
        let center = CGPoint(x: rect.midX, y: rect.midY), radius = min(rect.width, rect.height) / 2
        let radians = (angle - 90) * .pi / 180
        var path = Path()
        path.move(to: center)
        path.addLine(to: CGPoint(x: center.x + radius * cos(radians), y: center.y + radius * sin(radians)))
        return path
    }
}

/// A downward-pointing teardrop at the top of the wheel.
private struct Pointer: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.midX, y: rect.maxY))
        path.addCurve(to: CGPoint(x: rect.minX, y: rect.minY + rect.height * 0.3),
                      control1: CGPoint(x: rect.midX - rect.width * 0.2, y: rect.maxY - rect.height * 0.25),
                      control2: CGPoint(x: rect.minX, y: rect.minY + rect.height * 0.55))
        path.addArc(center: CGPoint(x: rect.midX, y: rect.minY + rect.height * 0.3), radius: rect.width / 2,
                    startAngle: .degrees(180), endAngle: .degrees(0), clockwise: false)
        path.addCurve(to: CGPoint(x: rect.midX, y: rect.maxY),
                      control1: CGPoint(x: rect.maxX, y: rect.minY + rect.height * 0.55),
                      control2: CGPoint(x: rect.midX + rect.width * 0.2, y: rect.maxY - rect.height * 0.25))
        return path
    }
}

/// The wheel's sound and buzz for one landing (D197), on the Effects Engine's synthesiser and haptics: a click for each slice
/// edge that passes the pointer, then a fanfare for a prize or a soft boing for a miss. Follows the effect sound and haptics
/// settings and the Ring/Silent switch like every effect.
@MainActor
public final class LuckyWheelFeedback {
    #if os(iOS)
    private var audio: EffectAudioEngine?
    private var buzz: EffectHapticsEngine?
    #endif

    public init() {}

    public func play(ticks: [Double], duration: Double, won: Bool, sound: Bool, haptics: Bool) async {
        #if os(iOS)
        stop()
        var script = EffectScript()
        script.cues = ticks.enumerated().map { index, time in
            EffectScript.Cue(time: time, kind: .pop, intensity: 0.25, pan: 0, variation: UInt64(index))
        }
        script.cues.append(EffectScript.Cue(time: duration, kind: won ? .fanfare : .boing, intensity: won ? 0.8 : 0.5, pan: 0, variation: 7))
        script.duration = duration + (won ? 1.6 : 0.8)
        let audio = sound ? await EffectAudioEngine(script: script) : nil
        let buzz = haptics ? EffectHapticsEngine(script: script) : nil
        self.audio = audio
        self.buzz = buzz
        audio?.play()
        buzz?.play()
        #endif
    }

    public func stop() {
        #if os(iOS)
        audio?.stop(); audio = nil
        buzz?.stop(); buzz = nil
        #endif
    }
}
#endif
