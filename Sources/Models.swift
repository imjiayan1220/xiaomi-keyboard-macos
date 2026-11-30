import Foundation
import ServiceManagement
import Carbon.HIToolbox
import IOKit.hidsystem

let kMagic: Int64 = 0x584D494B

enum Flags { static let cmd: UInt64 = 0x100000, opt: UInt64 = 0x80000, ctl: UInt64 = 0x40000, shift: UInt64 = 0x20000, all: UInt64 = 0xF00000 }

/// 键码统一用 Carbon.HIToolbox 的 kVK_ 常量，杜绝手写十进制出错
enum K {
    static let a = Int(kVK_ANSI_A), s = Int(kVK_ANSI_S), d = Int(kVK_ANSI_D), f = Int(kVK_ANSI_F)
    static let c = Int(kVK_ANSI_C), v = Int(kVK_ANSI_V), x = Int(kVK_ANSI_X), z = Int(kVK_ANSI_Z)
    static let q = Int(kVK_ANSI_Q), w = Int(kVK_ANSI_W), n = Int(kVK_ANSI_N)
    static let one = Int(kVK_ANSI_1), two = Int(kVK_ANSI_2), three = Int(kVK_ANSI_3), four = Int(kVK_ANSI_4), five = Int(kVK_ANSI_5)
    static let left = Int(kVK_LeftArrow), right = Int(kVK_RightArrow), up = Int(kVK_UpArrow), down = Int(kVK_DownArrow)
    static let home = Int(kVK_Home), end = Int(kVK_End), pgup = Int(kVK_PageUp), pgdn = Int(kVK_PageDown)
    static let space = Int(kVK_Space), del = Int(kVK_Delete), fwdDel = Int(kVK_ForwardDelete)
}

enum Action: Codable, Equatable {
    case passthrough, disable
    case shortcut(mods: UInt64, key: Int)   // mods = CGEventFlags
    case media(Int)                         // NX_KEYTYPE
}

struct Slot: Codable, Equatable, Identifiable {
    let id: String
    var key: Int        // 源按键的 macOS 虚拟键码
    var action: Action
    var keyModified = false   // 用户是否手动重录过键码（重录的键码要保留，不被默认迁移覆盖）
}

extension Slot {
    /// 9 个 Windows 键在 macOS 上的标准虚拟键码（SDK kVK_ 常量）
    static let defaults: [Slot] = [
        .init(id: "PrtSc", key: Int(kVK_F13), action: .shortcut(mods: Flags.cmd | Flags.shift, key: K.three)),  // 全屏截屏
        .init(id: "ScrLk", key: Int(kVK_F14), action: .shortcut(mods: Flags.cmd | Flags.shift, key: K.four)),   // 区域截屏
        .init(id: "Pause", key: Int(kVK_F15), action: .shortcut(mods: Flags.cmd | Flags.shift, key: K.five)),   // 截屏选项
        .init(id: "Ins",   key: Int(kVK_Help), action: .shortcut(mods: Flags.cmd, key: K.c)),                   // 复制
        .init(id: "Home",  key: Int(kVK_Home), action: .shortcut(mods: Flags.cmd, key: K.left)),                // 行首
        .init(id: "PgUp",  key: Int(kVK_PageUp), action: .passthrough),
        .init(id: "Del",   key: Int(kVK_ForwardDelete), action: .passthrough),
        .init(id: "End",   key: Int(kVK_End), action: .shortcut(mods: Flags.cmd, key: K.right)),                // 行尾
        .init(id: "PgDn",  key: Int(kVK_PageDown), action: .passthrough),
    ]
}

/// Fn Lock 状态（设备级，系统映射实现，无需权限）。
/// - unlocked（默认）：F1/F2 映射为屏幕亮度调节（常见的 Mac 习惯）
/// - locked：F1/F2 恢复为标准功能键 Original F1/F2（Windows 习惯）
/// 注意：这是"锁定 F 行为"的语义，不依赖 Fn 修饰键状态——小米键盘在 HID 层没有独立 Fn
/// usage，系统也没有公开的按设备 Fn Lock API，故采用此设备级映射开关实现等价效果。
enum FnLockMode: String, Codable, CaseIterable, Identifiable {
    case unlocked = "解锁（F1/F2 调亮度）"
    case locked = "锁定（F1/F2 功能键）"

    var id: String { rawValue }
    /// 兼容旧配置：旧 brightness=brightness -> unlocked；旧 off -> locked
    static func from(legacy: String?) -> FnLockMode? {
        guard let s = legacy else { return nil }
        switch s {
        case "brightness", "unlocked": return .unlocked
        case "off", "locked": return .locked
        default: return nil
        }
    }
    /// 写回旧键，保持与历史配置格式兼容
    var legacyValue: String { self == .unlocked ? "brightness" : "off" }
}

struct Preset: Identifiable, Equatable { let name: String; let action: Action; var id: String { name } }

enum Presets {
    static let basic: [Preset] = [.init(name: "保留原功能", action: .passthrough), .init(name: "不执行任何操作", action: .disable)]
    static let shortcuts: [Preset] = [
        ("截屏（全屏）", Flags.cmd | Flags.shift, K.three), ("截屏（区域）", Flags.cmd | Flags.shift, K.four), ("截屏（选项）", Flags.cmd | Flags.shift, K.five),
        ("行首", Flags.cmd, K.left), ("行尾", Flags.cmd, K.right), ("文首", Flags.cmd, K.up), ("文尾", Flags.cmd, K.down),
        ("向前删除", 0, K.fwdDel), ("删除（退格）", 0, K.del),
        ("复制", Flags.cmd, K.c), ("粘贴", Flags.cmd, K.v), ("剪切", Flags.cmd, K.x), ("撤销", Flags.cmd, K.z),
        ("全选", Flags.cmd, K.a), ("查找", Flags.cmd, K.f), ("保存", Flags.cmd, K.s), ("新建", Flags.cmd, K.n),
        ("Spotlight 搜索", Flags.cmd, Int(kVK_Space)), ("Mission Control", Flags.ctl, K.up), ("应用窗口", Flags.ctl, K.down),
        ("切换桌面", Flags.ctl, K.left), ("锁定屏幕", Flags.ctl | Flags.cmd, K.q), ("显示桌面", 0, Int(kVK_F11)),
    ].map { Preset(name: $0.0, action: .shortcut(mods: $0.1, key: $0.2)) }
    /// NX_KEYTYPE 常量来自 IOKit/hidsystem/ev_keymap.h（下一首=17，不是 19=FAST）
    static let media: [Preset] = [
        ("播放 / 暂停", Int(NX_KEYTYPE_PLAY)), ("上一首", Int(NX_KEYTYPE_PREVIOUS)), ("下一首", Int(NX_KEYTYPE_NEXT)),
        ("静音", Int(NX_KEYTYPE_MUTE)), ("音量 +", Int(NX_KEYTYPE_SOUND_UP)), ("音量 −", Int(NX_KEYTYPE_SOUND_DOWN)),
        ("亮度 +", Int(NX_KEYTYPE_BRIGHTNESS_UP)), ("亮度 −", Int(NX_KEYTYPE_BRIGHTNESS_DOWN)),
    ].map { Preset(name: $0.0, action: .media($0.1)) }
    static let all: [Preset] = basic + shortcuts + media
}

enum KeyName {
    static let of: [Int: String] = [
        Int(kVK_LeftArrow): "←", Int(kVK_RightArrow): "→", Int(kVK_DownArrow): "↓", Int(kVK_UpArrow): "↑",
        Int(kVK_ForwardDelete): "⌦", Int(kVK_Delete): "⌫", Int(kVK_Space): "空格", Int(kVK_Escape): "esc",
        Int(kVK_Tab): "⇥", Int(kVK_Return): "↩", Int(kVK_F11): "F11", Int(kVK_F12): "F12",
        Int(kVK_F13): "F13", Int(kVK_F14): "F14", Int(kVK_F15): "F15", Int(kVK_Help): "Help",
        Int(kVK_ANSI_A): "A", Int(kVK_ANSI_S): "S", Int(kVK_ANSI_D): "D", Int(kVK_ANSI_F): "F",
        Int(kVK_ANSI_H): "H", Int(kVK_ANSI_G): "G", Int(kVK_ANSI_Z): "Z", Int(kVK_ANSI_X): "X",
        Int(kVK_ANSI_C): "C", Int(kVK_ANSI_V): "V", Int(kVK_ANSI_B): "B", Int(kVK_ANSI_Q): "Q",
        Int(kVK_ANSI_W): "W", Int(kVK_ANSI_E): "E", Int(kVK_ANSI_R): "R", Int(kVK_ANSI_Y): "Y",
        Int(kVK_ANSI_T): "T", Int(kVK_ANSI_1): "1", Int(kVK_ANSI_2): "2", Int(kVK_ANSI_3): "3",
        Int(kVK_ANSI_4): "4", Int(kVK_ANSI_6): "6", Int(kVK_ANSI_5): "5", Int(kVK_ANSI_7): "7",
        Int(kVK_ANSI_8): "8", Int(kVK_ANSI_9): "9", Int(kVK_ANSI_0): "0", Int(kVK_ANSI_O): "O",
        Int(kVK_ANSI_U): "U", Int(kVK_ANSI_I): "I", Int(kVK_ANSI_P): "P", Int(kVK_ANSI_L): "L",
        Int(kVK_ANSI_J): "J", Int(kVK_ANSI_K): "K", Int(kVK_ANSI_N): "N", Int(kVK_ANSI_M): "M",
    ]
}

extension Action {
    var title: String { Presets.all.first { $0.action == self }?.name ?? symbol }
    var symbol: String {
        switch self {
        case .passthrough: return "原样"
        case .disable: return "无操作"
        case .media: return "媒体键"
        case .shortcut(let m, let k):
            var s = ""
            if m & Flags.ctl != 0 { s += "⌃" }; if m & Flags.opt != 0 { s += "⌥" }; if m & Flags.shift != 0 { s += "⇧" }; if m & Flags.cmd != 0 { s += "⌘" }
            return s + (KeyName.of[k] ?? "键\(k)")
        }
    }
}
