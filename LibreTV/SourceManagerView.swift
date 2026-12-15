import SwiftUI

struct SourceManagerView: View {
    @EnvironmentObject private var store: AppStore
    @State private var draft: SourceDraft?
    @State private var pendingDelete: SourceConfig?
    @State private var showReset = false
    @State private var speedResults: [String: SourceSpeedResult] = [:]
    @State private var testingKeys: Set<String> = []
    @State private var testingAll = false
    @State private var refreshingConfig = false
    @State private var configMessage: String?

    private var fastestText: String? {
        guard let entry = speedResults.filter({ $0.value.ok })
                .min(by: { $0.value.latencyMs < $1.value.latencyMs }) else { return nil }
        let name = store.sources.first { $0.key == entry.key }?.name ?? entry.key
        return "最快：\(name) \(entry.value.latencyMs)ms"
    }

    private func measure(_ source: SourceConfig) async {
        let shouldRun: Bool = await MainActor.run {
            if testingKeys.contains(source.key) { return false }
            testingKeys.insert(source.key)
            speedResults[source.key] = SourceSpeedResult(testing: true)
            return true
        }
        if !shouldRun { return }
        let result = await APIClient.shared.testSpeed(source: source)
        await MainActor.run {
            speedResults[source.key] = result
            testingKeys.remove(source.key)
        }
    }

    private func measureAll() {
        if testingAll { return }
        testingAll = true
        Task {
            await withTaskGroup(of: Void.self) { group in
                for source in store.sources {
                    group.addTask { await self.measure(source) }
                }
            }
            await MainActor.run { testingAll = false }
        }
    }

    var body: some View {
        ZStack {
            AppBackground()
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 14) {
                    infoCard
                    configSyncCard

                    HStack {
                        Text("全部数据源")
                            .font(.system(size: 15, weight: .bold))
                            .foregroundColor(Theme.text)
                        Text("\(store.sources.count)")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundColor(Theme.sub)
                        Spacer()
                        Button(action: { draft = SourceDraft(source: nil) }) {
                            HStack(spacing: 4) {
                                Image(systemName: "plus")
                                    .font(.system(size: 10, weight: .bold))
                                Text("添加")
                                    .font(.system(size: 11, weight: .semibold))
                            }
                            .foregroundColor(Color(hex: 0x06121A))
                            .padding(.horizontal, 12)
                            .frame(height: 30)
                            .background(Theme.gradient)
                            .cornerRadius(9)
                        }
                        .buttonStyle(PlainButtonStyle())
                    }
                    .padding(.top, 4)

                    HStack(spacing: 10) {
                        Button(action: measureAll) {
                            HStack(spacing: 4) {
                                Image(systemName: "speedometer")
                                    .font(.system(size: 11, weight: .semibold))
                                Text(testingAll ? "测速中…" : "一键测速")
                                    .font(.system(size: 11, weight: .semibold))
                            }
                            .foregroundColor(Theme.cyan)
                            .padding(.horizontal, 12)
                            .frame(height: 30)
                            .background(Theme.cyan.opacity(0.12))
                            .overlay(
                                RoundedRectangle(cornerRadius: 9)
                                    .stroke(Theme.cyan.opacity(0.35), lineWidth: 1)
                            )
                            .cornerRadius(9)
                        }
                        .buttonStyle(PlainButtonStyle())
                        .disabled(testingAll)

                        Text(fastestText ?? "点击测速查看各源响应")
                            .font(.system(size: 10))
                            .foregroundColor(fastestText == nil ? Theme.sub2 : Theme.sub)
                            .lineLimit(1)
                        Spacer()
                    }

                    ForEach(store.sources) { source in
                        sourceCard(
                            source,
                            speed: speedResults[source.key],
                            testing: testingKeys.contains(source.key),
                            onSpeed: { Task { await measure(source) } }
                        )
                    }

                    Button(action: { showReset = true }) {
                        Text("恢复默认数据源")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundColor(Theme.sub)
                            .frame(maxWidth: .infinity)
                            .frame(height: 40)
                            .background(Color.white.opacity(0.04))
                            .overlay(
                                RoundedRectangle(cornerRadius: 11)
                                    .stroke(Theme.line, lineWidth: 1)
                            )
                            .cornerRadius(11)
                    }
                    .buttonStyle(PlainButtonStyle())
                    .padding(.top, 6)
                    .alert(isPresented: $showReset) {
                        Alert(
                            title: Text("恢复默认数据源"),
                            message: Text("将还原内置源，并移除你添加的自定义源。"),
                            primaryButton: .destructive(Text("恢复")) { store.resetSources() },
                            secondaryButton: .cancel(Text("取消"))
                        )
                    }
                }
                .padding(.horizontal, 18)
                .padding(.top, 14)
                .padding(.bottom, 30)
            }
        }
        .navigationTitle("数据源管理")
        .navigationBarTitleDisplayMode(.inline)
        .navigationBarHidden(false)
        .sheet(item: $draft) { item in
            SourceEditorView(draft: item)
                .environmentObject(store)
        }
        .alert(item: $pendingDelete) { source in
            Alert(
                title: Text("删除「\(source.name)」"),
                message: Text("删除后需要重新添加才能使用。"),
                primaryButton: .destructive(Text("删除")) { store.deleteSource(source) },
                secondaryButton: .cancel(Text("取消"))
            )
        }
    }

    private var infoCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Image(systemName: "antenna.radiowaves.left.and.right")
                    .font(.system(size: 13))
                    .foregroundColor(Theme.cyan)
                Text("聚合接口")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundColor(Theme.text)
                Spacer()
                Text("tv.19lab.top")
                    .font(.system(size: 10))
                    .foregroundColor(Theme.sub)
            }
            Text("搜索与详情默认请求聚合接口，下面列出的 AppleCMS 源会并行参与搜索。关掉某个源即可让它不参与查询。")
                .font(.system(size: 10))
                .foregroundColor(Theme.sub2)
                .lineSpacing(4)
        }
        .padding(13)
        .background(Theme.card)
        .overlay(
            RoundedRectangle(cornerRadius: 14)
                .stroke(Theme.line, lineWidth: 1)
        )
        .cornerRadius(14)
    }

    private var configSyncCard: some View {
        HStack(spacing: 10) {
            Circle()
                .fill(Theme.cyan)
                .frame(width: 6, height: 6)
            VStack(alignment: .leading, spacing: 2) {
                Text(store.sourceConfigVersion > 0
                     ? "官方源配置 v\(store.sourceConfigVersion) · \(formattedConfigTime(store.sourceConfigUpdatedAt)) 更新"
                     : "尚未同步远程配置，当前使用内置源")
                    .font(.system(size: 10))
                    .foregroundColor(Theme.sub)
                if let message = configMessage {
                    Text(message)
                        .font(.system(size: 9))
                        .foregroundColor(Theme.cyan)
                        .lineLimit(1)
                }
            }
            Spacer(minLength: 6)
            Button(action: { refreshConfig() }) {
                Text(refreshingConfig ? "同步中…" : "检查源更新")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundColor(refreshingConfig ? Theme.sub2 : Theme.cyan)
                    .padding(.horizontal, 10)
                    .frame(height: 28)
                    .background(Theme.cyan.opacity(refreshingConfig ? 0.05 : 0.14))
                    .overlay(
                        RoundedRectangle(cornerRadius: 8)
                            .stroke(Theme.cyan.opacity(0.3), lineWidth: 1)
                    )
                    .cornerRadius(8)
            }
            .buttonStyle(PlainButtonStyle())
            .disabled(refreshingConfig)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .background(Theme.cyan.opacity(0.06))
        .overlay(
            RoundedRectangle(cornerRadius: 12)
                .stroke(Theme.cyan.opacity(0.2), lineWidth: 1)
        )
        .cornerRadius(12)
    }

    private func refreshConfig() {
        guard !refreshingConfig else { return }
        refreshingConfig = true
        configMessage = nil
        Task {
            let result = await store.refreshSources()
            await MainActor.run {
                refreshingConfig = false
                if result.ok {
                    configMessage = result.changed ? "已更新到 v\(result.version)" : "已是最新 v\(result.version)"
                } else {
                    configMessage = "同步失败：\(result.error ?? "网络异常")"
                }
            }
        }
    }

    private func formattedConfigTime(_ iso: String) -> String {
        let isoFormatter = ISO8601DateFormatter()
        isoFormatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        var date = isoFormatter.date(from: iso)
        if date == nil {
            isoFormatter.formatOptions = [.withInternetDateTime]
            date = isoFormatter.date(from: iso)
        }
        guard let parsed = date else {
            return String(iso.prefix(16)).replacingOccurrences(of: "T", with: " ")
        }
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "zh_CN")
        formatter.dateFormat = "MM-dd HH:mm"
        return formatter.string(from: parsed)
    }

    private func sourceCard(
        _ source: SourceConfig,
        speed: SourceSpeedResult?,
        testing: Bool,
        onSpeed: @escaping () -> Void
    ) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Text(source.name)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundColor(source.enabled ? Theme.text : Theme.sub)
                    .lineLimit(1)
                if source.isBuiltIn {
                    Text("内置")
                        .font(.system(size: 8, weight: .bold))
                        .foregroundColor(Theme.cyan)
                        .padding(.horizontal, 5)
                        .padding(.vertical, 2)
                        .background(Theme.cyan.opacity(0.12))
                        .cornerRadius(4)
                } else {
                    Text("自定义")
                        .font(.system(size: 8, weight: .bold))
                        .foregroundColor(Theme.violet)
                        .padding(.horizontal, 5)
                        .padding(.vertical, 2)
                        .background(Theme.violet.opacity(0.14))
                        .cornerRadius(4)
                }
                Spacer()
                Toggle("", isOn: Binding(
                    get: { source.enabled },
                    set: { _ in store.toggleSource(source) }
                ))
                .labelsHidden()
                .toggleStyle(SwitchToggleStyle(tint: Theme.cyan))
                .scaleEffect(0.82)
            }

            Text(source.url)
                .font(.system(size: 10))
                .foregroundColor(Theme.sub2)
                .lineLimit(1)

            HStack(spacing: 8) {
                Button(action: { draft = SourceDraft(source: source) }) {
                    HStack(spacing: 4) {
                        Image(systemName: "square.and.pencil")
                            .font(.system(size: 9))
                        Text("编辑")
                            .font(.system(size: 10, weight: .medium))
                    }
                    .foregroundColor(Theme.sub)
                    .padding(.horizontal, 10)
                    .frame(height: 26)
                    .background(Color.white.opacity(0.05))
                    .cornerRadius(7)
                }
                .buttonStyle(PlainButtonStyle())

                Button(action: onSpeed) {
                    HStack(spacing: 4) {
                        Image(systemName: "speedometer")
                            .font(.system(size: 9))
                        Text(testing ? "测速中" : "测速")
                            .font(.system(size: 10, weight: .medium))
                    }
                    .foregroundColor(Theme.cyan)
                    .padding(.horizontal, 10)
                    .frame(height: 26)
                    .background(Theme.cyan.opacity(0.10))
                    .cornerRadius(7)
                }
                .buttonStyle(PlainButtonStyle())
                .disabled(testing)

                if !source.isBuiltIn {
                    Button(action: { pendingDelete = source }) {
                        HStack(spacing: 4) {
                            Image(systemName: "trash")
                                .font(.system(size: 9))
                            Text("删除")
                                .font(.system(size: 10, weight: .medium))
                        }
                        .foregroundColor(Theme.red.opacity(0.85))
                        .padding(.horizontal, 10)
                        .frame(height: 26)
                        .background(Theme.red.opacity(0.08))
                        .cornerRadius(7)
                    }
                    .buttonStyle(PlainButtonStyle())
                }
                Spacer()
            }

            if let speed = speed {
                HStack(spacing: 8) {
                    Text("响应")
                        .font(.system(size: 10))
                        .foregroundColor(Theme.sub2)
                    Text(speed.display)
                        .font(.system(size: 10, weight: .medium))
                        .foregroundColor(speed.testing ? Theme.gold : (speed.ok ? Theme.cyan : Theme.red))
                        .lineLimit(1)
                    Spacer()
                }
            }
        }
        .padding(12)
        .background(Theme.card.opacity(source.enabled ? 1 : 0.55))
        .overlay(
            RoundedRectangle(cornerRadius: 13)
                .stroke(source.enabled ? Theme.lineStrong : Theme.line, lineWidth: 1)
        )
        .cornerRadius(13)
    }
}

// MARK: - 草稿

struct SourceDraft: Identifiable {
    let id = UUID()
    let source: SourceConfig?
}

struct SourceEditorView: View {
    @EnvironmentObject private var store: AppStore
    @Environment(\.presentationMode) private var presentationMode

    let draft: SourceDraft

    @State private var name: String
    @State private var url: String
    @State private var detail: String

    init(draft: SourceDraft) {
        self.draft = draft
        _name = State(initialValue: draft.source?.name ?? "")
        _url = State(initialValue: draft.source?.url ?? "")
        _detail = State(initialValue: draft.source?.detail ?? "")
    }

    private var isEditing: Bool { draft.source != nil }

    private var canSave: Bool {
        !name.trimmingCharacters(in: .whitespaces).isEmpty &&
        url.trimmingCharacters(in: .whitespaces).lowercased().hasPrefix("http")
    }

    var body: some View {
        NavigationView {
            Form {
                Section(header: Text("基础信息").foregroundColor(Theme.sub)) {
                    TextField("名称，例如：我的资源", text: $name)
                    TextField("接口地址，https://example.com/api.php/provide/vod", text: $url)
                        .autocapitalization(.none)
                        .disableAutocorrection(true)
                    TextField("站点主页（可选）", text: $detail)
                        .autocapitalization(.none)
                        .disableAutocorrection(true)
                }
                Section(footer: Text("支持标准 AppleCMS 的 provide/vod 接口，保存后会立即参与搜索。")
                    .foregroundColor(Theme.sub2)
                    .font(.system(size: 10))) {
                    Text("新建源会立即启用，可在列表中随时关闭")
                        .font(.system(size: 11))
                        .foregroundColor(Theme.sub)
                }
            }
            .navigationTitle(isEditing ? "编辑数据源" : "添加数据源")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { presentationMode.wrappedValue.dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("保存") { save() }
                        .disabled(!canSave)
                }
            }
        }
        .preferredColorScheme(.dark)
    }

    private func save() {
        if let source = draft.source {
            store.updateSource(source, name: name, url: url, detail: detail)
        } else {
            store.addSource(name: name, url: url, detail: detail)
        }
        presentationMode.wrappedValue.dismiss()
    }
}
