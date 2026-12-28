import SwiftUI
import simd

struct GemMaterial { var deep, body, glow: SIMD3<Float>; var pearl, fleck, cloud: Float }

/// لكل وقت حجره، والتطبيق كله ياخذ لونه
enum Stone: String, CaseIterable, Identifiable, Codable {
    case moon, amber, turquoise, agate, lapis
    var id: String { rawValue }
    var seed: Int { Stone.allCases.firstIndex(of: self)! * 5 + 2 }
    var name: String {
        switch self {
        case .moon: return tr("حجر القمر")
        case .amber: return tr("كهرمان")
        case .turquoise: return tr("فيروز")
        case .agate: return tr("عقيق")
        case .lapis: return tr("لازورد")
        }
    }
    var material: GemMaterial {
        switch self {
        case .moon: return .init(deep: lin(0x1b2c4a), body: lin(0xa9c2e4), glow: lin(0xa8ccff), pearl: 0.7, fleck: 0, cloud: 0.5)
        case .amber: return .init(deep: lin(0x6b2203), body: lin(0xff9a1f), glow: lin(0xffb347), pearl: 0, fleck: 0, cloud: 0.75)
        case .turquoise: return .init(deep: lin(0x03363c), body: lin(0x12a596), glow: lin(0x4fe9cf), pearl: 0.45, fleck: 0, cloud: 1.1)
        case .agate: return .init(deep: lin(0x4a0408), body: lin(0xee3a1f), glow: lin(0xff6a42), pearl: 0, fleck: 0, cloud: 0.9)
        case .lapis: return .init(deep: lin(0x070f4a), body: lin(0x2b49d8), glow: lin(0x6c8dff), pearl: 0.25, fleck: 1, cloud: 0.8)
        }
    }
    /// لون العناصر التفاعلية: فاتح كفاية يُقرأ على الداكن
    var tint: Color {
        switch self {
        case .moon: return Color(hex: 0xB4D0F7)
        case .amber: return Color(hex: 0xFFB24A)
        case .turquoise: return Color(hex: 0x52E0C8)
        case .agate: return Color(hex: 0xFF8263)
        case .lapis: return Color(hex: 0x8FA6FF)
        }
    }
    /// ليل بلون الحجر
    var night: Color {
        switch self {
        case .moon: return Color(hex: 0x10182A)
        case .amber: return Color(hex: 0x21130A)
        case .turquoise: return Color(hex: 0x071D20)
        case .agate: return Color(hex: 0x250D0D)
        case .lapis: return Color(hex: 0x0D1230)
        }
    }
    private func lin(_ h: Int) -> SIMD3<Float> {
        func f(_ v: Int) -> Float { powf(Float(v & 255) / 255, 2.2) }
        return SIMD3(f(h >> 16), f(h >> 8), f(h))
    }
}

extension Color {
    init(hex: Int) { self.init(red: Double((hex >> 16) & 255) / 255, green: Double((hex >> 8) & 255) / 255, blue: Double(hex & 255) / 255) }
    static let ink = Color(hex: 0x07080C)
}
