import SwiftUI
import UIKit

enum Theme {
    static let bg = Color(hex: 0x05070B)
    static let panel = Color(hex: 0x0A0E15)
    static let card = Color(hex: 0x121821)
    static let card2 = Color(hex: 0x161E2A)
    static let line = Color.white.opacity(0.08)
    static let lineStrong = Color.white.opacity(0.14)
    static let text = Color(hex: 0xF2F5F9)
    static let sub = Color(hex: 0x8B95A7)
    static let sub2 = Color(hex: 0x5F6B7E)
    static let cyan = Color(hex: 0x22D3EE)
    static let violet = Color(hex: 0x7C6CF6)
    static let pink = Color(hex: 0xEC4899)
    static let gold = Color(hex: 0xFFD08A)
    static let red = Color(hex: 0xFF3B5C)

    static let gradient = LinearGradient(
        colors: [cyan, violet, pink],
        startPoint: .topLeading,
        endPoint: .bottomTrailing
    )

    static let gradientSoft = LinearGradient(
        colors: [cyan.opacity(0.18), pink.opacity(0.18)],
        startPoint: .topLeading,
        endPoint: .bottomTrailing
    )

    static let corner: CGFloat = 18

    static func applyAppearance() {
        let tab = UITabBarAppearance()
        tab.configureWithOpaqueBackground()
        tab.backgroundColor = UIColor(red: 0.027, green: 0.035, blue: 0.051, alpha: 0.98)
        tab.shadowColor = UIColor.white.withAlphaComponent(0.08)
        UITabBar.appearance().standardAppearance = tab
        if #available(iOS 15.0, *) {
            UITabBar.appearance().scrollEdgeAppearance = tab
        }
        UITabBar.appearance().tintColor = UIColor(red: 0.13, green: 0.83, blue: 0.93, alpha: 1)

        let nav = UINavigationBarAppearance()
        nav.configureWithTransparentBackground()
        nav.titleTextAttributes = [.foregroundColor: UIColor.white]
        nav.largeTitleTextAttributes = [.foregroundColor: UIColor.white]
        UINavigationBar.appearance().standardAppearance = nav
        UINavigationBar.appearance().scrollEdgeAppearance = nav
        UINavigationBar.appearance().compactAppearance = nav
        UINavigationBar.appearance().tintColor = .white
    }
}

extension Color {
    init(hex: UInt32, alpha: Double = 1) {
        self.init(
            .sRGB,
            red: Double((hex >> 16) & 0xFF) / 255,
            green: Double((hex >> 8) & 0xFF) / 255,
            blue: Double(hex & 0xFF) / 255,
            opacity: alpha
        )
    }
}

struct AppBackground: View {
    var body: some View {
        ZStack {
            Theme.bg
            RadialGradient(
                colors: [Theme.cyan.opacity(0.10), .clear],
                center: UnitPoint(x: 0.08, y: 0.02),
                startRadius: 0,
                endRadius: 420
            )
            RadialGradient(
                colors: [Theme.pink.opacity(0.10), .clear],
                center: UnitPoint(x: 0.95, y: 0.06),
                startRadius: 0,
                endRadius: 420
            )
            RadialGradient(
                colors: [Theme.violet.opacity(0.08), .clear],
                center: UnitPoint(x: 0.5, y: 1.05),
                startRadius: 0,
                endRadius: 500
            )
        }
        .ignoresSafeArea()
    }
}

struct BrandMark: View {
    var size: CGFloat = 26

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: size * 0.3, style: .continuous)
                .fill(Color.black)
                .overlay(
                    RoundedRectangle(cornerRadius: size * 0.3, style: .continuous)
                        .stroke(Color.white.opacity(0.16), lineWidth: 1)
                )
            Text("My")
                .font(.system(size: size * 0.44, weight: .black))
                .italic()
                .foregroundStyle(Theme.gradient)
        }
        .frame(width: size, height: size)
    }
}
