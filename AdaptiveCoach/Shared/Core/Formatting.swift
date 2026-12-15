import Foundation

public enum Formatting {
    static let fr = Locale(identifier: "fr_FR")

    public static func kg(_ v: Double) -> String {
        let rounded = (v * 2).rounded() / 2
        return rounded.truncatingRemainder(dividingBy: 1) == 0 ? "\(Int(rounded)) kg" : String(format: "%.1f kg", rounded).replacingOccurrences(of: ".", with: ",")
    }

    public static func hours(_ h: Double) -> String {
        let total = Int((h * 60).rounded())
        return String(format: "%d h %02d", total / 60, total % 60)
    }

    public static func minutes(_ m: Int) -> String {
        m >= 60 ? String(format: "%d h %02d", m / 60, m % 60) : "\(m) min"
    }

    public static func pace(_ secondsPerKm: Double) -> String {
        let s = Int(secondsPerKm.rounded())
        return String(format: "%d'%02d\"/km", s / 60, s % 60)
    }

    public static func number(_ v: Double, decimals: Int = 0) -> String {
        let f = NumberFormatter()
        f.locale = fr
        f.minimumFractionDigits = decimals
        f.maximumFractionDigits = decimals
        return f.string(from: NSNumber(value: v)) ?? "\(v)"
    }

    public static func signed(_ v: Double, decimals: Int = 0) -> String {
        (v >= 0 ? "+" : "−") + number(abs(v), decimals: decimals)
    }

    public static func dayLabel(_ d: Date) -> String {
        let f = DateFormatter()
        f.locale = fr
        f.dateFormat = "EEEE d MMMM"
        return f.string(from: d).capitalized(with: fr)
    }

    public static func shortDay(_ d: Date) -> String {
        let f = DateFormatter()
        f.locale = fr
        f.dateFormat = "EEE d"
        return f.string(from: d)
    }

    public static func time(_ d: Date) -> String {
        let f = DateFormatter()
        f.locale = fr
        f.dateFormat = "HH:mm"
        return f.string(from: d)
    }
}
