# Xiaomi 键盘管理器 for macOS

这是一款让小米键盘在 Mac 上更好用的小工具。它常驻菜单栏，把你键盘上那些 Mac 不认识的键（PrtSc、ScrLk、Pause、Ins、Home、PgUp、Del、End、PgDn）变成顺手的快捷键——截屏、行首行尾、复制、媒体控制，或者干脆禁用。

交互方式参考 Logi Options+：左边选设备，上面切标签页，点键帽改功能。界面用原生 SwiftUI 写成，在 macOS 26 及以上是 Liquid Glass 风格。

## 能用在我键盘上吗？

**小米 TKL-87 5.0** 是原生适配的，开箱即用。

其他键盘也大概率能用。程序靠 HID 的 VID/PID 认设备，只要你的键盘也发了那 9 个标准键码（PrtSc/ScrLk/Pause/Ins/Home/PgUp/Del/End/PgDn），在设备栏里选中它就能映射。键位不对时，用「重新识别按键」按一下实体键即可校准。

要注意的是：内置 Mac 键盘没有这些独立键，所以不会被误伤；其他品牌的键盘如果键码不同，可能需要手动识别一次。

## 它做了什么

按键改写分两条路，各管各的：

- **系统级映射**（主力，不需要任何权限）：直接调用 Apple 的 `IOHIDEventSystemClient.UserKeyMapping` 在 HID 层改写，全局生效、所有 App 一致，按 VID/PID 只对目标键盘起作用。F1/F2 亮度、禁用键、媒体键走这条路。这是"驱动级"能力的核心——不需要辅助功能授权，也不受 macOS 27.3 beta 那个 CGEventTap bug 影响。
- **事件拦截**（辅助，需要授权）：CGEventTap 负责组合快捷键，比如把 PrtSc 变成复制。需要「输入监控」和「辅助功能」权限。

截屏键走的是系统自带的 `screencapture`，按你习惯直接存到剪贴板：PrtSc 全屏、ScrLk 区域、Pause 窗口。

## 上手

```zsh
./build.sh          # 生成 build/Xiaomi 键盘.app 和 DMG
open "build/Xiaomi 键盘.app"
```

第一次用的时候：

1. 系统弹权限请求时，把「输入监控」和「辅助功能」都允许了（macOS 27.3+ 还要允许「系统与 App 保护覆盖」）。授权后自动生效，不用重启。
2. 连上键盘，左侧设备栏会自动选中。没出现就手动点一下。
3. 「按键」页点任一键帽，选要执行的功能。位置不对就用弹窗里的「重新识别按键」再按一次。
4. 「常规」页可以设置开机启动、看权限状态和电量。

## 默认键位

| 键 | 功能 | 键 | 功能 |
|---|---|---|---|
| PrtSc | 全屏截图 → 剪贴板 | Home | ⌘← 行首 |
| ScrLk | 区域截图 → 剪贴板 | End | ⌘→ 行尾 |
| Pause | 窗口截图 → 剪贴板 | Ins | ⌘C 复制 |
| PgUp / Del / PgDn | 保持原样 | ⌘ / ⌥ | 可互换 |

按住 Shift 再按这些键，修饰键会一起带过去（比如 ⇧+Home 选到行首）。

「常规」页有个 **Fn Lock** 开关：默认关闭时 F1/F2 调屏幕亮度；打开后 F1/F2 恢复成标准功能键，符合 Windows 上的习惯。

## 一些说明

- 应用用固定的 Apple Development 签名（Team ID 稳定），重新构建后不用重新授权。
- 系统级映射在应用退出或被 kill 时会自动清除，不会残留一坨映射影响系统。
- macOS 27.3 beta 有个 Apple 已确认的 PostEvent 权限 bug，可能导致事件拦截引擎起不来。这时候系统级映射（亮度、禁用键、媒体键）照常工作，只有组合快捷键受影响。等 Apple 修复就好。

## 自己构建

源码在 `Sources/`，`swiftc` 直接编译，不需要 Xcode。`build.sh` 会自动找本机钥匙串里的 Apple Development 身份签名；也可以设 `XK_SIGN_ID` 环境变量指定。没有签名身份时会生成 ad-hoc 版本，功能一样，但每次重建都要重新授权。

```
Sources/
├── Models.swift          # 数据模型、按键定义、预设
├── Engine.swift          # 双引擎核心：事件拦截 + 系统映射 + 快捷键合成
├── SystemRemapper.swift  # IOHIDEventSystemClient 系统级映射封装
└── Views.swift           # SwiftUI 界面
tools/
├── make-icon.swift       # 图标生成脚本
└── AppIcon.icns          # 应用图标
```
