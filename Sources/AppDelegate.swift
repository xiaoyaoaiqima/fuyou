import Cocoa
import ServiceManagement

let bundleID = Bundle.main.bundleIdentifier ?? "local.fuyou"

extension Notification.Name {
    /// 第二个实例启动时，用它通知已在跑的实例"把浮窗亮出来"
    static let fuyouShow = Notification.Name("com.xiaoyaoaiqima.fuyou.show")
}

final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate, NSTextViewDelegate {
    private let configURL: URL
    private let config: Config
    private let store: NoteStore
    private let hotkeys = HotkeyCenter()
    private var panel: NotePanel!
    var content: PanelContent!
    private var statusItem: NSStatusItem!
    private var toggleItem: NSMenuItem!
    private var loginItem: NSMenuItem!
    private var hotkeyLabel = ""
    private var caretPlaced = false
    var pomodoro: Pomodoro!
    var stats: StatsStore!
    private var statsItem: NSMenuItem!

    /// 配置与存储的位置可以从外面传入，测试时指向临时目录，不碰真实数据。
    init(configURL: URL = Paths.config, store: NoteStore = NoteStore()) {
        self.configURL = configURL
        self.config = Config.load(from: configURL)
        self.store = store
        super.init()
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        writeDefaultConfigIfNeeded()
        NSApp.mainMenu = buildMainMenu()

        hotkeys.onPress = { [weak self] in self?.toggle() }
        let failure = registerHotkey()
        hotkeyLabel = failure == nil ? (hotkeys.current?.display ?? "") : "快捷键未生效"
        NSLog("蜉蝣启动：hotkey=%@ nonActivating=%d %@", hotkeyLabel, config.nonActivating ? 1 : 0, failure ?? "")

        content = PanelContent(config: config, hotkeyLabel: hotkeyLabel)
        content.textView.delegate = self
        content.textView.string = store.loadNote()
        content.onClear = { [weak self] in self?.clearNote() }
        content.onHide = { [weak self] in self?.hide() }

        pomodoro = Pomodoro(durations: Pomodoro.Durations(
            focus: TimeInterval(config.pomodoro.focus * 60),
            short: TimeInterval(config.pomodoro.short * 60),
            long: TimeInterval(config.pomodoro.long * 60),
            cycles: config.pomodoro.cycles))
        content.onChipClick = { [weak self] in self?.pomodoro.toggle() }
        content.statsRowsProvider = { [weak self] in self?.stats.rows() ?? [] }
        content.noteCharsProvider = { [weak self] in self?.content.textView.string.count ?? 0 }
        pomodoro.onUpdate = { [weak self] in
            guard let self else { return }
            content.refreshPomodoroChip(self.pomodoro)
            content.refreshStatsIfVisible()
        }
        pomodoro.onStart = { [weak self] in self?.stats.recordPomodoroStart() }
        pomodoro.onFocusComplete = { [weak self] in self?.stats.recordPomodoroComplete() }
        content.refreshPomodoroChip(pomodoro)

        stats = StatsStore(clearedURL: store.clearedURL)

        panel = NotePanel(config: config, content: content)
        // 启动时只亮出来、不抢键盘焦点；焦点交给快捷键或鼠标点击
        panel.orderFrontRegardless()

        buildStatusItem()
        DistributedNotificationCenter.default().addObserver(self, selector: #selector(showFromPeer),
                                                            name: .fuyouShow, object: nil)
        snapshotIfRequested()
    }

    func applicationWillTerminate(_ notification: Notification) {
        store.saveNote(content.textView.string)
    }

    // MARK: - 显示 / 隐藏

    @objc private func toggle() {
        if panel.isVisible { hide() } else { show() }
    }

    @objc private func show() {
        if !config.nonActivating { NSApp.activate() }
        panel.makeKeyAndOrderFront(nil)
        panel.makeFirstResponder(content.textView)
        if !caretPlaced {
            caretPlaced = true
            // 第一次获得焦点：光标放到末尾并滚到底（接着往下记）
            let end = NSRange(location: content.textView.string.utf16.count, length: 0)
            content.textView.setSelectedRange(end)
            DispatchQueue.main.async { [weak self] in self?.content.textView.scrollRangeToVisible(end) }
        }
    }

    private func hide() {
        store.saveNote(content.textView.string)
        panel.orderOut(nil)
    }

    @objc private func showFromPeer() { show() }

    private func clearNote() {
        let text = content.textView.string
        store.archive(text)
        stats.recordClear(archivedChars: text.count)
        // 清空要走正文的撤销栈（shouldChangeText 模式）：这样 🗑 之后 ⌘Z 整段恢复、⇧⌘Z 再清回去。
        // 不能用 `.string = ""`：它不进撤销栈，撤销栈与正文失步，清空后按 ⌘Z 会越界异常（实测崩溃）。
        let all = NSRange(location: 0, length: (content.textView.string as NSString).length)
        if content.textView.shouldChangeText(in: all, replacementString: "") {
            content.textView.textStorage?.replaceCharacters(in: all, with: "")
            content.textView.didChangeText() // 触发 textDidChange → 落盘
        }
    }

    // MARK: - 对外入口

    /// open "fuyou://show|hide|toggle"，可挂到 Raycast / 快捷指令 / 别的脚本里
    func application(_ application: NSApplication, open urls: [URL]) {
        for url in urls {
            switch url.host?.lowercased() ?? "toggle" {
            case "show": show()
            case "hide": hide()
            default: toggle()
            }
        }
    }

    /// 在 Finder/Spotlight 里再次打开 = 浮窗没显示就亮出来
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if !panel.isVisible { show() }
        return false
    }

    // MARK: - 菜单栏图标与菜单

    private func buildStatusItem() {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        // 稳定身份（autosaveName）：macOS 26 按名字记录菜单栏项的显隐；不设名字会落进匿名的
        // Item-N 槽位，被系统当作用户隐藏过的项，图标永远出不来（本机实测）。
        item.autosaveName = "FuyouStatusItem"
        item.button?.image = NSImage(systemSymbolName: "bug", accessibilityDescription: "蜉蝣")
        let menu = NSMenu()
        menu.delegate = self
        toggleItem = menu.addItem(withTitle: "隐藏浮窗", action: #selector(toggle), keyEquivalent: "")
        toggleItem.target = self // 显式 target：nil target 走响应链，菜单栏应用里可能整条菜单灰掉
        statsItem = menu.addItem(withTitle: "切换到统计视图", action: #selector(toggleStatsView), keyEquivalent: "")
        statsItem.target = self
        menu.addItem(.separator())
        loginItem = menu.addItem(withTitle: "登录时自动启动", action: #selector(toggleLaunchAtLogin), keyEquivalent: "")
        loginItem.target = self
        let relaunchItem = menu.addItem(withTitle: "重新启动（改完 config.json 用）", action: #selector(relaunch), keyEquivalent: "")
        relaunchItem.target = self
        menu.addItem(.separator())
        menu.addItem(withTitle: "退出蜉蝣", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "")
        item.menu = menu
        statusItem = item
    }

    func menuWillOpen(_ menu: NSMenu) {
        toggleItem.title = panel.isVisible ? "隐藏浮窗" : "显示浮窗"
        statsItem.title = content.showingStats ? "切换到笔记视图" : "切换到统计视图"
        loginItem.state = SMAppService.mainApp.status == .enabled ? .on : .off
    }

    @objc private func toggleLaunchAtLogin() {
        do {
            if SMAppService.mainApp.status == .enabled {
                try SMAppService.mainApp.unregister()
            } else {
                try SMAppService.mainApp.register()
            }
        } catch {
            NSLog("蜉蝣：设置登录项失败 \(error)")
        }
    }

    @objc func toggleStatsView() {
        content.toggleMode()
    }

    @objc private func relaunch() {
        // 先派一个独立子进程，等自己退出后再把应用拉起来
        let task = Process()
        task.executableURL = URL(fileURLWithPath: "/bin/sh")
        task.arguments = ["-c", "sleep 0.6; /usr/bin/open -b '\(bundleID)'"]
        do {
            try task.run()
            NSApp.terminate(nil)
        } catch {
            NSLog("蜉蝣：重启失败 \(error)")
        }
    }

    /// ⌘C/⌘V/⌘A/⌘Z 靠菜单的键等价物派发，没有这份编辑菜单浮窗里就用不了
    private func buildMainMenu() -> NSMenu {
        let main = NSMenu()

        let appMenu = NSMenu(title: "蜉蝣")
        appMenu.addItem(withTitle: "退出蜉蝣", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        main.addItem(withTitle: "蜉蝣", action: nil, keyEquivalent: "").submenu = appMenu

        let edit = NSMenu(title: "编辑")
        edit.addItem(withTitle: "撤销", action: Selector(("undo:")), keyEquivalent: "z")
        let redo = edit.addItem(withTitle: "重做", action: Selector(("redo:")), keyEquivalent: "z")
        redo.keyEquivalentModifierMask = [.command, .shift]
        edit.addItem(.separator())
        edit.addItem(withTitle: "剪切", action: #selector(NSText.cut(_:)), keyEquivalent: "x")
        edit.addItem(withTitle: "拷贝", action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        edit.addItem(withTitle: "粘贴", action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        edit.addItem(withTitle: "全选", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
        main.addItem(withTitle: "编辑", action: nil, keyEquivalent: "").submenu = edit

        return main
    }

    // MARK: - 杂项

    func textDidChange(_ notification: Notification) {
        store.saveNote(content.textView.string)
        content.refreshStatsIfVisible()
    }

    private func registerHotkey() -> String? {
        guard let hotkey = Hotkey(config.hotkey) else {
            return "config.json 里的 hotkey 无法识别：\(config.hotkey)（示例 option+p）"
        }
        return hotkeys.register(hotkey)
    }

    private func writeDefaultConfigIfNeeded() {
        guard !FileManager.default.fileExists(atPath: configURL.path) else { return }
        do {
            try FileManager.default.createDirectory(at: configURL.deletingLastPathComponent(), withIntermediateDirectories: true)
            try Config.defaultJSON.write(to: configURL, atomically: true, encoding: .utf8)
        } catch {
            NSLog("蜉蝣：写默认配置失败 \(error)")
        }
    }

    /// 调试钩子：FUYOU_SNAPSHOT=/path/out.png 时，启动后把浮窗内容离屏渲染成 PNG，
    /// 并另存一张深色外观到 <out>-dark.png。不依赖"屏幕录制"权限。
    /// 真实窗口是半透明的，视图全被图层托管、画不进位图；所以用同一套代码重建一份不进窗口的
    /// 副本来渲染——版面与真实窗口一致，但不含窗口圆角/阴影/半透明底色。
    private func snapshotIfRequested() {
        guard let path = ProcessInfo.processInfo.environment["FUYOU_SNAPSHOT"], !path.isEmpty else { return }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) { [self] in
            let replica = PanelContent(config: config, hotkeyLabel: hotkeyLabel)
            replica.textView.string = content.textView.string
            replica.setFrameSize(content.bounds.size)
            for (suffix, appearance) in [("", NSAppearance.Name.aqua), ("-dark", .darkAqua)] {
                guard let png = render(replica, appearance: appearance)?.representation(using: .png, properties: [:]) else {
                    NSLog("蜉蝣：快照渲染失败\(suffix)")
                    continue
                }
                do {
                    try png.write(to: URL(fileURLWithPath: path.replacingOccurrences(of: ".png", with: "\(suffix).png")))
                } catch {
                    NSLog("蜉蝣：快照写入失败 \(error)")
                }
            }
        }
    }

    private func render(_ view: NSView, appearance: NSAppearance.Name) -> NSBitmapImageRep? {
        let size = view.bounds.size
        guard let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(size.width * 2),
                                         pixelsHigh: Int(size.height * 2), bitsPerSample: 8, samplesPerPixel: 4,
                                         hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
                                         bytesPerRow: 0, bitsPerPixel: 0) else { return nil }
        rep.size = size
        // 文字/图标的动态颜色按视图自身的外观解析，只切"当前绘制外观"不够，视图也要设
        let style = NSAppearance(named: appearance)
        view.appearance = style
        style?.performAsCurrentDrawingAppearance {
            guard let context = NSGraphicsContext(bitmapImageRep: rep) else { return }
            NSGraphicsContext.saveGraphicsState()
            NSGraphicsContext.current = context
            NSColor.windowBackgroundColor.setFill()
            NSRect(origin: .zero, size: size).fill()
            view.displayIgnoringOpacity(view.bounds, in: context)
            context.flushGraphics()
            NSGraphicsContext.restoreGraphicsState()
        }
        return rep
    }
}
