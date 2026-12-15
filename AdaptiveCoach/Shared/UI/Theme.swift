import SwiftUI

public enum Theme {
    public static let accent = Color(red: 0.93, green: 0.27, blue: 0.20)      // rouge pompier
    public static let recoveryHigh = Color(red: 0.20, green: 0.78, blue: 0.47)
    public static let recoveryMid = Color(red: 0.98, green: 0.73, blue: 0.18)
    public static let recoveryLow = Color(red: 0.95, green: 0.42, blue: 0.20)
    public static let recoveryVeryLow = Color(red: 0.86, green: 0.20, blue: 0.25)
    public static let energy = Color(red: 0.25, green: 0.62, blue: 0.98)
    public static let fatigue = Color(red: 0.62, green: 0.42, blue: 0.95)
    public static let sleep = Color(red: 0.45, green: 0.42, blue: 0.96)

    public static func recoveryColor(_ score: Int?) -> Color {
        guard let s = score else { return .gray }
        switch s {
        case 65...: return recoveryHigh
        case 50..<65: return recoveryMid
        case 35..<50: return recoveryLow
        default: return recoveryVeryLow
        }
    }

    public static func intensityColor(_ i: IntensityLevel) -> Color {
        switch i {
        case .rest: return .gray
        case .recovery: return recoveryHigh
        case .easy: return energy
        case .moderate: return recoveryMid
        case .hard: return accent
        }
    }

    public static func zoneColor(_ zone: Int) -> Color {
        switch zone {
        case 1: return .gray
        case 2: return energy
        case 3: return recoveryHigh
        case 4: return recoveryMid
        default: return accent
        }
    }
}

/// Anneau de score (0–100), utilisé sur iPhone, montre et widgets.
public struct ScoreRing: View {
    public var value: Int?
    public var color: Color
    public var lineWidth: CGFloat
    public var label: String?

    public init(value: Int?, color: Color, lineWidth: CGFloat = 10, label: String? = nil) {
        self.value = value; self.color = color; self.lineWidth = lineWidth; self.label = label
    }

    public var body: some View {
        ZStack {
            Circle().stroke(color.opacity(0.18), lineWidth: lineWidth)
            Circle()
                .trim(from: 0, to: CGFloat(Double(value ?? 0) / 100))
                .stroke(color, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                .rotationEffect(.degrees(-90))
            VStack(spacing: 0) {
                Text(value.map(String.init) ?? "—")
                    .font(.system(.title, design: .rounded).weight(.bold))
                    .minimumScaleFactor(0.4)
                    .monospacedDigit()
                if let label { Text(label).font(.caption2).foregroundStyle(.secondary).lineLimit(1).minimumScaleFactor(0.6) }
            }
            .padding(lineWidth)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("\(label ?? "Score") \(value.map(String.init) ?? "indisponible") sur 100"))
    }
}
