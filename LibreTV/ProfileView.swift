import SwiftUI
import UIKit

private enum AuthMode {
    case login
    case register
}

private struct UpdateAlertInfo: Identifiable {
    let id = UUID()
    let title: String
    let message: String
    let downloadURL: String?
}

struct ProfileView: View {
    @EnvironmentObject private var store: AppStore
    @State private var showClearConfirm = false
    @AppStorage("mytv.showLive") private var showLive = true

    // 账号表单
    @State private var authMode: AuthMode = .login
    @State private var authUsername = ""
    @State private var authPassword = ""
    @State private var authNickname = ""
    @State private var authBusy = false
    @State private var authError: String?

    // 检查更新
    @State private var checkingUpdate = false
    @State private var updateAlert: UpdateAlertInfo?

    private var version: String {
        Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0"
    }

    private var buildNumber: String {
        Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "0"
    }

    var body: some View {
        NavigationView {
            ZStack {
                AppBackground()
                ScrollView(showsIndicators: false) {
                    VStack(alignment: .leading, spacing: 0) {
                        header
                        statsRow
                        accountSection
                        continueSection
                        favoriteSection
                        toolSettingsSection
                        aboutSection
                    }
                    .alert(item: $updateAlert) { info in
                        if let urlString = info.downloadURL {
                            return Alert(
                                title: Text(info.title),
                                message: Text(info.message),
                                primaryButton: .default(Text("前往下载")) { openExternal(urlString) },
                                secondaryButton: .cancel(Text("稍后"))
                            )
                        }
                        return Alert(
                            title: Text(info.title),
                            message: Text(info.message),
                            dismissButton: .default(Text("知道了"))
                        )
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

    // MARK: 账号与同步

    private var accountSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            sectionBar("账号与同步")
            if let user = store.currentUser {
                loggedInCard(user)
            } else {
                loginForm
            }
        }
        .padding(.top, 24)
    }

    private func loggedInCard(_ user: AuthUser) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 12) {
                ZStack {
                    Circle()
                        .fill(Theme.violet.opacity(0.18))
                        .frame(width: 42, height: 42)
                    Text(String(user.displayName.prefix(1)).uppercased())
                        .font(.system(size: 16, weight: .heavy))
                        .foregroundColor(Theme.cyan)
                }
                VStack(alignment: .leading, spacing: 3) {
                    Text(user.displayName)
                        .font(.system(size: 13.5, weight: .semibold))
                        .foregroundColor(Theme.text)
                        .lineLimit(1)
                    Text("@\(user.username)")
                        .font(.system(size: 10))
                        .foregroundColor(Theme.sub2)
                        .lineLimit(1)
                }
                Spacer()
                Text("已登录")
                    .font(.system(size: 9.5, weight: .semibold))
                    .foregroundColor(Theme.cyan)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(Theme.cyan.opacity(0.12))
                    .cornerRadius(7)
            }

            HStack(spacing: 10) {
                Button(action: { syncNow() }) {
                    HStack(spacing: 5) {
                        if store.isSyncingHistory {
                            ProgressView()
                                .scaleEffect(0.65)
                        }
                        Text(store.isSyncingHistory ? "同步中…" : "立即同步")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundColor(Theme.cyan)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 10)
                    .background(Theme.cyan.opacity(0.10))
                    .cornerRadius(10)
                    .overlay(RoundedRectangle(cornerRadius: 10).stroke(Theme.cyan.opacity(0.28), lineWidth: 1))
                }
                .buttonStyle(PlainButtonStyle())
                .disabled(store.isSyncingHistory)

                Button(action: { signOut() }) {
                    Text("退出登录")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundColor(Theme.sub)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 10)
                        .background(Color.white.opacity(0.05))
                        .cornerRadius(10)
                        .overlay(RoundedRectangle(cornerRadius: 10).stroke(Theme.line, lineWidth: 1))
                }
                .buttonStyle(PlainButtonStyle())
            }

            if let last = store.lastSyncAt {
                Text("上次同步：\(syncTimeText(last))")
                    .font(.system(size: 9))
                    .foregroundColor(Theme.sub2)
            }
        }
        .padding(14)
        .background(Theme.card)
        .overlay(RoundedRectangle(cornerRadius: 14).stroke(Theme.line, lineWidth: 1))
        .cornerRadius(14)
    }

    private func syncTimeText(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.dateFormat = "MM-dd HH:mm"
        return formatter.string(from: date)
    }

    private var loginForm: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("登录后观看记录会在手机、TV、Windows 与网页间自动同步")
                .font(.system(size: 10))
                .foregroundColor(Theme.sub2)
                .lineSpacing(2)

            authField(icon: "person", placeholder: "用户名") {
                TextField("用户名", text: $authUsername)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .keyboardType(.asciiCapable)
                    .font(.system(size: 12.5))
                    .foregroundColor(Theme.text)
            }

            authField(icon: "lock", placeholder: "密码") {
                SecureField("密码", text: $authPassword)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .font(.system(size: 12.5))
                    .foregroundColor(Theme.text)
            }

            if authMode == .register {
                authField(icon: "person.crop.circle", placeholder: "昵称（选填）") {
                    TextField("昵称（选填）", text: $authNickname)
                        .autocorrectionDisabled()
                        .font(.system(size: 12.5))
                        .foregroundColor(Theme.text)
                }
            }

            if let error = authError, !error.isEmpty {
                Text(error)
                    .font(.system(size: 10))
                    .foregroundColor(Theme.red)
            }

            HStack(spacing: 10) {
                Button(action: { submitAuth() }) {
                    HStack(spacing: 5) {
                        if authBusy {
                            ProgressView().scaleEffect(0.65)
                        }
                        Text(authBusy ? "请稍候…" : (authMode == .login ? "登录" : "注册"))
                            .font(.system(size: 11.5, weight: .semibold))
                            .foregroundColor(Color(hex: 0x05070B))
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 10)
                    .background(Theme.gradient)
                    .cornerRadius(10)
                }
                .buttonStyle(PlainButtonStyle())
                .disabled(authBusy)

                Button(action: {
                    authMode = (authMode == .login) ? .register : .login
                    authError = nil
                }) {
                    Text(authMode == .login ? "去注册" : "去登录")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundColor(Theme.cyan)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 10)
                        .background(Theme.cyan.opacity(0.10))
                        .cornerRadius(10)
                        .overlay(RoundedRectangle(cornerRadius: 10).stroke(Theme.cyan.opacity(0.28), lineWidth: 1))
                }
                .buttonStyle(PlainButtonStyle())
                .disabled(authBusy)
            }
        }
        .padding(14)
        .background(Theme.card)
        .overlay(RoundedRectangle(cornerRadius: 14).stroke(Theme.line, lineWidth: 1))
        .cornerRadius(14)
    }

    private func authField<Content: View>(icon: String, placeholder: String, @ViewBuilder content: () -> Content) -> some View {
        HStack(spacing: 9) {
            Image(systemName: icon)
                .font(.system(size: 11, weight: .medium))
                .foregroundColor(Theme.sub2)
                .frame(width: 16)
            content()
                .accentColor(Theme.cyan)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 11)
        .padding(.vertical, 10)
        .background(Color.white.opacity(0.04))
        .cornerRadius(10)
        .overlay(RoundedRectangle(cornerRadius: 10).stroke(Theme.line, lineWidth: 1))
    }

    private func submitAuth() {
        guard !authBusy else { return }
        let username = authUsername.trimmingCharacters(in: .whitespacesAndNewlines)
        let password = authPassword
        guard !username.isEmpty, !password.isEmpty else {
            authError = "请输入用户名和密码"
            return
        }
        let nickname = authNickname.trimmingCharacters(in: .whitespacesAndNewlines)
        let isRegister = authMode == .register
        authBusy = true
        authError = nil
        Task {
            let error = await store.authenticate(
                register: isRegister,
                username: username,
                password: password,
                nickname: nickname.isEmpty ? nil : nickname
            )
            await MainActor.run {
                authBusy = false
                if let error = error {
                    authError = error
                } else {
                    authPassword = ""
                    authNickname = ""
                    authError = nil
                }
            }
        }
    }

    private func syncNow() {
        Task { await store.syncHistoryNow() }
    }

    private func signOut() {
        Task { await store.signOut() }
    }

    // MARK: 检查更新

    private func checkUpdate() {
        guard !checkingUpdate else { return }
        checkingUpdate = true
        let currentVersion = version
        let currentBuild = buildNumber
        Task {
            do {
                let result = try await APIClient.shared.checkUpdate(version: currentVersion, build: currentBuild)
                await MainActor.run {
                    checkingUpdate = false
                    if result.hasUpdate, let latest = result.latest {
                        var lines: [String] = []
                        var title = "新版本 v\(latest.version)"
                        if let build = latest.build { title += "（build \(build)）" }
                        if let summary = latest.summary, !summary.isEmpty {
                            lines.append(summary)
                        }
                        if let notes = latest.notes, !notes.isEmpty {
                            let noteText = notes.enumerated().map { "\($0.offset + 1). \($0.element)" }.joined(separator: "\n")
                            lines.append(noteText)
                        }
                        if let tip = latest.tip, !tip.isEmpty {
                            lines.append(tip)
                        }
                        let message = lines.isEmpty ? "发现新版本，建议前往下载页更新。" : lines.joined(separator: "\n\n")
                        updateAlert = UpdateAlertInfo(
                            title: "发现新版本",
                            message: "当前版本 v\(currentVersion)（build \(currentBuild)）\n\n\(title)\n\n\(message)",
                            downloadURL: resolveDownloadURL(latest: latest, downloadPage: result.downloadPage)
                        )
                    } else {
                        updateAlert = UpdateAlertInfo(
                            title: "已是最新版本",
                            message: "当前版本 v\(currentVersion)（build \(currentBuild)）已是最新，无需更新。",
                            downloadURL: nil
                        )
                    }
                }
            } catch {
                await MainActor.run {
                    checkingUpdate = false
                    let message = (error as? LocalizedError)?.errorDescription ?? "请检查网络后重试"
                    updateAlert = UpdateAlertInfo(title: "检查更新失败", message: message, downloadURL: nil)
                }
            }
        }
    }

    private func resolveDownloadURL(latest: UpdateRelease, downloadPage: String?) -> String {
        if let raw = latest.url, !raw.isEmpty {
            if raw.hasPrefix("/") {
                return "https://tv.19lab.top" + raw
            }
            return raw
        }
        if let page = downloadPage, !page.isEmpty { return page }
        return "https://tv.19lab.top/download"
    }

    private func openExternal(_ urlString: String) {
        guard let url = URL(string: urlString) else { return }
        UIApplication.shared.open(url, options: [:], completionHandler: nil)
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

                Button(action: { checkUpdate() }) {
                    HStack(spacing: 12) {
                        settingIcon("arrow.down.circle", tint: Theme.cyan, bg: Theme.cyan.opacity(0.12))
                        VStack(alignment: .leading, spacing: 4) {
                            Text("检查更新")
                                .font(.system(size: 12.5, weight: .medium))
                                .foregroundColor(Theme.text)
                            Text("当前版本 v\(version)（build \(buildNumber)）" + (checkingUpdate ? " · 检查中…" : ""))
                                .font(.system(size: 9.5))
                                .foregroundColor(Theme.sub2)
                        }
                        Spacer()
                        if checkingUpdate {
                            ProgressView().scaleEffect(0.7)
                        } else {
                            Image(systemName: "chevron.right")
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundColor(Theme.sub2)
                        }
                    }
                    .padding(13)
                }
                .buttonStyle(PlainButtonStyle())
                .disabled(checkingUpdate)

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
                    settingIcon("tv.fill", tint: Theme.violet, bg: Theme.violet.opacity(0.12))
                    VStack(alignment: .leading, spacing: 4) {
                        Text("显示直播入口")
                            .font(.system(size: 12.5, weight: .medium))
                            .foregroundColor(Theme.text)
                        Text("关闭后底部导航不再显示「直播」")
                            .font(.system(size: 9.5))
                            .foregroundColor(Theme.sub2)
                    }
                    Spacer()
                    Toggle("", isOn: $showLive)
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
