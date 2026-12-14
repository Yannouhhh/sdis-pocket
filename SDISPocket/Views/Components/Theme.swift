//
//  Theme.swift
//  SDIS Pocket
//
//  Identité visuelle : rouge pompier, bleu nuit, blanc.
//  Effets Liquid Glass (iOS 26) regroupés ici pour être ajustés en un seul endroit.
//

import SwiftUI
import UIKit

enum Theme {
    static let red = Color(hex: "C8102E")
    static let redDeep = Color(hex: "9E0B22")
    static let night = Color(hex: "0B1A33")
    static let nightSoft = Color(hex: "1B2C4C")

    static let background = Color(light: Color(hex: "F3F5FA"), dark: Color(hex: "050B17"))
    static let surface = Color(light: .white, dark: Color(hex: "101C33"))
    static let primaryText = Color(light: Color(hex: "0B1A33"), dark: .white)

    static let redGradient = LinearGradient(colors: [Color(hex: "E0213D"), redDeep],
                                            startPoint: .topLeading, endPoint: .bottomTrailing)
    static let nightGradient = LinearGradient(colors: [nightSoft, night],
                                              startPoint: .topLeading, endPoint: .bottomTrailing)

    static let cornerRadius: CGFloat = 24

    static let palette: [String] = ["C8102E", "E4572E", "F4A261", "2A9D8F", "1982C4", "0B1A33", "6A4C93", "6C757D"]
    static let folderSymbols: [String] = ["folder.fill", "flame.fill", "cross.case.fill", "car.fill", "atom",
                                          "book.closed.fill", "doc.text.fill", "graduationcap.fill", "shield.fill",
                                          "drop.fill", "wind", "bolt.fill", "lungs.fill", "heart.fill",
                                          "map.fill", "person.3.fill", "truck.box.fill", "exclamationmark.triangle.fill"]
}

extension Color {
    init(hex: String) {
        let cleaned = hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        let value = UInt64(cleaned, radix: 16) ?? 0
        let r, g, b: Double
        if cleaned.count == 6 {
            r = Double((value >> 16) & 0xFF) / 255
            g = Double((value >> 8) & 0xFF) / 255
            b = Double(value & 0xFF) / 255
        } else {
            r = 0.78; g = 0.06; b = 0.18
        }
        self.init(.sRGB, red: r, green: g, blue: b, opacity: 1)
    }

    init(light: Color, dark: Color) {
        self.init(uiColor: UIColor { traits in
            traits.userInterfaceStyle == .dark ? UIColor(dark) : UIColor(light)
        })
    }
}

// MARK: - Fond d'écran premium (halos rouge et bleu nuit)

struct AppBackground: View {
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        ZStack {
            Theme.background
            Circle()
                .fill(Theme.red.opacity(scheme == .dark ? 0.28 : 0.16))
                .frame(width: 380, height: 380)
                .blur(radius: 90)
                .offset(x: -150, y: -320)
            Circle()
                .fill(Color(hex: "1E3A8A").opacity(scheme == .dark ? 0.35 : 0.14))
                .frame(width: 420, height: 420)
                .blur(radius: 100)
                .offset(x: 170, y: 260)
        }
        .ignoresSafeArea()
    }
}

// MARK: - Carte « verre liquide »

struct GlassCard<Content: View>: View {
    var cornerRadius: CGFloat
    var tint: Color?
    var padding: CGFloat
    let content: Content

    init(cornerRadius: CGFloat = Theme.cornerRadius, tint: Color? = nil, padding: CGFloat = 16,
         @ViewBuilder content: () -> Content) {
        self.cornerRadius = cornerRadius
        self.tint = tint
        self.padding = padding
        self.content = content()
    }

    var body: some View {
        content
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .glassCardBackground(cornerRadius: cornerRadius, tint: tint)
    }
}

extension View {
    /// Fond Liquid Glass (iOS 26).
    func glassCardBackground(cornerRadius: CGFloat = Theme.cornerRadius, tint: Color? = nil) -> some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        return self.glassEffect(tint.map { Glass.regular.tint($0.opacity(0.35)) } ?? Glass.regular, in: shape)
    }

    /// Bouton flottant interactif en verre.
    func glassCapsule(tint: Color? = nil) -> some View {
        self.glassEffect(tint.map { Glass.regular.tint($0).interactive() } ?? Glass.regular.interactive(), in: Capsule())
    }
}

// MARK: - Styles de boutons

struct PrimaryButtonStyle: ButtonStyle {
    var color: Color = Theme.red

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.headline)
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 16)
            .background(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .fill(color.gradient)
                    .shadow(color: color.opacity(0.35), radius: configuration.isPressed ? 4 : 12, y: configuration.isPressed ? 2 : 6)
            )
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .animation(.spring(duration: 0.25), value: configuration.isPressed)
    }
}

struct PressableStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.96 : 1)
            .opacity(configuration.isPressed ? 0.9 : 1)
            .animation(.spring(duration: 0.25), value: configuration.isPressed)
    }
}
