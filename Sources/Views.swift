import SwiftUI

@main
struct XiaomiKeyboardApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) var delegate
    var body: some Scene {
        WindowGroup("Xiaomi 键盘", id: "main") { RootView() }
            .defaultSize(width: 900, height: 600)
            .windowResizability(.contentSize)
        MenuBarExtra { MenuView() } label: { Image(systemName: "keyboard") }
            .menuBarExtraStyle(.menu)
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        Engine.shared.start()
        NSApp.activate(ignoringOtherApps: true)
    }
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }
    func applicationWillTerminate(_ notification: Notification) { Engine.shared.shutdown() }
    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        Engine.shared.shutdown()
        return .terminateNow
    }
}

// MARK: - 通用样式
// 遵循 Apple《采用 Liquid Glass》：系统标准组件（NavigationSplitView / toolbar / 控件）自动采用材质，
// 不为导航与控件叠加自定义玻璃背景；仅内容分组用系统背景色，避免过度使用玻璃效果。
struct Card<Content: View>: View {
    let title: String
    @ViewBuilder let content: () -> Content
    init(_ title: String, @ViewBuilder content: @escaping () -> Content) { self.title = title; self.content = content }
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(title).font(.headline)
            content()
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.background, in: .rect(cornerRadius: 14))
    }
}

// MARK: - 根视图：左侧设备栏 + 右侧详情
struct RootView: View {
    @ObservedObject var e = Engine.shared
    var body: some View {
        NavigationSplitView {
            Sidebar(e: e).navigationSplitViewColumnWidth(min: 240, ideal: 260, max: 300)
        } detail: {
            DetailView(e: e)
        }
        .frame(minWidth: 760, minHeight: 520)
        .onAppear { NSApp.activate(ignoringOtherApps: true) }
    }
}

struct Sidebar: View {
    @ObservedObject var e: Engine
    var body: some View {
        List {
            Section("设备") {
                ForEach(e.devices) { d in DeviceCard(e: e, d: d).listRowSeparator(.hidden).listRowBackground(Color.clear) }
                if e.devices.isEmpty { DeviceCard(e: e, d: nil).listRowSeparator(.hidden).listRowBackground(Color.clear) }
            }
        }
        .listStyle(.sidebar)
        .safeAreaInset(edge: .bottom) {
            HStack(spacing: 6) {
                Image(systemName: e.perm.ok ? "checkmark.shield" : "exclamationmark.shield").foregroundStyle(e.perm.ok ? .green : .orange)
                Text(e.perm.ok ? "权限已就绪" : "需要权限").font(.caption).foregroundStyle(.secondary)
                Spacer()
                Button("重新检查") { e.restart() }.controlSize(.small)
            }
            .padding(12)
        }
    }
}

/// TKL-87 键盘的产品示意图（SwiftUI 绘制，模拟实体键盘的键位布局）
struct KeyboardIllustration: View {
    var body: some View {
        VStack(spacing: 3) {
            // 功能键行：Esc + F1~F12
            keyRow([1] + Array(repeating: 1, count: 12) + [1], unit: 6)
            Spacer().frame(height: 3)
            // 主键盘区：数字行 + QWERTY 三行 + 修饰键行
            keyRow(Array(repeating: 1, count: 14), unit: 7)
            keyRow([1.5] + Array(repeating: 1, count: 12) + [1.5], unit: 7)
            keyRow([1.75] + Array(repeating: 1, count: 11) + [2.25], unit: 7)
            keyRow([2.25] + Array(repeating: 1, count: 10) + [2.75], unit: 7)
            keyRow([1.25, 1.25, 1.25, 6.25, 1.25, 1.25, 1.25, 1.25], unit: 7)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
    }

    /// 一行键帽：widths 是每个键的相对宽度（1 = 标准键）
    private func keyRow(_ widths: [Double], unit: CGFloat) -> some View {
        HStack(spacing: 2) {
            ForEach(Array(widths.enumerated()), id: \.offset) { _, w in
                RoundedRectangle(cornerRadius: 1.5)
                    .fill(Color.secondary.opacity(0.45))
                    .frame(width: unit * CGFloat(w), height: unit)
            }
        }
    }
}

/// Logi 风格的设备卡片：产品图 + 名称 + 连接状态 / 电量
struct DeviceCard: View {
    @ObservedObject var e: Engine
    let d: KBDevice?
    var selected: Bool { d != nil && e.targetID == d!.id }
    var body: some View {
        VStack(spacing: 8) {
            ZStack {
                RoundedRectangle(cornerRadius: 14).fill(.quaternary.opacity(0.5))
                KeyboardIllustration().foregroundStyle(.secondary).padding(.vertical, 20)
            }
            Text(d?.name ?? "Xiaomi 键盘").font(.headline).lineLimit(1)
            HStack(spacing: 5) {
                Circle().fill(d != nil ? .green : .gray).frame(width: 7, height: 7)
                Text(d != nil ? "已连接" : "未连接").font(.caption).foregroundStyle(.secondary)
                Spacer()
                if let b = d?.battery { Image(systemName: "battery.\((b / 25) * 25)").font(.caption); Text("\(b)%").font(.caption).monospacedDigit() }
            }
        }
        .padding(12)
        .background(selected ? Color.accentColor.opacity(0.14) : .clear, in: .rect(cornerRadius: 16))
        .contentShape(.rect(cornerRadius: 16))
        .onTapGesture { if let d { e.select(d) } }
    }
}

struct DetailView: View {
    @ObservedObject var e: Engine
    @State private var tab = 0
    var body: some View {
        VStack(spacing: 0) {
            if !e.perm.ok { PermBanner(e: e) }
            if !e.connected { OfflineBanner(e: e) }
            Group { if tab == 0 { KeysTab(e: e) } else { GeneralTab(e: e) } }
                .transition(.opacity)
        }
        .animation(.easeInOut(duration: 0.18), value: tab)
        .navigationTitle(e.deviceName)
        .toolbar {
            ToolbarItem(placement: .principal) {
                Picker("", selection: $tab) { Text("按键").tag(0); Text("常规").tag(1) }.pickerStyle(.segmented).frame(width: 200)
            }
            ToolbarItem(placement: .primaryAction) { if tab == 0 { Button("恢复默认") { e.reset() } } }
        }
    }
}

struct PermBanner: View {
    @ObservedObject var e: Engine
    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange)
            Text("系统级映射（F1/F2 亮度、禁用键、媒体键）已生效。组合快捷键（如 ⌘⇧3 截屏）需要授权「辅助功能／输入监控」。").font(.callout)
            Spacer()
            Menu("打开系统设置") {
                Button("输入监控") { Access.open("Privacy_ListenEvent") }
                Button("辅助功能") { Access.open("Privacy_Accessibility") }
                Button("系统与 App 保护覆盖（macOS 27.3+）") { Access.open("Privacy_SystemAppProtectionOverride") }
            }.fixedSize()
            Button("重新检查") { e.restart() }
        }
        .controlSize(.small).padding(12).background(.orange.opacity(0.12))
    }
}

struct OfflineBanner: View {
    @ObservedObject var e: Engine
    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: "keyboard.badge.ellipsis").foregroundStyle(.secondary)
            Text("未检测到键盘。连接后点按「重新检测」，若仍未出现，请在左侧手动选择。").font(.callout)
            Spacer()
            Button("重新检测") { e.refresh() }
        }
        .controlSize(.small).padding(12).background(.quaternary.opacity(0.5))
    }
}

// MARK: - 按键页
struct KeysTab: View {
    @ObservedObject var e: Engine
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                Card("截屏键") { row(e.slots.prefix(3)) }
                Card("编辑键区") { VStack(spacing: 10) { row(e.slots.dropFirst(3).prefix(3)); row(e.slots.dropFirst(6)) } }
                Card("功能键") {
                    Toggle(isOn: Binding(get: { e.fnLock == .locked }, set: { e.fnLock = $0 ? .locked : .unlocked })) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Fn Lock（锁定 F1 / F2 为功能键）")
                            Text(e.fnLock == .locked
                                 ? "已锁定：F1 / F2 为标准功能键，不再调节亮度"
                                 : "未锁定：F1 提高亮度，F2 降低亮度").font(.caption).foregroundStyle(.secondary)
                        }
                    }.toggleStyle(.switch)
                }
                Card("修饰键") {
                    Toggle(isOn: $e.swapCmdOpt) {
                        VStack(alignment: .leading, spacing: 2) { Text("互换 ⌘ 与 ⌥"); Text("让 Windows 键与 Alt 键互换，符合 Mac 键位习惯").font(.caption).foregroundStyle(.secondary) }
                    }.toggleStyle(.switch)
                }
                // 状态反馈与冲突检测
                Card("状态") {
                    Label(e.systemMappingActive ? "按键映射已生效（系统级）" : "按键映射未生效", systemImage: e.systemMappingActive ? "checkmark.circle.fill" : "xmark.circle.fill")
                        .foregroundStyle(e.systemMappingActive ? .green : .orange).font(.callout)
                    ForEach(e.mappingConflicts, id: \.self) { issue in
                        Label(issue, systemImage: "exclamationmark.triangle").font(.caption).foregroundStyle(.orange)
                    }
                }
                Label("按住 Shift 等修饰键再按这些键时，修饰键会一并生效，例如 ⇧ + Home 选到行首。", systemImage: "info.circle")
                    .font(.callout).foregroundStyle(.secondary)
            }
            .padding(24).frame(maxWidth: 640)
        }
        .frame(maxWidth: .infinity, alignment: .top)
    }
    func row<S: Sequence>(_ s: S) -> some View where S.Element == Slot {
        HStack(spacing: 10) { ForEach(Array(s)) { Keycap(e: e, slot: $0) } }
    }
}

/// 键帽：左上角键名，中间显示当前功能
struct Keycap: View {
    @ObservedObject var e: Engine
    let slot: Slot
    @State var show = false
    @State var hover = false
    var body: some View {
        Button { show = true } label: {
            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Text(slot.id).font(.system(size: 11, weight: .bold)).foregroundStyle(.secondary)
                    Spacer()
                    Image(systemName: "pencil").font(.system(size: 9, weight: .bold)).foregroundStyle(.tertiary).opacity(hover ? 1 : 0)
                }
                Spacer(minLength: 2)
                Text(slot.action.title).font(.system(size: 13, weight: .medium)).lineLimit(1).minimumScaleFactor(0.6)
                Text(slot.action.symbol).font(.system(size: 11)).foregroundStyle(.secondary).lineLimit(1).minimumScaleFactor(0.6)
            }
            .padding(10)
            .frame(maxWidth: .infinity, minHeight: 96, alignment: .topLeading)
            .background(.background.opacity(hover ? 0.8 : 1), in: .rect(cornerRadius: 12))
            .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(.quaternary, lineWidth: 0.5))
        }
        .buttonStyle(.plain).onHover { hover = $0 }
        .popover(isPresented: $show, arrowEdge: .bottom) { KeyEditor(e: e, slot: slot) }
    }
}

struct KeyEditor: View {
    @ObservedObject var e: Engine
    let slot: Slot
    @Environment(\.dismiss) private var dismiss
    var cur: Slot { e.slots.first { $0.id == slot.id } ?? slot }
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack { Text("\(cur.id) 键").font(.headline); Spacer(); Text(cur.action.title).font(.caption).foregroundStyle(.secondary) }
            Divider().padding(.vertical, 10)
            ScrollView {
                VStack(alignment: .leading, spacing: 2) {
                    ForEach(Presets.basic) { row($0) }
                    section("快捷键", Presets.shortcuts)
                    section("媒体控制", Presets.media)
                    HStack(spacing: 8) {
                        Text("自定义").font(.caption).foregroundStyle(.secondary)
                        KeyRecorder { e.set($0, for: cur) }.frame(width: 160, height: 28)
                    }.padding(.top, 10)
                }
            }
            .frame(width: 270, height: 320)
            Divider().padding(.vertical, 10)
            HStack {
                Button(e.captureKey == cur.id ? "请按下键盘上的 \(cur.id) 键…" : "重新识别按键") { e.startCapture(cur.id) }.controlSize(.small)
                Spacer()
                Button("完成") { dismiss() }.controlSize(.small).keyboardShortcut(.defaultAction)
            }
        }
        .padding(16)
    }
    func section(_ t: String, _ p: [Preset]) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(t).font(.caption).foregroundStyle(.secondary).padding(.top, 8).padding(.bottom, 4)
            ForEach(p) { row($0) }
        }
    }
    func row(_ p: Preset) -> some View {
        let on = cur.action == p.action
        return Button { e.set(p.action, for: cur) } label: {
            HStack { Text(p.name).font(.callout); Spacer(); if on { Image(systemName: "checkmark").font(.callout.weight(.semibold)) } }
                .contentShape(.rect)
        }
        .buttonStyle(.plain).padding(.vertical, 5).padding(.horizontal, 6)
        .background(on ? Color.accentColor.opacity(0.12) : .clear, in: .rect(cornerRadius: 6))
    }
}

/// 录制自定义组合键
struct KeyRecorder: NSViewRepresentable {
    let onKey: (Action) -> Void
    func makeNSView(context: Context) -> RecView { RecView(onKey: onKey) }
    func updateNSView(_ v: RecView, context: Context) {}
}

final class RecView: NSView {
    let label = NSTextField(labelWithString: "点击后按下组合键")
    var onKey: ((Action) -> Void)?
    init(onKey: @escaping (Action) -> Void) {
        self.onKey = onKey
        super.init(frame: .zero)
        wantsLayer = true
        layer?.borderWidth = 1; layer?.cornerRadius = 6; layer?.borderColor = NSColor.separatorColor.cgColor
        label.font = .systemFont(ofSize: 11); label.textColor = .secondaryLabelColor; label.sizeToFit()
        addSubview(label)
    }
    required init?(coder: NSCoder) { fatalError() }
    override var acceptsFirstResponder: Bool { true }
    override func layout() { super.layout(); label.frame.origin = CGPoint(x: 8, y: (bounds.height - label.frame.height) / 2) }
    override func mouseDown(with event: NSEvent) { window?.makeFirstResponder(self); label.stringValue = "按下组合键…"; label.textColor = .labelColor; needsLayout = true }
    override func keyDown(with event: NSEvent) {
        guard event.keyCode != 53 else { window?.makeFirstResponder(nil); return }
        let a = Action.shortcut(mods: UInt64(event.modifierFlags.rawValue) & Flags.all, key: Int(event.keyCode))
        label.stringValue = a.symbol; label.textColor = .controlAccentColor; needsLayout = true
        onKey?(a)
    }
}

// MARK: - 常规页
struct GeneralTab: View {
    @ObservedObject var e: Engine
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                Card("启动") { Toggle("登录时自动启动", isOn: $e.launchAtLogin) }
                Card("权限") {
                    permRow("辅助功能 / 系统与 App 保护覆盖", "拦截并重新发送按键", e.perm.post, "Privacy_Accessibility")
                    Divider()
                    permRow("输入监控", "监听键盘输入", e.perm.listen, "Privacy_ListenEvent")
                }
                Card("关于") {
                    LabeledContent("版本", value: "1.0")
                    LabeledContent("设备", value: e.connected ? "\(e.deviceName) · \(e.transport)" : "未连接")
                    LabeledContent("电量", value: e.battery.map { "\($0)%" } ?? "—")
                }
            }
            .padding(24).frame(maxWidth: 640)
        }
        .frame(maxWidth: .infinity, alignment: .top)
    }
    func permRow(_ t: String, _ s: String, _ ok: Bool, _ pane: String) -> some View {
        HStack {
            Image(systemName: ok ? "checkmark.circle.fill" : "xmark.circle.fill").foregroundStyle(ok ? .green : .orange)
            VStack(alignment: .leading, spacing: 1) { Text(t); Text(s).font(.caption).foregroundStyle(.secondary) }
            Spacer()
            Text(ok ? "已允许" : "未允许").font(.callout).foregroundStyle(.secondary)
            Button("设置") { Access.open(pane) }.controlSize(.small)
        }
    }
}

// MARK: - 菜单栏
struct MenuView: View {
    @ObservedObject var e = Engine.shared
    @Environment(\.openWindow) private var open
    var body: some View {
        Text(e.connected ? "\(e.deviceName) · 已连接" : "未检测到键盘")
        if let b = e.battery { Text("电量 \(b)%") }
        Divider()
        Button("设置…") { open(id: "main"); NSApp.activate(ignoringOtherApps: true) }.keyboardShortcut(",")
        Toggle("登录时启动", isOn: $e.launchAtLogin)
        Divider()
        Button("退出 Xiaomi 键盘") { NSApp.terminate(nil) }.keyboardShortcut("q")
    }
}
