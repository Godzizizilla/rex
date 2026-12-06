import AppKit
import ServiceManagement
import SwiftUI

enum Settings {
    static let notifications = "notificationsEnabled"
    static let sound = "soundEnabled"
    static let hotkeys = "hotkeysEnabled"

    static func registerDefaults() {
        UserDefaults.standard.register(defaults: [notifications: false, sound: true, hotkeys: true])
    }
}

@MainActor
@Observable
final class MainNavigation {
    var section: MainSection? = .requests
}

@MainActor
final class MainWindowController {
    private var window: NSWindow?
    private let state: AppState
    private let navigation = MainNavigation()

    private static let defaultSize = NSSize(width: 1120, height: 720)
    private static let minSize = NSSize(width: 900, height: 560)
    private static let autosaveName = "VouchMainWindow"

    init(state: AppState) { self.state = state }

    func show(section: MainSection = .requests) {
        navigation.section = section
        if window == nil {
            let w = NSWindow(contentRect: NSRect(origin: .zero, size: Self.defaultSize),
                             styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
                             backing: .buffered, defer: false)
            w.title = "Vouch"
            w.isReleasedWhenClosed = false
            w.toolbarStyle = .unified
            let host = NSHostingController(rootView: MainView(state: state, navigation: navigation))
            host.sizingOptions = []
            w.contentViewController = host
            w.contentMinSize = Self.minSize
            if !w.setFrameUsingName(Self.autosaveName) {
                w.setContentSize(Self.defaultSize)
                w.center()
            }
            w.setFrameAutosaveName(Self.autosaveName)
            window = w
        }
        NSApp.activate(ignoringOtherApps: true)
        window?.makeKeyAndOrderFront(nil)

        // Development aid, see IslandController.snapshotForDevelopment.
        if let dir = ProcessInfo.processInfo.environment["VOUCH_SNAPSHOT_DIR"] {
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { [weak self] in
                guard let view = self?.window?.contentView,
                      let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { return }
                view.cacheDisplay(in: view.bounds, to: rep)
                try? rep.representation(using: .png, properties: [:])?
                    .write(to: URL(fileURLWithPath: dir).appendingPathComponent("main.png"))
            }
        }
    }
}

enum MainSection: String, CaseIterable, Identifiable {
    case requests, whitelist, auto, forwards, settings
    var id: String { rawValue }

    var title: String {
        switch self {
        case .requests: return "请求"
        case .whitelist: return "白名单"
        case .auto: return "自动审批"
        case .forwards: return "端口转发"
        case .settings: return "设置"
        }
    }

    var symbol: String {
        switch self {
        case .requests: return "list.bullet.rectangle"
        case .whitelist: return "checkmark.shield"
        case .auto: return "bolt"
        case .forwards: return "point.3.connected.trianglepath.dotted"
        case .settings: return "gearshape"
        }
    }
}

struct MainView: View {
    let state: AppState
    @Bindable var navigation: MainNavigation

    var body: some View {
        NavigationSplitView {
            List(MainSection.allCases, selection: $navigation.section) { s in
                HStack {
                    Label(s.title, systemImage: s.symbol)
                    Spacer()
                    if s == .requests && !state.pending.isEmpty {
                        Text("\(state.pending.count)").font(.caption.bold())
                            .padding(.horizontal, 6).background(Capsule().fill(Palette.warn)).foregroundStyle(.black)
                    }
                    if s == .auto && state.daemon.auto.active {
                        Image(systemName: "bolt.fill").foregroundStyle(Palette.auto)
                    }
                    if s == .forwards && !state.forwards.isEmpty {
                        Text("\(state.forwards.count)").font(.caption).foregroundStyle(.secondary)
                    }
                }
                .tag(s)
            }
            .navigationSplitViewColumnWidth(min: 180, ideal: 200, max: 240)
            .safeAreaInset(edge: .bottom) { DaemonStatus(state: state).padding(12) }
        } detail: {
            switch navigation.section ?? .requests {
            case .requests: RequestsView(state: state)
            case .whitelist: WhitelistView(state: state)
            case .auto: AutoApproveView(state: state)
            case .forwards: ForwardsView(state: state)
            case .settings: SettingsView(state: state)
            }
        }
    }
}

struct DaemonStatus: View {
    let state: AppState

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 6) {
                Circle().fill(state.connected ? Palette.ok : Palette.danger).frame(width: 8, height: 8)
                Text(state.connected ? "vouchd 运行中" : "vouchd 未连接").font(.caption).foregroundStyle(.secondary)
                Spacer()
            }
            if let e = state.daemonError, !state.connected {
                Text(e).font(.caption2).foregroundStyle(.secondary).lineLimit(4)
                Button("重启 vouchd") { state.restartDaemon() }.controlSize(.small)
            }
        }
    }
}

// MARK: - Requests

struct RequestsView: View {
    let state: AppState
    @State private var selection: Int?
    @State private var filter = "all"

    private var items: [VouchRequest] {
        state.recent.filter { r in
            switch filter {
            case "pending": return r.isPending
            case "auto": return r.approvedBy == "auto"
            case "failed": return ["rejected", "timeout", "cancelled", "failed"].contains(r.status) || (r.exitCode ?? 0) != 0
            default: return true
            }
        }
    }

    var body: some View {
        HStack(spacing: 0) {
            VStack(spacing: 0) {
                Picker("", selection: $filter) {
                    Text("全部").tag("all")
                    Text("待审批").tag("pending")
                    Text("自动审批").tag("auto")
                    Text("异常").tag("failed")
                }
                .pickerStyle(.segmented)
                .labelsHidden()
                .padding(.horizontal, 12)
                .padding(.vertical, 10)
                Divider()
                if items.isEmpty {
                    Text("没有请求").foregroundStyle(.secondary).frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    List(items, selection: $selection) { r in
                        RequestRow(request: r).tag(r.id)
                    }
                    .listStyle(.inset)
                }
            }
            .frame(width: 340)

            Divider()

            Group {
                if let id = selection, let r = state.requests[id] {
                    RequestDetail(request: r, state: state)
                } else {
                    ContentUnavailableView("选择一个请求", systemImage: "list.bullet.rectangle",
                                           description: Text("在左侧列表中选择请求以查看详情"))
                }
            }
            .frame(minWidth: 380, maxWidth: .infinity, maxHeight: .infinity)
        }
        .navigationTitle("请求")
        .toolbar {
            Button { state.loadHistory() } label: { Label("加载更早的历史", systemImage: "clock.arrow.circlepath") }
                .help("加载更早的历史")
        }
        .onAppear(perform: selectDefault)
        .onChange(of: state.requests.count) { selectDefault() }
    }

    private func selectDefault() {
        if selection == nil {
            selection = state.pending.first?.id ?? state.recent.first?.id
        }
    }
}

extension VouchRequest {
    var statusColor: Color {
        switch status {
        case "pending": return Palette.warn
        case "completed": return (exitCode ?? 0) == 0 ? Palette.ok : Palette.warn
        case "running", "approved": return .blue
        case "rejected", "failed": return Palette.danger
        default: return .secondary
        }
    }
}

struct RequestRow: View {
    let request: VouchRequest

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: request.kindSymbol)
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(.secondary)
                .frame(width: 26, height: 26)
                .background(RoundedRectangle(cornerRadius: 6, style: .continuous).fill(Color.primary.opacity(0.06)))
            VStack(alignment: .leading, spacing: 3) {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text(request.desc).font(.system(size: 13, weight: .medium)).lineLimit(1)
                    Spacer(minLength: 4)
                    Text(Fmt.listTime(request.createdAt)).font(.caption).monospacedDigit().foregroundStyle(.secondary)
                }
                Text(request.summary)
                    .font(.system(size: 11, design: .monospaced))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
                HStack(spacing: 4) {
                    Text(request.server).font(.caption).foregroundStyle(.secondary)
                    Text(verbatim: "#\(request.id)").font(.caption).monospacedDigit().foregroundStyle(.tertiary)
                    Spacer(minLength: 4)
                    StatusBadge(request: request)
                }
            }
        }
        .padding(.vertical, 5)
    }
}

/// Status as a colored dot with a neutral label, so it stays readable on a selected row.
struct StatusBadge: View {
    let request: VouchRequest

    var body: some View {
        HStack(spacing: 4) {
            if request.approvedBy == "auto" {
                Image(systemName: "bolt.fill").font(.system(size: 9)).foregroundStyle(Palette.auto)
            }
            Circle().fill(request.statusColor).frame(width: 6, height: 6)
            Text(request.statusLabel).font(.caption).foregroundStyle(.secondary)
        }
    }
}

struct StatusPill: View {
    let request: VouchRequest

    var body: some View {
        HStack(spacing: 5) {
            Circle().fill(request.statusColor).frame(width: 7, height: 7)
            Text(request.statusLabel).font(.system(size: 12, weight: .medium))
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 4)
        .background(Capsule().fill(request.statusColor.opacity(0.14)))
    }
}

struct DetailCard<Content: View>: View {
    var title: String?
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if let title {
                Text(title).font(.system(size: 11, weight: .semibold)).foregroundStyle(.secondary)
            }
            content
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Color.primary.opacity(0.035)))
        .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(Color.primary.opacity(0.07), lineWidth: 1))
    }
}

struct RequestDetail: View {
    let request: VouchRequest
    let state: AppState

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                header
                DetailCard {
                    RequestBody(request: request, showTitle: false)
                    if request.isPending {
                        Divider().padding(.vertical, 4)
                        DecisionBar(request: request, state: state).id(request.id)
                    }
                }
                DetailCard(title: "时间线") { meta }
                if let fb = request.feedback, !fb.isEmpty {
                    DetailCard(title: "拒绝原因") { Text(fb).font(.callout).textSelection(.enabled) }
                }
                if let err = request.error, !err.isEmpty {
                    DetailCard(title: "错误") {
                        Text(err).font(.callout).foregroundStyle(Palette.danger).textSelection(.enabled)
                    }
                }
                if let out = request.output, !out.isEmpty {
                    DetailCard(title: outputTitle) { CodeBox(text: out, maxHeight: 360) }
                }
            }
            .padding(20)
            .frame(maxWidth: 820, alignment: .leading)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private var header: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: request.kindSymbol)
                .font(.system(size: 15, weight: .medium))
                .foregroundStyle(request.statusColor)
                .frame(width: 36, height: 36)
                .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(request.statusColor.opacity(0.14)))
            VStack(alignment: .leading, spacing: 4) {
                Text(request.desc)
                    .font(.system(size: 16, weight: .semibold))
                    .fixedSize(horizontal: false, vertical: true)
                    .textSelection(.enabled)
                Text(verbatim: "\(request.server) · \(request.host) · #\(request.id)")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
                    .textSelection(.enabled)
            }
            Spacer(minLength: 8)
            if request.isPending { DeadlineRing(request: request) }
            StatusPill(request: request).fixedSize()
        }
    }

    private var outputTitle: String {
        let size = request.outputSize ?? 0
        if size > Int64(request.output?.utf8.count ?? 0) {
            return "输出（最后 \(Fmt.bytes(Int64(request.output?.utf8.count ?? 0)))，共 \(Fmt.bytes(size))）"
        }
        return "输出"
    }

    private var meta: some View {
        Grid(alignment: .leading, horizontalSpacing: 14, verticalSpacing: 6) {
            GridRow {
                Text("提交").foregroundStyle(.secondary)
                Text(Fmt.dateTime.string(from: request.createdAt.date))
            }
            if let d = request.decidedAt {
                GridRow {
                    Text("决定").foregroundStyle(.secondary)
                    Text(Fmt.dateTime.string(from: d.date) + (request.approvedByLabel.map { " · \($0)" } ?? ""))
                }
            }
            if let f = request.finishedAt, request.status == "completed" {
                GridRow {
                    Text("结束").foregroundStyle(.secondary)
                    Text(Fmt.dateTime.string(from: f.date) + " · exit \(request.exitCode ?? 0)")
                }
            }
        }
        .font(.callout)
        .monospacedDigit()
    }
}

// MARK: - Whitelist

struct WhitelistView: View {
    let state: AppState
    @State private var kind = "exec"
    @State private var pattern = ""
    @State private var servers = "*"
    @State private var note = ""

    var body: some View {
        let rules = state.config?.whitelist ?? []
        VStack(alignment: .leading, spacing: 0) {
            Table(Array(rules.enumerated()).map { IndexedRule(index: $0.offset, rule: $0.element) }) {
                TableColumn("类型") { Text($0.rule.kind) }.width(70)
                TableColumn("规则") { Text($0.rule.pattern).font(.system(.body, design: .monospaced)) }
                TableColumn("服务器") { Text(($0.rule.servers ?? []).joined(separator: ", ")) }.width(120)
                TableColumn("备注") { Text($0.rule.note ?? "").foregroundStyle(.secondary) }
                TableColumn("") { item in
                    Button(role: .destructive) { state.removeRule(at: item.index) } label: { Image(systemName: "trash") }
                        .buttonStyle(.borderless)
                }.width(30)
            }
            Divider()
            HStack {
                Picker("", selection: $kind) {
                    Text("命令").tag("exec")
                    Text("下载").tag("download")
                    Text("上传").tag("upload")
                    Text("转发").tag("forward")
                }
                .labelsHidden()
                .frame(width: 80)
                TextField(placeholder, text: $pattern).font(.system(.body, design: .monospaced))
                TextField("服务器（逗号分隔，* 表示全部）", text: $servers).frame(width: 200)
                TextField("备注", text: $note).frame(width: 160)
                Button("添加") {
                    let list = servers.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
                    state.addRule(WhitelistRule(type: kind == "exec" ? nil : kind, pattern: pattern,
                                                servers: list.isEmpty ? ["*"] : list, note: note.isEmpty ? nil : note))
                    pattern = ""
                    note = ""
                }
                .disabled(pattern.trimmingCharacters(in: .whitespaces).isEmpty)
            }
            .padding(10)
            Text("命令规则逐个匹配管道/&&/;/换行拆分后的每条命令，* 匹配任意字符。含 $(...)、反引号、写文件重定向、循环、& 或 eval 的命令永远需要人工审批。")
                .font(.caption).foregroundStyle(.secondary).padding([.horizontal, .bottom], 10)
        }
        .navigationTitle("白名单")
        .toolbar {
            Button { state.reloadConfig() } label: { Label("重新加载配置", systemImage: "arrow.clockwise") }
            Button { if let p = state.config?.path { NSWorkspace.shared.open(URL(fileURLWithPath: p)) } } label: {
                Label("编辑配置文件", systemImage: "doc.text")
            }
        }
    }

    private var placeholder: String {
        switch kind {
        case "download", "upload": return "远端路径，如 /var/log/*"
        case "forward": return "host:port，如 localhost:5432"
        default: return "命令，如 tail *"
        }
    }
}

struct IndexedRule: Identifiable {
    let index: Int
    let rule: WhitelistRule
    var id: Int { index }
}

// MARK: - Auto-approve

struct AutoApproveView: View {
    let state: AppState
    @State private var minutes = 30
    @State private var allServers = true
    @State private var selected: Set<String> = []

    var body: some View {
        let a = state.daemon.auto
        Form {
            if a.active {
                Section {
                    LabeledContent("状态") {
                        Label("开启中", systemImage: "bolt.fill").foregroundStyle(Palette.auto)
                    }
                    LabeledContent("结束时间", value: Fmt.time.string(from: (a.until ?? 0).date))
                    LabeledContent("范围", value: (a.servers ?? []).isEmpty ? "全部服务器" : (a.servers ?? []).joined(separator: ", "))
                    LabeledContent("已自动通过", value: "\(a.approved)")
                    LabeledContent("挂起待人工", value: "\(a.held)")
                    Button("立即停止", role: .destructive) { state.stopAuto() }
                }
            } else {
                Section {
                    Picker("时长", selection: $minutes) {
                        ForEach([15, 30, 60, 120, 240].filter { $0 <= (state.config?.autoMaxMinutes ?? 240) }, id: \.self) { m in
                            Text(m < 60 ? "\(m) 分钟" : "\(m / 60) 小时").tag(m)
                        }
                    }
                    Toggle("全部服务器", isOn: $allServers)
                    if !allServers {
                        ForEach(state.serverNames, id: \.self) { name in
                            Toggle(name, isOn: Binding(
                                get: { selected.contains(name) },
                                set: { on in if on { selected.insert(name) } else { selected.remove(name) } }
                            ))
                        }
                    }
                    Button("开启自动审批") {
                        state.startAuto(minutes: minutes, servers: allServers ? [] : selected.sorted())
                    }
                    .disabled(!allServers && selected.isEmpty)
                    if let reason = a.stopReason {
                        Text("上次结束：\(reason)，通过 \(a.approved)，挂起 \(a.held)").font(.caption).foregroundStyle(.secondary)
                    }
                }
            }
            Section("规则") {
                Text("开启期间，策略判定无风险的请求直接通过。命中下列高风险规则、无法完整分析（动态命令、eval 变量、未知脚本经 stdin 传入 shell）、写入系统路径的请求仍然挂起，无人处理则超时返回给 Agent。每分钟请求过多或连续失败会自动熔断。")
                    .font(.callout).foregroundStyle(.secondary)
                DisclosureGroup("高风险规则（\(state.config?.blocklist?.count ?? 0) 条）") {
                    Text((state.config?.blocklist ?? []).joined(separator: "\n"))
                        .font(.system(.caption, design: .monospaced))
                        .textSelection(.enabled)
                }
            }
        }
        .formStyle(.grouped)
        .navigationTitle("自动审批")
    }
}

// MARK: - Forwards

struct ForwardsView: View {
    let state: AppState

    var body: some View {
        Group {
            if state.forwards.isEmpty {
                Text("没有活动的端口转发").foregroundStyle(.secondary).frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                Table(state.forwards) {
                    TableColumn("#") { Text("\($0.id)") }.width(30)
                    TableColumn("本地") { Text("127.0.0.1:\($0.localPort)").font(.system(.body, design: .monospaced)) }
                    TableColumn("远端") { Text("\($0.remoteHost):\($0.remotePort) @ \($0.server)") }
                    TableColumn("到期") { f in
                        TimelineView(.periodic(from: .now, by: 30)) { _ in
                            Text("\(Fmt.time.string(from: f.expiresAt.date))（剩 \(Fmt.remaining(until: f.expiresAt))）")
                        }
                    }
                    TableColumn("说明") { Text($0.desc).foregroundStyle(.secondary) }
                    TableColumn("") { f in
                        Button("关闭") { state.closeForward(f.id) }
                    }.width(50)
                }
            }
        }
        .navigationTitle("端口转发")
    }
}

// MARK: - Settings

struct SettingsView: View {
    let state: AppState
    @AppStorage(Settings.notifications) private var notifications = false
    @AppStorage(Settings.sound) private var sound = true
    @AppStorage(Settings.hotkeys) private var hotkeys = true
    @State private var launchAtLogin = SMAppService.mainApp.status == .enabled
    @State private var skillMessage: String?

    var body: some View {
        Form {
            Section("提醒") {
                Toggle("新请求时播放提示音", isOn: $sound)
                Toggle("同时发送系统通知（可在通知上直接批准/拒绝）", isOn: $notifications)
                    .onChange(of: notifications) { if notifications { Notifier.shared.requestAuthorization() } }
            }
            Section("快捷键") {
                Toggle("启用全局快捷键", isOn: $hotkeys)
                    .onChange(of: hotkeys) { AppDelegate.shared?.applyHotkeys() }
                Text("⌃⌥Y 批准当前请求（高风险请求需在弹窗中按住批准）\n⌃⌥N 拒绝当前请求并填写原因\n⌃⌥R 展开/收起弹窗")
                    .font(.callout).foregroundStyle(.secondary)
            }
            Section("系统") {
                Toggle("登录时启动", isOn: $launchAtLogin)
                    .onChange(of: launchAtLogin) {
                        do {
                            if launchAtLogin { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
                        } catch {
                            launchAtLogin = SMAppService.mainApp.status == .enabled
                        }
                    }
                LabeledContent("配置文件", value: state.config?.path ?? "-")
                HStack {
                    Button("编辑配置") { if let p = state.config?.path { NSWorkspace.shared.open(URL(fileURLWithPath: p)) } }
                    Button("重新加载配置") { state.reloadConfig() }
                    Button("重启 vouchd") { state.restartDaemon() }
                }
            }
            Section("Agent") {
                Text("安装 Claude Code Skill，让 Agent 知道如何使用 vouch（写入 ~/.claude/skills/vouch/SKILL.md）。")
                    .font(.callout).foregroundStyle(.secondary)
                HStack {
                    Button("安装 Skill") { installSkill() }
                    if let m = skillMessage { Text(m).font(.caption).foregroundStyle(.secondary) }
                }
            }
        }
        .formStyle(.grouped)
        .navigationTitle("设置")
    }

    private func installSkill() {
        let vouch = Bundle.main.bundleURL.appendingPathComponent("Contents/Helpers/vouch")
        guard FileManager.default.isExecutableFile(atPath: vouch.path) else {
            skillMessage = "App 内未找到 vouch，请在终端运行：vouch skill install"
            return
        }
        let p = Process()
        p.executableURL = vouch
        p.arguments = ["skill", "install"]
        let out = Pipe()
        p.standardOutput = out
        p.standardError = out
        do {
            try p.run()
            p.waitUntilExit()
            skillMessage = String(decoding: out.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
                .trimmingCharacters(in: .whitespacesAndNewlines)
        } catch {
            skillMessage = error.localizedDescription
        }
    }
}
