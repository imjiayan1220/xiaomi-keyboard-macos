import Foundation
import IOKit.hid
import IOKit.hidsystem

/// 系统级按键重映射（Apple TN2450 / IOHIDServiceClient.UserKeyMapping）。
///
/// 这是真正的"驱动级"能力：
/// - 在 HID 事件系统层生效，无需辅助功能 / 输入监控权限
/// - 全局生效、对所有 App 一致，等价 Logi Options+ 的按键映射
/// - 可逐设备设置（按 VendorID/ProductID），只影响目标键盘，不碰内置键盘
/// - 不受 macOS 27.3 beta 的 CGEventTap PostEvent bug 影响
///
/// 编码格式（经 hidutil 实测验证）：
/// - keyboard page: 0x700000000 | usage，如 F1=0x70000003A
/// - 屏幕亮度+: 0xFF00000009，亮度-: 0xFF00000008（Apple vendor-defined usage）
/// - 禁用键: dst = 0
final class SystemRemapper {
    static let shared = SystemRemapper()

    // MARK: Usage 编码
    /// keyboard page usage 编码（TN2450）
    static func keyboard(_ usage: Int) -> Int { 0x700000000 | usage }
    /// 屏幕亮度（Apple vendor usage 0xFF page）
    static let brightnessUp = 0xFF00000009
    static let brightnessDown = 0xFF00000008
    /// 禁用按键
    static let disableUsage = 0

    private let client = IOHIDEventSystemClientCreateSimpleClient(kCFAllocatorDefault)
    /// 目标设备 VID/PID（nil 表示对所有键盘生效）
    private var targetVID: Int?
    private var targetPID: Int?

    /// 安装退出信号处理器：app 被 kill / 崩溃时也要清除系统映射，避免键盘映射残留
    func installSignalHandler() {
        // SIGTERM/SIGINT 时同步清除映射，再按默认语义退出进程。
        // signal handler 里调用 exit 是安全的；映射先清除，避免残留影响键盘。
        let handler: @convention(c) (Int32) -> Void = { sig in
            SystemRemapper.shared.emergencyClear()
            exit(sig)
        }
        signal(SIGTERM, handler)
        signal(SIGINT, handler)
    }
    /// 紧急清除（signal handler 中调用）
    func emergencyClear() {
        guard let vid = targetVID, let pid = targetPID else { return }
        guard let arr = IOHIDEventSystemClientCopyServices(client) else { return }
        for s in (arr as! [IOHIDServiceClient]) {
            guard IOHIDServiceClientConformsTo(s, 0x01, 0x06) != 0 else { continue }
            guard let v = IOHIDServiceClientCopyProperty(s, kIOHIDVendorIDKey as CFString) as? Int,
                  let p = IOHIDServiceClientCopyProperty(s, kIOHIDProductIDKey as CFString) as? Int,
                  v == vid, p == pid else { continue }
            _ = IOHIDServiceClientSetProperty(s, kIOHIDUserKeyUsageMapKey as CFString, [] as CFTypeRef)
        }
    }

    /// 设置目标设备（只对该设备映射）。传 nil 取消设备过滤。
    func setTarget(vid: Int?, pid: Int?) { targetVID = vid; targetPID = pid }

    /// 找到匹配目标的服务列表
    private func matchingServices() -> [IOHIDServiceClient] {
        guard let arr = IOHIDEventSystemClientCopyServices(client) else { return [] }
        let services = arr as! [IOHIDServiceClient]
        guard let vid = targetVID, let pid = targetPID else { return services }
        return services.filter { s in
            // 从服务读取 VID/PID：尝试 PrimaryUsagePage/Usage 判断是键盘服务
            guard IOHIDServiceClientConformsTo(s, 0x01, 0x06) != 0 else { return false }
            guard let v = IOHIDServiceClientCopyProperty(s, kIOHIDVendorIDKey as CFString) as? Int,
                  let p = IOHIDServiceClientCopyProperty(s, kIOHIDProductIDKey as CFString) as? Int else { return false }
            return v == vid && p == pid
        }
    }

    /// 当前已应用的映射
    private(set) var current: [[String: Any]] = []

    /// 应用映射到目标设备（或全部键盘）。
    /// - Parameter list: 每项含 HIDKeyboardModifierMappingSrc/Dst
    /// - Returns: 至少有一个服务成功写入
    @discardableResult
    func apply(_ list: [[String: Any]]) -> Bool {
        var anyOK = false
        let services = matchingServices()
        for s in services {
            if IOHIDServiceClientSetProperty(s, kIOHIDUserKeyUsageMapKey as CFString, list as CFTypeRef) { anyOK = true }
        }
        if anyOK { current = list }
        return anyOK
    }

    /// 清除映射（应用退出 / 恢复默认时调用）
    @discardableResult
    func clear() -> Bool {
        var anyOK = false
        for s in matchingServices() {
            if IOHIDServiceClientSetProperty(s, kIOHIDUserKeyUsageMapKey as CFString, [] as CFTypeRef) { anyOK = true }
        }
        current = []
        return anyOK
    }

    /// 读取当前映射（状态显示 / 冲突检测）
    func readCurrent() -> [[String: Any]] {
        guard let s = matchingServices().first,
              let arr = IOHIDServiceClientCopyProperty(s, kIOHIDUserKeyUsageMapKey as CFString) as? [[String: Any]] else { return [] }
        return arr
    }

    /// 冲突检测：同一目标被多个源占用
    static func conflicts(in list: [[String: Any]]) -> [String] {
        var issues: [String] = []
        var targets: [Int: Int] = [:]
        for item in list {
            guard let s = item[kIOHIDKeyboardModifierMappingSrcKey] as? Int,
                  let d = item[kIOHIDKeyboardModifierMappingDstKey] as? Int, d != 0 else { continue }
            if let prev = targets[d] {
                issues.append("目标冲突：\(usageName(prev)) 与 \(usageName(s)) 都映射到 \(usageName(d))")
            } else { targets[d] = s }
        }
        return issues
    }

    static func usageName(_ u: Int) -> String {
        if u == brightnessUp { return "亮度+" }
        if u == brightnessDown { return "亮度−" }
        if u == disableUsage { return "禁用" }
        let id = u & 0xFFFF
        if u & 0x700000000 == 0x700000000 {
            let names: [Int: String] = [
                0x3A: "F1", 0x3B: "F2", 0x46: "PrtSc", 0x47: "ScrLk", 0x48: "Pause",
                0x49: "Ins", 0x4A: "Home", 0x4B: "PgUp", 0x4C: "Del", 0x4D: "End", 0x4E: "PgDn",
            ]
            return names[id] ?? "键0x\(String(id, radix: 16))"
        }
        return "usage 0x\(String(u, radix: 16))"
    }
}

/// 虚拟键码 -> HID usage（keyboard page）转换，仅列本程序涉及的键
enum KeyCodeMapping {
    static func hidUsage(forVirtualKey vk: Int) -> Int? {
        let map: [Int: Int] = [
            0x69: 0x46, 0x6B: 0x47, 0x71: 0x48, 0x72: 0x49, 0x73: 0x4A, // PrtSc ScrLk Pause Ins Home
            0x74: 0x4B, 0x75: 0x4C, 0x77: 0x4D, 0x79: 0x4E,               // PgUp Del End PgDn
            0x7A: 0x3A, 0x78: 0x3B,                                         // F1 F2
        ]
        return map[vk]
    }
}

/// 动作到单 HID usage 的转换（系统级媒体键映射）
enum SystemUsage {
    /// consumer page (0x0C) usage 编码：0x0C000000 | usage
    static func consumer(_ usage: Int) -> Int { 0x0C000000 | usage }
    static func media(_ nx: Int) -> Int? {
        // 音量/播放/静音用 USB HID Consumer Control page (0x0C) 标准 usage
        let map: [Int: Int] = [
            0: 0xE9,   // SOUND_UP -> 音量+
            1: 0xEA,   // SOUND_DOWN -> 音量-
            7: 0xE2,   // MUTE -> 静音
            16: 0xCD,  // PLAY -> 播放/暂停
            17: 0xB5,  // NEXT -> 下一首
            18: 0xB6,  // PREVIOUS -> 上一首
        ]
        if let u = map[nx] { return consumer(u) }
        // 亮度用 Apple vendor-defined usage（实测有效，consumer 0x70/0x71 在本机无效）
        if nx == 2 { return SystemRemapper.brightnessUp }
        if nx == 3 { return SystemRemapper.brightnessDown }
        return nil
    }
}
