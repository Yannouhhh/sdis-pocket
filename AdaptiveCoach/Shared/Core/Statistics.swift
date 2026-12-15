import Foundation

/// Outils statistiques simples et lisibles (pas de « boîte noire »).
public enum Stats {
    public static func mean(_ xs: [Double]) -> Double? {
        guard !xs.isEmpty else { return nil }
        return xs.reduce(0, +) / Double(xs.count)
    }

    public static func standardDeviation(_ xs: [Double]) -> Double? {
        guard xs.count >= 2, let m = mean(xs) else { return nil }
        let v = xs.reduce(0) { $0 + ($1 - m) * ($1 - m) } / Double(xs.count - 1)
        return sqrt(v)
    }

    public static func median(_ xs: [Double]) -> Double? {
        guard !xs.isEmpty else { return nil }
        let s = xs.sorted()
        let n = s.count
        return n % 2 == 1 ? s[n / 2] : (s[n / 2 - 1] + s[n / 2]) / 2
    }

    /// Moyenne mobile exponentielle (EWMA), λ = 2 / (N + 1). Renvoie la série complète.
    public static func ewma(_ xs: [Double], span: Int, seed: Double? = nil) -> [Double] {
        guard !xs.isEmpty else { return [] }
        let lambda = 2.0 / (Double(span) + 1)
        var out: [Double] = []
        out.reserveCapacity(xs.count)
        var prev = seed ?? xs[0]
        for x in xs {
            prev = lambda * x + (1 - lambda) * prev
            out.append(prev)
        }
        return out
    }

    /// Pente de régression linéaire (unités de y par unité de x).
    public static func slope(x: [Double], y: [Double]) -> Double? {
        guard x.count == y.count, x.count >= 3, let mx = mean(x), let my = mean(y) else { return nil }
        var num = 0.0, den = 0.0
        for i in x.indices {
            num += (x[i] - mx) * (y[i] - my)
            den += (x[i] - mx) * (x[i] - mx)
        }
        return den > 0 ? num / den : nil
    }

    public static func clamp(_ v: Double, _ lo: Double, _ hi: Double) -> Double { min(hi, max(lo, v)) }
}

/// Référence individuelle d'un indicateur sur une fenêtre glissante.
public struct Baseline: Codable, Equatable, Sendable {
    public var mean: Double
    public var sd: Double
    public var count: Int
    public var windowDays: Int

    public init(mean: Double, sd: Double, count: Int, windowDays: Int) {
        self.mean = mean; self.sd = sd; self.count = count; self.windowDays = windowDays
    }

    /// Calcule une référence. `minSD` évite des z-scores extrêmes quand l'historique est très régulier.
    public static func make(_ values: [Double], windowDays: Int, minSD: Double) -> Baseline? {
        guard values.count >= 3, let m = Stats.mean(values) else { return nil }
        let sd = max(Stats.standardDeviation(values) ?? minSD, minSD)
        return Baseline(mean: m, sd: sd, count: values.count, windowDays: windowDays)
    }

    public func z(_ value: Double) -> Double { (value - mean) / sd }

    /// Fiabilité de la référence (0–1) selon le nombre de jours disponibles dans la fenêtre.
    public var reliability: Double {
        let needed = Double(min(windowDays, 21))
        return Stats.clamp(Double(count) / max(needed * 0.7, 3), 0, 1)
    }
}
