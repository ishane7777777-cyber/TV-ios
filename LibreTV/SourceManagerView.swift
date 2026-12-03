import SwiftUI

struct SourceManagerView: View {
    @EnvironmentObject private var store: AppStore
    @State private var draft: SourceDraft?
    @State private var pendingDelete: SourceConfig?
    @State private var showReset = false

    var body: some View {
        ZStack {
            AppBackground()
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 14) {
                    infoCard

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

                    ForEach(store.sources) { source in
                        sourceCard(source)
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

    private func sourceCard(_ source: SourceConfig) -> some View {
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
