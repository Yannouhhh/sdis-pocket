import SwiftUI

/// Identité visuelle « Ultra » : fond noir, accents orange international (couleur du bouton Action
/// de l'Apple Watch Ultra), indicateurs circulaires à dégradé, chiffres arrondis à chasse fixe.
public enum Theme {
    // Couleurs de marque
    public static let accent = Color(red: 1.00, green: 0.37, blue: 0.08)        // orange international (Ultra)
    public static let accentDeep = Color(red: 0.90, green: 0.22, blue: 0.05)
    public static let fire = Color(red: 0.93, green: 0.20, blue: 0.18)          // alertes, rouge pompier
    public static let background = Color.black
    public static let card = Color(white: 0.10)
    public static let cardRaised = Color(white: 0.15)
    public static let stroke = Color(white: 0.22)
    public static let textSecondary = Color(white: 0.62)

    // Indicateurs
    public static let recoveryHigh = Color(red: 0.20, green: 0.84, blue: 0.47)
    public static let recoveryMid = Color(red: 1.00, green: 0.78, blue: 0.16)
    public static let recoveryLow = Color(red: 1.00, green: 0.50, blue: 0.16)
    public static let recoveryVeryLow = Color(red: 0.95, green: 0.22, blue: 0.24)
    public static let energy = Color(red: 0.22, green: 0.72, blue: 1.00)
    public static let fatigue = Color(red: 0.70, green: 0.46, blue: 1.00)
    public static let sleep = Color(red: 0.48, green: 0.45, blue: 1.00)
    public static let strain = accent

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
        case 1: return Color(white: 0.6)
        case 2: return energy
        case 3: return recoveryHigh
        case 4: return recoveryMid
        default: return accent
        }
    }

    public static func gradient(for color: Color) -> AngularGradient {
        AngularGradient(gradient: Gradient(colors: [color.opacity(0.55), color]), center: .center,
                        startAngle: .degrees(0), endAngle: .degrees(360))
    }
}

/// Anneau de score (0–100) à dégradé, utilisé sur iPhone, montre et widgets.
public struct ScoreRing: View {
    public var value: Int?
    public var color: Color
    public var lineWidth: CGFloat
    public var label: String?

    public init(value: Int?, color: Color, lineWidth: CGFloat = 10, label: String? = nil) {
        self.value = value; self.color = color; self.lineWidth = lineWidth; self.label = label
    }

    public var body: some View {
        let fraction = CGFloat(Double(value ?? 0) / 100)
        ZStack {
            Circle().stroke(color.opacity(0.16), lineWidth: lineWidth)
            Circle()
                .trim(from: 0, to: max(0.001, fraction))
                .stroke(AngularGradient(gradient: Gradient(colors: [color.opacity(0.45), color]), center: .center,
                                        startAngle: .degrees(0), endAngle: .degrees(360 * Double(max(0.01, fraction)))),
                        style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                .rotationEffect(.degrees(-90))
            VStack(spacing: 0) {
                Text(value.map(String.init) ?? "—")
                    .font(.system(.title, design: .rounded).weight(.heavy))
                    .minimumScaleFactor(0.35)
                    .monospacedDigit()
                if let label {
                    Text(label.uppercased()).font(.system(size: 9, weight: .semibold, design: .rounded))
                        .foregroundStyle(Theme.textSecondary).lineLimit(1).minimumScaleFactor(0.5)
                }
            }
            .padding(lineWidth * 1.1)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("\(label ?? "Score") \(value.map(String.init) ?? "indisponible") sur 100"))
    }
}

/// Arc de jauge ouvert (270°) façon cadran sportif, pour les indicateurs secondaires.
public struct ArcGauge: View {
    public var fraction: Double
    public var color: Color
    public var lineWidth: CGFloat
    public var value: String
    public var caption: String

    public init(fraction: Double, color: Color, lineWidth: CGFloat = 6, value: String, caption: String) {
        self.fraction = fraction; self.color = color; self.lineWidth = lineWidth; self.value = value; self.caption = caption
    }

    public var body: some View {
        ZStack {
            Circle().trim(from: 0, to: 0.75)
                .stroke(color.opacity(0.18), style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                .rotationEffect(.degrees(135))
            Circle().trim(from: 0, to: 0.75 * min(1, max(0.005, fraction)))
                .stroke(color, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                .rotationEffect(.degrees(135))
            VStack(spacing: 0) {
                Text(value).font(.system(.body, design: .rounded).weight(.bold)).monospacedDigit().minimumScaleFactor(0.4)
                Text(caption.uppercased()).font(.system(size: 8, weight: .semibold, design: .rounded))
                    .foregroundStyle(Theme.textSecondary).lineLimit(1).minimumScaleFactor(0.5)
            }
            .padding(lineWidth)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text("\(caption) \(value)"))
    }
}

/// Carte sombre à bord fin, style instrument.
public struct DarkCard<Content: View>: View {
    var content: Content
    var padding: CGFloat

    public init(padding: CGFloat = 14, @ViewBuilder content: () -> Content) {
        self.content = content(); self.padding = padding
    }

    public var body: some View {
        content
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Theme.card, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(Theme.stroke.opacity(0.6), lineWidth: 0.5))
    }
}
