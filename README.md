# Xiaomi 键盘（TKL-87 5.0）管理程序

逻辑与 Logi Options+ 一致：常驻菜单栏，按规则重映射目标键盘的按键；内置键盘等其他设备不受影响。

## 双引擎架构
- **系统级映射（主）**：用 Apple IOHIDEventSystemClient 的 `UserKeyMapping` 在 HID 事件系统层重映射，**无需任何权限、全局生效、所有 App 一致**，且按 VID/PID 只对目标键盘生效。负责：F1/F2 屏幕亮度、禁用键、媒体键。这是"驱动级"能力的核心。
- **事件拦截（辅）**：CGEventTap 负责组合快捷键（如 ⌘⇧3 截屏）。需要辅助功能/输入监控权限；macOS 27.3 beta 存在 Apple 的 PostEvent 权限 bug，可能导致此引擎不可用，但系统级映射不受影响。

## 构建 / 运行
```zsh
./build.sh          # 生成 build/Xiaomi 键盘.app 与 build/XiaomiKeyboard-<版本>.dmg
open "build/Xiaomi 键盘.app"
```

## 首次使用
1. 启动后在「系统设置 → 隐私与安全性」中允许 **输入监控**，以及 **辅助功能 / 系统与 App 保护覆盖**（macOS 27.3+）。授权后应用会自动生效，无需重启。
2. 连接键盘，左侧设备栏会自动选中名称含 Xiaomi / TKL 的键盘；没有出现时手动点选。
3. 「按键」页点按任一键帽，选择要执行的功能（截屏、行首行尾、复制粘贴、媒体键、自定义组合键……）。
   - 按键位置不对时，用弹窗里的「重新识别按键」再按一次实体键。
4. 「常规」页可设置登录时启动、查看权限与电量。

## 默认映射
| 键 | 功能 | 键 | 功能 |
|---|---|---|---|
| PrtSc | ⌘⇧3 截屏（全屏） | Home | ⌘← 行首 |
| ScrLk | ⌘⇧4 截屏（区域） | End | ⌘→ 行尾 |
| Pause | ⌘⇧5 截屏（选项） | Ins | ⌘C 复制 |
| PgUp / Del / PgDn | 保留 macOS 原功能 | ⌘ / ⌥ | 可互换 |

按住 Shift 等修饰键再按这些键时，修饰键一并生效（如 ⇧+Home 选到行首）。

> 应用使用固定的 Apple Development 签名（Team ID 稳定），重新构建后无需重新授权。
>
> 注意：macOS 27.3 beta 存在 PostEvent 权限的系统 bug（Apple 已确认），可能导致按键改写 tap 无法创建；此为系统问题，待 Apple 修复。若 `listenOnly` 正常而改写失效，即为此 bug。
