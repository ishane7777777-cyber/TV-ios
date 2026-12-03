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
                    VStack(alignment: .leading, spacing: 22) {
                        header
                        statsRow
                        continueSection
                        favoriteSection
                        toolSection
                        settingsSection
                        aboutSection
                    }
                    .padding(.horizontal, 18)
                    .padding(.top, 8)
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
                Circle()
                    .fill(Theme.gradient)
                    .frame(width: 58, height: 58)
                Text("L")
                    .font(.system(size: 26, weight: .black))
                    .italic()
                    .foregroundColor(Color(hex: 0x06121A))
            }
            .shadow(color: Theme.cyan.opacity(0.35), radius: 16, x: 0, y: 8)

            VStack(alignment: .leading, spacing: 4) {
                Text("我的空间")
                    .font(.system(size: 20, weight: .heavy))
                    .foregroundColor(Theme.text)
                Text("收藏、记录与数据源都保存在本机")
                    .font(.system(size: 11))
                    .foregroundColor(Theme.sub)
            }
            Spacer()
        }
        .padding(.top, 8)
    }

    private var statsRow: some View {
        HStack(spacing: 10) {
            statCard(value: "\(store.favorites.count)", title: "收藏", tint: Theme.pink)
            statCard(value: "\(store.history.count)", title: "观看记录", tint: Theme.cyan)
            statCard(value: "\(store.enabledSources.count)", title: "启用源", tint: Theme.violet)
        }
    }

    private func statCard(value: String, title: String, tint: Color) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(value)
                .font(.system(size: 22, weight: .heavy))
                .foregroundColor(tint)
            Text(title)
                .font(.system(size: 10))
                .foregroundColor(Theme.sub)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 14)
        .padding(.vertical, 14)
        .background(Theme.card)
        .overlay(
            RoundedRectangle(cornerRadius: 14)
                .stroke(Theme.line, lineWidth: 1)
        )
        .cornerRadius(14)
    }

    // MARK: 继续观看

    @ViewBuilder
    private var continueSection: some View {
        if !store.history.isEmpty {
            VStack(alignment: .leading, spacing: 12) {
                SectionHeader(title: "继续观看", action: "清空") {
                    showClearConfirm = true
                }
                ForEach(store.history.prefix(5)) { entry in
                    HStack(spacing: 10) {
                        NavigationLink(destination: DetailView(
                            initial: entry.item,
                            alternatives: [entry.item],
                            initialEpisode: entry.episodeIndex
                        )) {
                            historyRow(entry)
                        }
                        .buttonStyle(PlainButtonStyle())

                        Button(action: { store.removeHistory(entry) }) {
                            Image(systemName: "xmark")
                                .font(.system(size: 10, weight: .semibold))
                                .foregroundColor(Theme.sub2)
                                .frame(width: 28, height: 28)
                                .background(Color.white.opacity(0.05))
                                .clipShape(Circle())
                        }
                        .buttonStyle(PlainButtonStyle())
                    }
                }
            }
        }
    }

    private func historyRow(_ entry: HistoryEntry) -> some View {
        HStack(spacing: 11) {
            RemoteImage(urlString: entry.item.pic)
                .frame(width: 76, height: 48)
                .cornerRadius(8)
            VStack(alignment: .leading, spacing: 5) {
                Text(entry.item.name)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundColor(Theme.text)
                    .lineLimit(1)
                Text("\(entry.episodeLabel) · \(entry.item.sourceName)")
                    .font(.system(size: 10))
                    .foregroundColor(Theme.sub)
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
        .padding(10)
        .background(Theme.card)
        .overlay(
            RoundedRectangle(cornerRadius: 12)
                .stroke(Theme.line, lineWidth: 1)
        )
        .cornerRadius(12)
    }

    // MARK: 收藏

    @ViewBuilder
    private var favoriteSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeader(title: "我的收藏")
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
                    HStack(alignment: .top, spacing: 11) {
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
                                .frame(width: 104)
                            }
                            .buttonStyle(PlainButtonStyle())
                        }
                    }
                }
            }
        }
    }

    // MARK: 工具

    private var toolSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeader(title: "工具")
            NavigationLink(destination: SourceManagerView()) {
                HStack(spacing: 12) {
                    ZStack {
                        RoundedRectangle(cornerRadius: 10)
                            .fill(Theme.violet.opacity(0.16))
                            .frame(width: 36, height: 36)
                        Image(systemName: "server.rack")
                            .font(.system(size: 15, weight: .medium))
                            .foregroundColor(Color(hex: 0xB6A4FF))
                    }
                    VStack(alignment: .leading, spacing: 3) {
                        Text("数据源管理")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundColor(Theme.text)
                        Text("内置 \(store.sources.filter { $0.isBuiltIn }.count) 个源，可自行添加")
                            .font(.system(size: 10))
                            .foregroundColor(Theme.sub)
                    }
                    Spacer()
                    Image(systemName: "chevron.right")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundColor(Theme.sub2)
                }
                .padding(12)
                .background(Theme.card)
                .overlay(
                    RoundedRectangle(cornerRadius: 14)
                        .stroke(Theme.line, lineWidth: 1)
                )
                .cornerRadius(14)
            }
            .buttonStyle(PlainButtonStyle())
        }
    }

    // MARK: 设置

    private var settingsSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeader(title: "设置")
            VStack(spacing: 0) {
                HStack(spacing: 12) {
                    Image(systemName: "shield.lefthalf.filled")
                        .font(.system(size: 14))
                        .foregroundColor(Theme.cyan)
                        .frame(width: 24)
                    VStack(alignment: .leading, spacing: 3) {
                        Text("过滤成人内容")
                            .font(.system(size: 13, weight: .medium))
                            .foregroundColor(Theme.text)
                        Text("搜索时向接口传入过滤标记")
                            .font(.system(size: 10))
                            .foregroundColor(Theme.sub2)
                    }
                    Spacer()
                    Toggle("", isOn: $store.filterAdult)
                        .labelsHidden()
                        .toggleStyle(SwitchToggleStyle(tint: Theme.cyan))
                }
                .padding(14)

                Divider().background(Theme.line)

                HStack(spacing: 12) {
                    Image(systemName: "arrow.counterclockwise")
                        .font(.system(size: 14))
                        .foregroundColor(Theme.violet)
                        .frame(width: 24)
                    Text("恢复内置数据源")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundColor(Theme.text)
                    Spacer()
                    Button(action: { store.resetSources() }) {
                        Text("恢复")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundColor(Theme.cyan)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 6)
                            .background(Theme.cyan.opacity(0.12))
                            .cornerRadius(8)
                    }
                    .buttonStyle(PlainButtonStyle())
                }
                .padding(14)
            }
            .background(Theme.card)
            .overlay(
                RoundedRectangle(cornerRadius: 14)
                    .stroke(Theme.line, lineWidth: 1)
            )
            .cornerRadius(14)
        }
    }

    private var aboutSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionHeader(title: "关于")
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    BrandMark(size: 24)
                    Text("LibreTV Native")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundColor(Theme.text)
                    Spacer()
                    Text("v\(version)")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundColor(Theme.sub)
                }
                Text("原生 SwiftUI 客户端，数据来自 tv.19lab.top 聚合接口及用户自定义源。仅供个人学习与技术研究使用。")
                    .font(.system(size: 10))
                    .foregroundColor(Theme.sub2)
                    .lineSpacing(4)
            }
            .padding(14)
            .background(Theme.card)
            .overlay(
                RoundedRectangle(cornerRadius: 14)
                    .stroke(Theme.line, lineWidth: 1)
            )
            .cornerRadius(14)
        }
    }
}
