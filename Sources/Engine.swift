import AppKit
import ApplicationServices
import Carbon.HIToolbox
import IOKit.hid
import ServiceManagement

// MARK: - 设备模型（读注册表属性 / 报告描述符，无需任何授权）
final class KBDevice: Identifiable, Equatable {
    let id: String, name: String, transport: String, dev: IOHIDDevice
    let letters: Int, hasLED: Bool

    init(_ d: IOHIDDevice) {
        dev = d
        name = (Self.prop(d, kIOHIDProductKey) as String?)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? "键盘"
        transport = Self.prop(d, kIOHIDTransportKey) ?? ""
        let vid: Int = Self.prop(d, kIOHIDVendorIDKey) ?? 0
        let pid: Int = Self.prop(d, kIOHIDProductIDKey) ?? 0
        // 加入指针低位，让同型号多个键盘拥有唯一且稳定的 id（ForEach 需要）
        let suffix = String(UInt(bitPattern: Unmanaged.passUnretained(d).toOpaque()) & 0xFFFF, radix: 16)
        id = "\(vid):\(pid):\(name):\(suffix)"
        (letters, hasLED) = Self.parse(Self.prop(d, "ReportDescriptor") ?? Data())
    }
    static func == (a: KBDevice, b: KBDevice) -> Bool { a.id == b.id }
    /// 底层 CF 对象指针——同型号多个键盘 id 相同，必须靠指针区分设备身份
    var ptr: UnsafeMutableRawPointer { Unmanaged.passUnretained(dev).toOpaque() }
    var isXiaomi: Bool { let n = name.lowercased(); return n.contains("xiaomi") || n.contains("tkl") }
    var isBuiltIn: Bool { name.contains("Internal") || id.hasPrefix("0:0:") }
    var isKeyboardLike: Bool { letters >= 26 }
    var isRealKeyboard: Bool { letters >= 26 && hasLED }
    var battery: Int? {
        if let v: Int = Self.prop(dev, "BatteryPercent") { return v }
        if let v: Int = Self.prop(dev, "BatteryStrength") { return v * 100 / 255 }
        return nil
    }
    static func prop<T>(_ d: IOHIDDevice, _ k: String) -> T? { IOHIDDeviceGetProperty(d, k as CFString) as? T }

    /// 解析 HID 报告描述符：键盘页字母键数 + LED 输出，用于识别真键盘、排除键鼠复合设备
    private static func parse(_ d: Data) -> (Int, Bool) {
        let bytes = [UInt8](d)
        var page = 0, umin = 0, umax = 0, i = 0, letters = 0, led = false
        var usages = Set<Int>()
        while i < bytes.count {
            let b = Int(bytes[i]); i += 1
            if b == 0xFE { i += Int(bytes[i]) + 1; continue }                 // long item
            let size = [0, 1, 2, 4][b & 3], type = (b >> 2) & 3, tag = (b >> 4) & 0xF
            var v = 0
            for k in 0..<size { v |= Int(bytes[i + k]) << (8 * k) }
            i += size
            if type == 1, tag == 0 { page = v }                              // Global: Usage Page
            else if type == 2 {                                              // Local: Usage / Min / Max
                if tag == 0, page == 7 { usages.insert(v) }
                if tag == 1 { umin = v }
                if tag == 2 { umax = v }
            } else if type == 0, tag == 8 {                                  // Main: Input
                if page == 7 {
                    letters += usages.filter { (0x04...0x1E).contains($0) }.count
                    if umax >= umin, umax >= 0x04, umin <= 0x1E { letters += min(umax, 0x1E) - max(umin, 0x04) + 1 }
                }
                usages.removeAll(); umin = 0; umax = 0
            } else if type == 0, tag == 9 {                                  // Main: Output
                if page == 8 { led = true }
                usages.removeAll(); umin = 0; umax = 0
            }
        }
        return (letters, led)
    }
}

// MARK: - 设备枚举（IOHIDManager，无需授权）
final class HID {
    private var mgr: IOHIDManager?
    private let lock = NSLock()
    private var list: [KBDevice] = []
    var onChange: (() -> Void)?
    var devices: [KBDevice] { lock.lock(); defer { lock.unlock() }; return list }

    func start() {
        let m = IOHIDManagerCreate(kCFAllocatorDefault, 0)
        mgr = m
        let match: [String: Any] = ["DeviceUsagePage": 1, "DeviceUsage": 6]   // 仅键盘类接口
        IOHIDManagerSetDeviceMatching(m, match as CFDictionary)
        let ctx = Unmanaged.passUnretained(self).toOpaque()
        IOHIDManagerRegisterDeviceMatchingCallback(m, { c, _, _, d in
            let h = Unmanaged<HID>.fromOpaque(c!).takeUnretainedValue()
            let dev = KBDevice(d)
            let ptr = Unmanaged.passUnretained(d).toOpaque()
            h.lock.lock(); h.list.removeAll { $0.ptr == ptr }; h.list.append(dev); h.lock.unlock(); h.changed()
        }, ctx)
        IOHIDManagerRegisterDeviceRemovalCallback(m, { c, _, _, d in
            let h = Unmanaged<HID>.fromOpaque(c!).takeUnretainedValue()
            let ptr = Unmanaged.passUnretained(d).toOpaque()
            h.lock.lock(); h.list.removeAll { $0.ptr == ptr }; h.lock.unlock(); h.changed()
        }, ctx)
        Thread.detachNewThread {
            let rl = CFRunLoopGetCurrent()!
            IOHIDManagerScheduleWithRunLoop(m, rl, CFRunLoopMode.defaultMode.rawValue)
            IOHIDManagerOpen(m, 0)
            CFRunLoopRun()
        }
    }
    private func changed() { onChange?() }
    func reopen() { guard let m = mgr else { return }; IOHIDManagerClose(m, 0); IOHIDManagerOpen(m, 0) }
}

// MARK: - 权限
enum Access {
    /// 请求辅助功能权限。用 AXIsProcessTrustedWithOptions 触发系统弹窗（27.3 上 CGRequest* 不弹窗）
    static func request() {
        let opts: [String: Any] = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true]
        _ = AXIsProcessTrustedWithOptions(opts as CFDictionary)
        if !CGPreflightListenEventAccess() { CGRequestListenEventAccess() }
    }
    /// 27.3 起系统设置深链改用新的扩展路径；旧路径在 beta 上无效
    static func open(_ pane: String) {
        let urls = [
            "x-apple.systempreferences:com.apple.settings.PrivacySecurity.extension?\(pane)",
            "x-apple.systempreferences:com.apple.preference.security?\(pane)",
        ]
        for s in urls { if let u = URL(string: s) { NSWorkspace.shared.open(u); break } }
    }
}

// MARK: - 引擎
final class Engine: ObservableObject {
    static let shared = Engine()
    struct PermState: Equatable { var post = false, listen = false; var ok: Bool { post && listen } }

    let hid = HID()
    private let src = CGEventSource(stateID: .hidSystemState)!
    private let tapLock = NSLock()
    private var tap: CFMachPort?
    private var arming = false
    private var swallowUp: Set<Int> = []
    private var loading = false
    var capture: ((Int) -> Void)?

    @Published var slots: [Slot] = Slot.defaults { didSet { if !loading { if save() { applySystemMapping() } } } }
    @Published var swapCmdOpt = false { didSet { if !loading { save() } } }
    @Published var fnLock: FnLockMode = .unlocked { didSet { if !loading { if save() { applySystemMapping() } } } }
    @Published var launchAtLogin = false {
        didSet {
            guard !loading else { return }
            do { try launchAtLogin ? SMAppService.mainApp.register() : SMAppService.mainApp.unregister() } catch {}
        }
    }
    @Published var devices: [KBDevice] = []
    @Published var deviceName = "Xiaomi 键盘"
    @Published var transport = ""
    @Published var connected = false
    @Published var battery: Int? = nil
    @Published var captureKey: String?
    @Published var perm = PermState()
    /// 系统级映射是否生效（无需权限，驱动级）
    @Published var systemMappingActive = false
    @Published var mappingConflicts: [String] = []

    var targetID: String? {
        let saved = UserDefaults.standard.string(forKey: "target")
        // 兼容旧格式（无指针后缀）：用前缀匹配
        if let s = saved, let hit = devices.first(where: { $0.id == s || $0.id.hasPrefix(s + ":") }) { return hit.id }
        return devices.first { $0.isXiaomi }?.id
    }

    func start() {
        load()
        hid.onChange = { [weak self] in
            DispatchQueue.main.async {
                let old = self?.targetID
                self?.refresh()
                // 目标设备变化（插入/拔出）时重新应用系统映射
                if old != self?.targetID { self?.applySystemMapping() }
            }
        }
        hid.start()
        refresh()
        SystemRemapper.shared.installSignalHandler()   // 退出/kill 时清除系统映射
        applySystemMapping()   // 系统级映射：无需权限，F1/F2 亮度与禁用键立即生效
        Access.request()
        armTap()   // CGEventTap：处理组合快捷键，成功即权限就绪；失败自动轮询重试
        Timer.scheduledTimer(withTimeInterval: 60, repeats: true) { [weak self] _ in self?.refresh() }
    }

    /// 应用退出时清除系统映射，避免残留影响系统
    func shutdown() { SystemRemapper.shared.clear() }

    func restart() {
        hid.reopen()
        refresh()
        Access.request()
        if tap == nil { armTap() }
    }

    // MARK: 设置
    func set(_ a: Action, for slot: Slot) { if let i = slots.firstIndex(where: { $0.id == slot.id }) { slots[i].action = a } }
    func reset() { slots = Slot.defaults; swapCmdOpt = false; fnLock = .unlocked; applySystemMapping() }
    func startCapture(_ id: String) {
        captureKey = id
        capture = { [weak self] code in DispatchQueue.main.async { self?.finishCapture(id, code) } }
    }
    private func finishCapture(_ id: String, _ code: Int) {
        if let i = slots.firstIndex(where: { $0.id == id }) { slots[i].key = code; slots[i].keyModified = true }
        captureKey = nil; capture = nil
    }
    func select(_ d: KBDevice) {
        // 切换设备时先清除旧设备的系统映射，再给新设备应用，避免映射残留
        SystemRemapper.shared.clear()
        UserDefaults.standard.set(d.id, forKey: "target")
        refresh()
        applySystemMapping()
    }

    private func load() {
        loading = true
        let d = UserDefaults.standard
        // 键码表已按 SDK kVK_ 常量重建。旧版本保存的源键码可能不准，
        // 只沿用用户设定的动作（按 id 匹配），源键码一律用当前权威默认值。
        var restored = Slot.defaults
        if let x = d.data(forKey: "slots"), let saved = try? JSONDecoder().decode([Slot].self, from: x) {
            for s in saved {
                if let i = restored.firstIndex(where: { $0.id == s.id }) {
                    restored[i].action = s.action
                    if s.keyModified { restored[i].key = s.key; restored[i].keyModified = true }
                }
            }
        }
        slots = restored
        swapCmdOpt = d.bool(forKey: "swap")
        fnLock = FnLockMode(rawValue: d.string(forKey: "fnLock") ?? "")
            ?? FnLockMode.from(legacy: d.string(forKey: "brightnessMode")) ?? .unlocked
        launchAtLogin = SMAppService.mainApp.status == .enabled
        loading = false
    }
    @discardableResult
    private func save() -> Bool {
        let d = UserDefaults.standard
        d.set(try? JSONEncoder().encode(slots), forKey: "slots")
        d.set(swapCmdOpt, forKey: "swap")
        d.set(fnLock.rawValue, forKey: "fnLock")
        d.set(fnLock.legacyValue, forKey: "brightnessMode")   // 兼容旧版本读取
        return true
    }

    /// 把用户配置翻译为系统级 HID 映射（无需权限，设备级生效）。
    /// 可系统级实现：禁用键、媒体键、F1/F2 亮度；组合快捷键仍由 CGEventTap 处理。
    func applySystemMapping() {
        var list: [[String: Any]] = []
        func add(_ src: Int, _ dst: Int) {
            list.append([
                kIOHIDKeyboardModifierMappingSrcKey: NSNumber(value: src),
                kIOHIDKeyboardModifierMappingDstKey: NSNumber(value: dst),
            ])
        }

        // 只针对目标键盘（VID/PID）。优先从已保存的 target id 解析；
        // 否则从 HID 枚举里找 Xiaomi 键盘。找不到时跳过系统映射，绝不影响所有键盘。
        var vid: Int?, pid: Int?
        let saved = UserDefaults.standard.string(forKey: "target")
        let idToParse = saved ?? hid.devices.first { $0.isXiaomi }?.id
        if let s = idToParse {
            let comps = s.split(separator: ":", maxSplits: 2)
            if comps.count >= 2 { vid = Int(comps[0]); pid = Int(comps[1]) }
        }
        guard let v = vid, let p = pid else {
            // 没有明确目标：清除可能残留的映射，避免误伤其它键盘
            SystemRemapper.shared.clear()
            systemMappingActive = false
            return
        }
        SystemRemapper.shared.setTarget(vid: v, pid: p)
        // 启动时先清一次：SIGKILL / 崩溃时 signal handler 抓不到，可能残留上次映射。
        // 先清除再按当前配置应用，保证状态自愈、无残留。
        SystemRemapper.shared.clear()

        // 9 个 Windows 键：禁用 / 媒体键走系统映射；组合快捷键留给 CGEventTap
        for s in slots {
            guard let srcHID = KeyCodeMapping.hidUsage(forVirtualKey: s.key) else { continue }
            let src = SystemRemapper.keyboard(srcHID)
            switch s.action {
            case .disable:
                add(src, SystemRemapper.disableUsage)
            case .media(let nx):
                if let dst = SystemUsage.media(nx) { add(src, dst) }
            default:
                break
            }
        }

        // Fn Lock：解锁时 F1/F2 映射为亮度；锁定时不映射，F1/F2 恢复标准功能键
        if fnLock == .unlocked {
            add(SystemRemapper.keyboard(0x3A), SystemRemapper.brightnessUp)    // F1 -> 亮度+
            add(SystemRemapper.keyboard(0x3B), SystemRemapper.brightnessDown)  // F2 -> 亮度-
        }

        var conflicts = SystemRemapper.conflicts(in: list)
        // 检测组合快捷键重复分配（同一个快捷键被多个键映射）
        var seenShortcuts: [String: String] = [:]
        for s in slots {
            if case .shortcut = s.action {
                let key = "\(s.action.symbol)"   // 用显示符号作为冲突判据
                if let prev = seenShortcuts[key] {
                    conflicts.append("快捷键冲突：\(prev) 与 \(s.id) 都映射为 \(s.action.symbol)")
                } else { seenShortcuts[key] = s.id }
            }
        }
        mappingConflicts = conflicts
        systemMappingActive = SystemRemapper.shared.apply(list)
    }

    func refresh() {
        // 真键盘优先（有 LED 输出）。若某键盘无 LED，回退到字母键多（≥50）的键盘类设备；
        // 键鼠复合设备（如 M720 媒体键接口，字母键仅 27）始终排除。内置键盘不显示。
        let candidates = hid.devices.filter { $0.isKeyboardLike && !$0.isBuiltIn }
        let real = candidates.filter { $0.isRealKeyboard }
        devices = real.isEmpty ? candidates.filter { $0.letters >= 50 } : real
        let t = devices.first { $0.id == targetID }
        deviceName = t?.name ?? "Xiaomi 键盘"
        transport = t.map { $0.transport == "Bluetooth" ? "蓝牙" : ($0.transport == "USB" ? "有线 / 2.4G" : $0.transport) } ?? ""
        connected = t != nil
        battery = t?.battery
    }

    // MARK: - 事件拦截
    /// tap 能否创建就是权限的真实判据，不依赖 CGPreflight（它会误报）。
    /// 在单一持久线程上重试：成功即留在该线程跑 run loop，失败则定时重试，不重复创建线程。
    private func armTap() {
        tapLock.lock()
        guard tap == nil, !arming else { tapLock.unlock(); return }
        arming = true
        tapLock.unlock()
        let mask: CGEventMask = [CGEventType.keyDown, .keyUp, .flagsChanged].reduce(0) { $0 | (1 << $1.rawValue) }
        let ctx = Unmanaged.passUnretained(self).toOpaque()
        Thread.detachNewThread { [self] in
            let cb: CGEventTapCallBack = { _, type, event, ctx in
                let e = Unmanaged<Engine>.fromOpaque(ctx!).takeUnretainedValue()
                return e.handle(type, event)
            }
            var installed: CFMachPort?
            while installed == nil {
                installed = CGEvent.tapCreate(tap: .cgSessionEventTap, place: .headInsertEventTap, options: .defaultTap,
                                              eventsOfInterest: mask, callback: cb, userInfo: ctx)
                if installed == nil { Thread.sleep(forTimeInterval: 1.0) }   // 等用户授权，不新建线程
            }
            guard let t = installed else { return }
            tapLock.lock(); tap = t; arming = false; tapLock.unlock()
            DispatchQueue.main.async { [self] in
                perm = PermState(post: true, listen: true)
            }
            let rl = CFRunLoopGetCurrent()!
            CFRunLoopAddSource(rl, CFMachPortCreateRunLoopSource(kCFAllocatorDefault, t, 0), CFRunLoopMode.commonModes)
            CFRunLoopRun()
        }
    }

    fileprivate func handle(_ type: CGEventType, _ e: CGEvent) -> Unmanaged<CGEvent>? {
        let pass = Unmanaged.passUnretained(e)
        // tap 被安全输入 / 超时禁用时自动恢复
        if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput || type.rawValue == 0xFFFFFFFE {
            tapLock.lock(); let t = tap; tapLock.unlock()
            if let t { CGEvent.tapEnable(tap: t, enable: true) }
            return pass
        }
        guard type == .keyDown || type == .keyUp || type == .flagsChanged,
              e.getIntegerValueField(.eventSourceUserData) != kMagic else { return pass }

        let raw = Int(e.getIntegerValueField(.keyboardEventKeycode)), down = type == .keyDown
        let code = raw == 118 ? 115 : raw   // 少数键盘 Home 发 118，归一到标准键码

        // 录制键码
        if let cap = capture {
            if down { capture = nil; swallowUp.insert(code); cap(code) }
            else if type == .keyUp { swallowUp.remove(code) }
            return nil
        }
        if !down, type == .keyUp, swallowUp.remove(code) != nil { return nil }

        if type == .flagsChanged { return swap(e, code) }

        // 9 个键全局拦截（内置 Mac 键盘没有这些独立键，不会误伤）
        guard let s = slots.first(where: { $0.key == code }) else { return pass }
        switch s.action {
        case .passthrough: return pass
        case .disable: return nil
        case .shortcut(let mods, let key):
            if down {
                let effective = mods | (e.flags.rawValue & Flags.all)
                // 系统截屏热键（⌘⇧3/4/5）由 AppleSymbolicHotKeys 通道处理，合成事件常被忽略。
                // 直接调用系统自带 screencapture，保证 100% 生效。
                if !takeScreenshotIfNeeded(mods: effective, key: key) {
                    postShortcut(effective, key)
                }
            }
            return nil
        case .media(let nx):
            if down { postMedia(nx) }
            return nil
        }
    }

    /// 合成组合快捷键。系统快捷键服务器需要看到完整序列：修饰键 flagsChanged 按下 →
    /// 目标键 down/up → 修饰键抬起；且各段之间要有间隔，否则同一批次事件会被合并/误判。
    /// 异步执行，避免在事件 tap 回调里 sleep 阻塞整个键盘事件流。
    private func postShortcut(_ mods: UInt64, _ key: Int) {
        let f = CGEventFlags(rawValue: mods)
        // 需要合成的修饰键（mods 中置位的）。flag 仅用于表示按下/抬起状态
        let modifiers: [(UInt64, UInt16)] = [
            (Flags.ctl, UInt16(kVK_Control)), (Flags.opt, UInt16(kVK_Option)),
            (Flags.shift, UInt16(kVK_Shift)), (Flags.cmd, UInt16(kVK_Command)),
        ].filter { mods & $0.0 != 0 }

        DispatchQueue.global(qos: .userInteractive).async { [weak self] in
            guard let self = self else { return }
            // 1) 修饰键逐个按下：flags 必须渐进累积，每个 flagsChanged 只反映"此刻哪些键按下"。
            //    若每个事件都带完整 flags，系统会认为每个事件都在重按全部修饰键，状态错乱。
            var mask: UInt64 = 0
            for (bit, kc) in modifiers {
                mask |= bit
                self.postMod(kc, down: true, flags: CGEventFlags(rawValue: mask))
                usleep(10_000)
            }
            usleep(20_000)   // 让系统建立完整组合键状态
            // 2) 目标键 down → up，带完整 flags
            self.postKey(UInt16(key), down: true, flags: f)
            usleep(20_000)   // 保证按下被独立识别，不被合并/丢弃
            self.postKey(UInt16(key), down: false, flags: f)
            usleep(10_000)
            // 3) 修饰键逆序抬起：flags 渐进减少
            for (bit, kc) in modifiers.reversed() {
                mask &= ~bit
                self.postMod(kc, down: false, flags: CGEventFlags(rawValue: mask))
                usleep(10_000)
            }
        }
    }

    /// 截屏快捷键专用处理：直接调用系统 screencapture，绕开合成事件被系统热键服务器忽略的问题。
    /// - ⌘⇧3 → 全屏截图存桌面
    /// - ⌘⇧4 → 交互式区域截图（截图工具）
    /// - ⌘⇧5 → 截屏工具栏（支持录制）
    /// - Returns: 是否由本函数处理
    @discardableResult
    /// 截屏动作：截图到临时文件，再由本进程写入剪贴板。
    /// 不依赖 screencapture 的 -c（后台进程调用时常静默失败），改为显式读写更可靠。
    /// ⌘⇧3=全屏、⌘⇧4=区域、⌘⇧5=窗口（Pause 键对应窗口截图）。
    private func takeScreenshotIfNeeded(mods: UInt64, key: Int) -> Bool {
        guard mods & Flags.cmd != 0, mods & Flags.shift != 0 else { return false }
        let mode: [String]
        switch key {
        case Int(kVK_ANSI_3):  mode = ["-x"]   // 全屏静音
        case Int(kVK_ANSI_4):  mode = ["-i"]   // 区域选择
        case Int(kVK_ANSI_5):  mode = ["-w"]   // 窗口选择
        default:               return false
        }
        let tmp = NSTemporaryDirectory() + "xk-scap-\(UUID().uuidString).png"
        DispatchQueue.global(qos: .userInitiated).async {
            let p = Process()
            p.executableURL = URL(fileURLWithPath: "/usr/sbin/screencapture")
            p.arguments = mode + [tmp]
            let errPipe = Pipe(); p.standardError = errPipe
            do {
                try p.run()
                p.waitUntilExit()
                let err = String(data: errPipe.fileHandleForReading.readDataToEndOfFile(), encoding: .utf8) ?? ""
                guard p.terminationStatus == 0, let img = NSImage(contentsOfFile: tmp) else {
                    NSLog("XKSCAP fail exit=\(p.terminationStatus) err=\(err)")
                    return
                }
                let pb = NSPasteboard.general
                pb.clearContents()
                pb.writeObjects([img])
                try? FileManager.default.removeItem(atPath: tmp)
                NSLog("XKSCAP ok size=\(img.size)")
            } catch {
                NSLog("XKSCAP catch \(error)")
            }
        }
        return true
    }

    /// 发普通键事件（带 flags）
    private func postKey(_ key: UInt16, down: Bool, flags: CGEventFlags) {
        guard let e = CGEvent(keyboardEventSource: src, virtualKey: key, keyDown: down) else { return }
        e.flags = flags
        e.setIntegerValueField(.eventSourceUserData, value: kMagic)
        e.post(tap: CGEventTapLocation.cghidEventTap)
    }

    /// 发修饰键事件（flagsChanged 类型）
    private func postMod(_ key: UInt16, down: Bool, flags: CGEventFlags) {
        guard let e = CGEvent(keyboardEventSource: src, virtualKey: key, keyDown: down) else { return }
        e.type = CGEventType.flagsChanged
        e.flags = flags
        e.setIntegerValueField(.eventSourceUserData, value: kMagic)
        e.post(tap: CGEventTapLocation.cghidEventTap)
    }

    private func postMedia(_ key: Int) {
        for down in [true, false] {
            guard let e = NSEvent.otherEvent(with: .systemDefined, location: .zero, modifierFlags: .init(rawValue: 0xa00),
                                             timestamp: 0, windowNumber: 0, context: nil, subtype: 8,
                                             data1: (key << 16) | ((down ? 0xa : 0xb) << 8), data2: -1)?.cgEvent else { continue }
            e.setIntegerValueField(.eventSourceUserData, value: kMagic)
            e.post(tap: CGEventTapLocation.cghidEventTap)
        }
    }

    /// 互换 ⌘ / ⌥：拦截修饰键的 flagsChanged 事件，改发对应的另一个修饰键。
    /// 关键：keyDown 必须反映该修饰键真实的按下/抬起状态，否则松手后修饰键会一直"卡住"。
    private func swap(_ e: CGEvent, _ code: Int) -> Unmanaged<CGEvent>? {
        guard swapCmdOpt else { return Unmanaged.passUnretained(e) }
        // 左右配对：左⌘↔左⌥，右⌘↔右⌥
        let pairs: [Int: (to: Int, flag: CGEventFlags)] = [
            Int(kVK_Command): (Int(kVK_Option), .maskCommand),
            Int(kVK_Option): (Int(kVK_Command), .maskAlternate),
            Int(kVK_RightCommand): (Int(kVK_RightOption), .maskCommand),
            Int(kVK_RightOption): (Int(kVK_RightCommand), .maskAlternate),
        ]
        guard let p = pairs[code] else { return Unmanaged.passUnretained(e) }
        let isDown = e.flags.contains(p.flag)   // 该修饰键当前是否按下
        var f = e.flags
        f.remove([.maskCommand, .maskAlternate])
        if e.flags.contains(.maskCommand) { f.insert(.maskAlternate) }
        if e.flags.contains(.maskAlternate) { f.insert(.maskCommand) }
        guard let n = CGEvent(keyboardEventSource: src, virtualKey: UInt16(p.to), keyDown: isDown) else { return nil }
        n.type = CGEventType.flagsChanged
        n.flags = f
        n.setIntegerValueField(.eventSourceUserData, value: kMagic)
        n.post(tap: CGEventTapLocation.cghidEventTap)
        return nil
    }
}
