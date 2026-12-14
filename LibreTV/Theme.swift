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
        // 液态玻璃 Dock：半透明底色 + 系统超薄材质模糊 + 顶部高光细线
        let tab = UITabBarAppearance()
        tab.configureWithDefaultBackground()
        tab.backgroundColor = UIColor(red: 0.04, green: 0.055, blue: 0.08, alpha: 0.62)
        if #available(iOS 15.0, *) {
            tab.backgroundEffect = UIBlurEffect(style: .systemUltraThinMaterialDark)
        } else {
            tab.backgroundEffect = UIBlurEffect(style: .dark)
        }
        // 顶部高光细线：UITabBarAppearance 没有 shadowOffset 属性，改用 shadowImage 铺一条 0.5pt 横线
        let hairline = UIColor.white.withAlphaComponent(0.10)
        let renderer = UIGraphicsImageRenderer(size: CGSize(width: 1, height: 0.5))
        tab.shadowImage = renderer.image { context in
            hairline.setFill()
            context.fill(CGRect(x: 0, y: 0, width: 1, height: 0.5))
        }
        let idle = UIColor(red: 0.373, green: 0.420, blue: 0.494, alpha: 1)
        let active = UIColor(red: 0.133, green: 0.827, blue: 0.933, alpha: 1)
        var item = tab.stackedLayoutAppearance
        item.normal.iconColor = idle
        item.normal.titleTextAttributes = [.foregroundColor: idle]
        item.selected.iconColor = active
        item.selected.titleTextAttributes = [.foregroundColor: active]
        tab.stackedLayoutAppearance = item
        UITabBar.appearance().standardAppearance = tab
        if #available(iOS 15.0, *) {
            UITabBar.appearance().scrollEdgeAppearance = tab
        }
        UITabBar.appearance().tintColor = UIColor(red: 0.13, green: 0.83, blue: 0.93, alpha: 1)
        UITabBar.appearance().isTranslucent = true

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
