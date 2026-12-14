# 蜉蝣 Fuyou

> **English:** A tiny always-on-top floating scratchpad for macOS. While reading a long AI answer, jot down the sentences you want to follow up on — the note stays above every window, even over full-screen apps. Native Swift, about 700 lines, no dependencies, no network access.
>
> Named after the mayfly (蜉蝣，from Su Shi's *Rhapsody on Red Cliff*): the note lives briefly — you clear it once your questions are asked — but what you wanted to ask matters.

| 深色 | 浅色 |
|---|---|
| <img src="docs/preview-dark.png" width="380" alt="深色外观下的蜉蝣"> | <img src="docs/preview-light.png" width="380" alt="浅色外观下的蜉蝣"> |

## 为什么做它

跟 AI 聊技术问题时，一段长回答里常有三五句存疑，想挨个追问。但问了第一句、AI 又回了一大段之后，剩下的问题得往上翻半天才找得到。

蜉蝣就是贴在屏幕角上的一张纸：看到存疑的句子，按一下快捷键记下来，接着往下读。攒够三四条，再一条条去问，问完清空。

## 功能

- **置顶**：点别的应用、切桌面都压不住它；别的应用进全屏，它照样浮在最上层。
- **全局快捷键 `⌥P`**：隐藏 / 唤出。唤出后直接打字，原来的应用仍是前台应用。
- **番茄钟**：25 分钟专注 / 5 分钟休息，一批 4 轮。一批完成即停——接下来的时间不受限制，想切换新的事情就点开始，轮次从头数。到点响一声并变色提醒；轮次跨重启接续，刻意不做统计图表。
- **统计**：菜单栏「统计…」打开一个小窗口——今日/累计两组计数（番茄开始、专注完成、清空批次、归档字数）加当前笔记字数。只有数字，没有图表和时间线。
- **不丢字**：每次改动立即写盘，重启应用、重启电脑都还在。
- **不联网、无统计**：纯本地，笔记就是一个纯文本文件。
- **轻**：约 700 行 Swift，无第三方依赖，不需要任何系统权限。

## 安装

需要 macOS 14 或更高版本。

### 方式一：下载

到 [Releases](../../releases) 下载 `Fuyou-vX.Y.Z-macOS.zip`，解压，把 `Fuyou.app` 拖进「应用程序」。压缩包同时包含 Apple 芯片和 Intel 两种架构。

这是个人项目，没有 Apple 开发者证书，也没做公证，所以第一次打开时系统会拦一下。二选一放行：

- **图形界面**：双击被拦之后，打开「系统设置 → 隐私与安全性」，拉到底部，在「安全性」里点「仍要打开」。
- **终端**：

  ```bash
  xattr -dr com.apple.quarantine /Applications/Fuyou.app
  ```

介意这一点的话，用方式二自己编译。在本机编译出来的应用不受这个限制。

### 方式二：从源码构建

需要 Xcode Command Line Tools（终端里执行 `xcode-select --install`）。

```bash
git clone https://github.com/xiaoyaoaiqima/fuyou.git
cd fuyou
./build.sh
```

脚本会编译、打包、签名，装到 `/Applications` 并启动。装到用户目录用 `INSTALL_DIR=~/Applications ./build.sh`。

## 使用

| 操作 | 方式 |
|---|---|
| 唤出 / 隐藏 | `⌥P`，任何应用在前台都生效 |
| 番茄钟 | 点顶栏的「▶ 25:00」开始/暂停；专注结束自动进休息，休息结束等你点下一轮 |
| 统计 | 菜单栏图标 → 「统计…」，看今日/累计计数 |
| 打字 | 点一下正文；或按快捷键唤出后直接输入 |
| 拖动 | 按住顶栏空白处拖，位置和大小自动记住 |
| 缩放 | 拖任意边角 |
| 清空 | 顶栏的垃圾桶图标。旧内容会追加到 `cleared.txt`，误点能找回；清空本身可以用 `⌘Z` 撤销、`⇧⌘Z` 再清回去 |
| 退出 / 登录自启 / 重启 | 菜单栏的便签图标 |

浮窗里 `⌘C` `⌘V` `⌘A` `⌘Z` 都能用；`⌘Q` 退出应用。

## 配置

编辑 `~/Library/Application Support/Fuyou/config.json`（首次启动自动生成），改完后从菜单栏图标选「重新启动」。

```json
{
  "hotkey": "option+p",
  "opacity": 1.0,
  "fontSize": 14,
  "nonActivating": true,
  "pomodoro": { "focus": 25, "short": 5, "cycles": 4 }
}
```

| 项 | 说明 |
|---|---|
| `hotkey` | 修饰键 `cmd` / `ctrl` / `opt`（也可写 `option`、`alt`）/ `shift`，加一个键名（`a`–`z`、`0`–`9`、`f1`–`f12`、`space`、`tab` 等），用 `+` 连接 |
| `opacity` | 0.3–1.0。1.0 = 实心不透明（默认，推荐）；调低可透过浮窗看到背后内容 |
| `fontSize` | 10–32 |
| `nonActivating` | `false` 表示点击浮窗时会真正激活本应用。输入法在浮窗里表现异常时可以改成它试试 |
| `pomodoro` | 番茄钟节奏（分钟）：`focus` 专注、`short` 短休、`cycles` 一批的轮数。一批完成后不限时；轮次存本机偏好，无统计无历史 |

快捷键如果和别的应用撞了，系统不会报错，只会表现为按了没反应。换一个组合就好。避开输入法切换常用的 `⌃Space` 和 `⌃⌥Space`。

## 数据在哪

| 东西 | 路径 |
|---|---|
| 笔记 | `~/Library/Application Support/Fuyou/note.txt` |
| 清空的历史 | `~/Library/Application Support/Fuyou/cleared.txt` |
| 配置 | `~/Library/Application Support/Fuyou/config.json` |

笔记以浮窗里的内容为准。应用运行期间从外部改 `note.txt`，退出时会被浮窗内容覆盖。

## 脚本控制

可以挂到 Raycast、快捷指令或其他脚本里：

```bash
open "fuyou://show"    # 显示并聚焦
open "fuyou://hide"
open "fuyou://toggle"
```

## 工作原理

```
Sources/
  main.swift          入口：单实例保护、不显示 Dock 图标
  AppDelegate.swift   生命周期、菜单栏图标、显示/隐藏、URL 命令、编辑菜单
  NotePanel.swift     浮窗（NSPanel）、顶栏、正文文本视图
  Pomodoro.swift      番茄钟状态机：阶段/轮次/持久化
  Stats.swift         统计计数器：累计/今日，日期翻转
  StatsWindow.swift   统计窗口
  Hotkey.swift        全局快捷键：写法解析 + Carbon 注册
  Store.swift         配置读写、笔记落盘
Resources/Info.plist
build.sh
```

能浮在其他应用之上、包括它们的全屏 Space，靠的是三样东西：

- `NSPanel` 带 `nonactivatingPanel` 样式：能接收键盘输入，但不激活本应用。
- `level = .floating`：窗口层级高于所有普通窗口。
- `collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]`：跨桌面，并且能进其他应用的全屏 Space。

全局快捷键用的是 Carbon 的 `RegisterEventHotKey`，不需要「辅助功能」权限。

## 开发

```bash
./build.sh --build-only                         # 只构建，产物在 build/Fuyou.app
ARCHS="arm64 x86_64" ./build.sh --build-only    # Apple 芯片 + Intel 通用包
MIN_OS=15.0 ./build.sh                          # 提高最低系统版本（默认 14.0）
```

打发布包：

```bash
ARCHS="arm64 x86_64" ./build.sh --build-only
ditto -c -k --keepParent build/Fuyou.app Fuyou-vX.Y.Z-macOS.zip
```

应用图标由 `scripts/make-icon.swift` 程序化生成（夜空渐变底 + 琥珀色圆体「FY」字标），改完重出 icns：

```bash
swift scripts/make-icon.swift icon-1024.png          # 生成 1024px PNG
mkdir Fuyou.iconset                                   # 用 sips 缩出各尺寸后 iconutil 打包
iconutil -c icns Fuyou.iconset -o Resources/Fuyou.icns
```

没有屏幕录制权限的环境下，可以用应用自带的钩子把浮窗内容离屏渲染成 PNG 来检查版面：

```bash
open --env FUYOU_SNAPSHOT=/tmp/fn.png -a /Applications/Fuyou.app
# 生成 /tmp/fn.png（浅色）和 /tmp/fn-dark.png（深色）
```

## 版本历史

- **v1.1.1（2026-12-13）**：清空改为可撤销——🗑 之后 `⌘Z` 整段恢复、`⇧⌘Z` 再清回去；同时修掉一个隐患：旧实现让撤销栈与正文失步，清空后按 `⌘Z` 可能崩溃。
- **v1.1.0（2026-12-13）**：应用更名为「蜉蝣 Fuyou」。bundle ID（`com.xiaoyaoaiqima.fuyou`）、数据目录（`~/Library/Application Support/Fuyou/`）、URL scheme（`fuyou://`）一并更换；窗口位置、登录自启需要重新设置一次。
- **v1.0.0（2026-12-12）**：首个版本，原名 FloatingNote。旧 release 的 zip 用的是旧身份，建议装最新的。

## 已知限制

- 完整测试只在一台 Apple Silicon、macOS 26 的机器上做过。通用包里的 Intel 架构只在 Rosetta 下冒烟测过，没上过真机；macOS 14、15 也没实测。
- 首次打开需要手动放行，见「安装」。
- 快捷键与其他应用冲突时没有提示。
- 只支持 macOS。

## 社区

- 问题反馈用 [GitHub Issues](../../issues)。
- 中文交流欢迎来 [LINUX DO](https://linux.do) —— 新的理想型技术社区。

## 许可证

[MIT](LICENSE)
