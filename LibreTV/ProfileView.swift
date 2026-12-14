import SwiftUI

struct ProfileView: View {
    @EnvironmentObject private var store: AppStore
    @State private var showClearConfirm = false

    private var version: String {
        Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0"
    }

    var body: some View {
        NavigationView {
            ZStack {
                AppBackground()
                ScrollView(showsIndicators: false) {
                    VStack(alignment: .leading, spacing: 0) {
                        header
                        statsRow
                        continueSection
                        favoriteSection
                        toolSettingsSection
                        aboutSection
                    }
                    .padding(.horizontal, 20)
                    .padding(.top, 10)
                    .padding(.bottom, 32)
                }
            }
            .navigationBarHidden(true)
        }
        .navigationViewStyle(StackNavigationViewStyle())
        .alert(isPresented: $showClearConfirm) {
            Alert(
                title: Text("清空观看记录"),
                message: Text("清空后无法恢复，确定继续吗？"),
                primaryButton: .destructive(Text("清空")) { store.clearHistory() },
                secondaryButton: .cancel(Text("取消"))
            )
        }
    }

    // MARK: 头部

    private var header: some View {
        HStack(spacing: 14) {
            ZStack {
                // 深空玻璃底
                RoundedRectangle(cornerRadius: 20)
                    .fill(
                        LinearGradient(
                            colors: [Color(hex: 0x1B2740), Color(hex: 0x0D1424), Color(hex: 0x050810)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )

                // 左上青色氛围光
                RoundedRectangle(cornerRadius: 20)
                    .fill(
                        RadialGradient(
                            gradient: Gradient(colors: [Theme.cyan.opacity(0.30), Color.clear]),
                            center: .topLeading,
                            startRadius: 0,
                            endRadius: 72
                        )
                    )

                // 右下粉色氛围光
                RoundedRectangle(cornerRadius: 20)
                    .fill(
                        RadialGradient(
                            gradient: Gradient(colors: [Theme.pink.opacity(0.24), Color.clear]),
                            center: .bottomTrailing,
                            startRadius: 0,
                            endRadius: 80
                        )
                    )

                // 顶部玻璃高光
                RoundedRectangle(cornerRadius: 20)
                    .fill(
                        LinearGradient(
                            colors: [Color.white.opacity(0.14), Color.clear],
                            startPoint: .top,
                            endPoint: .center
                        )
                    )

                Text("7")
                    .font(.system(size: 32, weight: .black))
                    .italic()
                    .foregroundStyle(
                        LinearGradient(
                            colors: [Color.white, Color(hex: 0xA8F8FF), Theme.violet],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
            }
            .frame(width: 62, height: 62)
            .overlay(
                RoundedRectangle(cornerRadius: 20)
                    .stroke(Color.white.opacity(0.16), lineWidth: 1)
            )
            .shadow(color: Theme.violet.opacity(0.45), radius: 18, x: 0, y: 8)

            VStack(alignment: .leading, spacing: 6) {
                Text("我的空间")
                    .font(.system(size: 21, weight: .heavy))
                    .foregroundColor(Theme.text)
                Text("收藏、记录与数据源\n都保存在本机")
                    .font(.system(size: 10.5))
                    .foregroundColor(Theme.sub)
                    .lineSpacing(3)
            }
            Spacer()
        }
        .padding(.top, 6)
    }

    private var statsRow: some View {
        HStack(spacing: 9) {
            statCard(value: "\(store.favorites.count)", title: "收藏", tint: Theme.pink)
            statCard(value: "\(store.history.count)", title: "观看记录", tint: Theme.cyan)
            statCard(value: "\(store.enabledSources.count)", title: "启用源", tint: Theme.violet)
        }
        .padding(.top, 20)
    }

    private func statCard(value: String, title: String, tint: Color) -> some View {
        VStack(spacing: 7) {
            Text(value)
                .font(.system(size: 20, weight: .heavy))
                .foregroundColor(tint)
            Text(title)
                .font(.system(size: 9.5))
                .foregroundColor(Theme.sub)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 14)
        .background(Theme.card)
        .overlay(RoundedRectangle(cornerRadius: 14).stroke(Theme.line, lineWidth: 1))
        .cornerRadius(14)
    }

    private func sectionBar(_ title: String, action: String? = nil, onAction: (() -> Void)? = nil) -> some View {
        HStack(spacing: 9) {
            RoundedRectangle(cornerRadius: 3)
                .fill(Theme.gradient)
                .frame(width: 3, height: 15)
            Text(title)
                .font(.system(size: 15, weight: .heavy))
                .foregroundColor(Theme.text)
            Spacer()
            if let action = action {
                Button(action: { onAction?() }) {
                    Text(action).font(.system(size: 10)).foregroundColor(Theme.sub2)
                }
                .buttonStyle(PlainButtonStyle())
            }
        }
    }

    // MARK: 继续观看

    @ViewBuilder
    private var continueSection: some View {
        if !store.history.isEmpty {
            VStack(alignment: .leading, spacing: 12) {
                sectionBar("继续观看", action: "全部 · 清空") { showClearConfirm = true }
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 9) {
                        ForEach(store.history.prefix(8)) { entry in
                            historyCard(entry)
                        }
                    }
                }
            }
            .padding(.top, 24)
        }
    }

    private func historyCard(_ entry: HistoryEntry) -> some View {
        ZStack(alignment: .topTrailing) {
            NavigationLink(destination: DetailView(
                initial: entry.item,
                alternatives: [entry.item],
                initialEpisode: entry.episodeIndex
            )) {
                HStack(spacing: 11) {
                    ZStack {
                        RemoteImage(urlString: entry.item.pic)
                            .frame(width: 94, height: 64)
                            .cornerRadius(9)
                        Color(hex: 0x05070B).opacity(0.4).cornerRadius(9)
                        Image(systemName: "play.fill")
                            .font(.system(size: 11))
                            .foregroundColor(.white)
                    }
                    VStack(alignment: .leading, spacing: 5) {
                        Text(entry.item.name)
                            .font(.system(size: 12.5, weight: .semibold))
                            .foregroundColor(Theme.text)
                            .lineLimit(1)
                        Text("\(entry.episodeLabel) · \(entry.item.sourceName)")
                            .font(.system(size: 9.5))
                            .foregroundColor(Theme.sub2)
                            .lineLimit(1)
                        GeometryReader { geo in
                            ZStack(alignment: .leading) {
                                Capsule().fill(Color.white.opacity(0.12))
                                Capsule().fill(Theme.gradient)
                                    .frame(width: max(4, geo.size.width * entry.progressRatio))
                            }
                        }
                        .frame(height: 3)
                    }
                    Spacer(minLength: 0)
                }
                .padding(9)
                .frame(width: 250)
                .background(Theme.card)
                .overlay(RoundedRectangle(cornerRadius: 14).stroke(Theme.line, lineWidth: 1))
                .cornerRadius(14)
            }
            .buttonStyle(PlainButtonStyle())

            Button(action: { store.removeHistory(entry) }) {
                Image(systemName: "xmark")
                    .font(.system(size: 9, weight: .semibold))
                    .foregroundColor(.white.opacity(0.8))
                    .frame(width: 18, height: 18)
                    .background(Color(hex: 0x05070B).opacity(0.7))
                    .cornerRadius(9)
            }
            .buttonStyle(PlainButtonStyle())
            .padding(6)
        }
    }

    // MARK: 收藏

    @ViewBuilder
    private var favoriteSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            sectionBar("我的收藏")
            if store.favorites.isEmpty {
                HStack(spacing: 8) {
                    Image(systemName: "heart")
                        .font(.system(size: 15, weight: .light))
                        .foregroundColor(Theme.sub2)
                    Text("还没有收藏，详情页点按心形即可添加")
                        .font(.system(size: 11))
                        .foregroundColor(Theme.sub2)
                }
                .padding(.vertical, 10)
            } else {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(alignment: .top, spacing: 10) {
                        ForEach(store.favorites) { item in
                            NavigationLink(destination: DetailView(
                                initial: item,
                                alternatives: [item]
                            )) {
                                PosterCard(
                                    title: item.name,
                                    subtitle: item.sourceName,
                                    cover: item.pic,
                                    rating: ""
                                )
                                .frame(width: 100)
                            }
                            .buttonStyle(PlainButtonStyle())
                        }
                    }
                }
            }
        }
        .padding(.top, 24)
    }

    // MARK: 工具与设置

    private var toolSettingsSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            sectionBar("工具与设置")
            VStack(spacing: 0) {
                NavigationLink(destination: SourceManagerView()) {
                    settingRow(
                        icon: "server.rack", tint: Color(hex: 0xB6A4FF), bg: Theme.violet.opacity(0.16),
                        title: "数据源管理",
                        subtitle: "内置 \(store.sources.filter { $0.isBuiltIn }.count) 个源 · 可测速 / 自行添加",
                        chevron: true
                    )
                }
                .buttonStyle(PlainButtonStyle())

                Divider().background(Theme.line)

                HStack(spacing: 12) {
                    settingIcon("shield.lefthalf.filled", tint: Theme.cyan, bg: Theme.cyan.opacity(0.12))
                    VStack(alignment: .leading, spacing: 4) {
                        Text("过滤成人内容")
                            .font(.system(size: 12.5, weight: .medium))
                            .foregroundColor(Theme.text)
                        Text("搜索时向接口传入过滤标记")
                            .font(.system(size: 9.5))
                            .foregroundColor(Theme.sub2)
                    }
                    Spacer()
                    Toggle("", isOn: $store.filterAdult)
                        .labelsHidden()
                        .toggleStyle(SwitchToggleStyle(tint: Theme.cyan))
                }
                .padding(13)

                Divider().background(Theme.line)

                HStack(spacing: 12) {
                    settingIcon("arrow.counterclockwise", tint: Theme.gold, bg: Theme.gold.opacity(0.10))
                    VStack(alignment: .leading, spacing: 4) {
                        Text("恢复内置数据源")
                            .font(.system(size: 12.5, weight: .medium))
                            .foregroundColor(Theme.text)
                        Text("重置为默认源配置")
                            .font(.system(size: 9.5))
                            .foregroundColor(Theme.sub2)
                    }
                    Spacer()
                    Button(action: { store.resetSources() }) {
                        Text("恢复")
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundColor(Theme.cyan)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 6)
                            .background(Theme.cyan.opacity(0.10))
                            .cornerRadius(8)
                            .overlay(RoundedRectangle(cornerRadius: 8).stroke(Theme.cyan.opacity(0.28), lineWidth: 1))
                    }
                    .buttonStyle(PlainButtonStyle())
                }
                .padding(13)
            }
            .background(Theme.card)
            .overlay(RoundedRectangle(cornerRadius: 14).stroke(Theme.line, lineWidth: 1))
            .cornerRadius(14)
        }
        .padding(.top, 24)
    }

    private func settingIcon(_ name: String, tint: Color, bg: Color) -> some View {
        ZStack {
            RoundedRectangle(cornerRadius: 10)
                .fill(bg)
                .frame(width: 34, height: 34)
            Image(systemName: name)
                .font(.system(size: 15, weight: .medium))
                .foregroundColor(tint)
        }
    }

    private func settingRow(icon: String, tint: Color, bg: Color, title: String, subtitle: String, chevron: Bool) -> some View {
        HStack(spacing: 12) {
            settingIcon(icon, tint: tint, bg: bg)
            VStack(alignment: .leading, spacing: 4) {
                Text(title)
                    .font(.system(size: 12.5, weight: .semibold))
                    .foregroundColor(Theme.text)
                Text(subtitle)
                    .font(.system(size: 9.5))
                    .foregroundColor(Theme.sub2)
            }
            Spacer()
            if chevron {
                Image(systemName: "chevron.right")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundColor(Theme.sub2)
            }
        }
        .padding(13)
    }

    // MARK: 关于

    private var aboutSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            sectionBar("关于")
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 10) {
                    BrandMark(size: 26)
                    Text("MyTV Native")
                        .font(.system(size: 12.5, weight: .semibold))
                        .foregroundColor(Theme.text)
                    Spacer()
                    Text("v\(version)")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundColor(Theme.sub)
                }
                Text("原生 Android / iOS 客户端，数据来自 tv.19lab.top 聚合接口及用户自定义源。仅供个人学习与技术研究使用。")
                    .font(.system(size: 9.5))
                    .foregroundColor(Theme.sub2)
                    .lineSpacing(4)
            }
            .padding(14)
            .background(Theme.card)
            .overlay(RoundedRectangle(cornerRadius: 14).stroke(Theme.line, lineWidth: 1))
            .cornerRadius(14)
        }
        .padding(.top, 24)
    }
}
