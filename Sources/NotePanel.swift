import Cocoa

/// 浮窗本体。能收键盘输入，但不当 main window（不参与普通窗口的轮替）。
final class NotePanel: NSPanel {
    static let headerHeight: CGFloat = 30
    static let autosaveName = "FuyouPanel"

    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }

    init(config: Config, content: PanelContent) {
        var style: NSWindow.StyleMask = [.titled, .resizable, .fullSizeContentView]
        if config.nonActivating { style.insert(.nonactivatingPanel) }
        super.init(contentRect: NSRect(x: 0, y: 0, width: 380, height: 260),
                   styleMask: style, backing: .buffered, defer: false)

        isFloatingPanel = true
        level = .floating
        // 关键组合：跨桌面 + 能进其他应用的全屏 Space + 不被 Exposé 重排
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]
        hidesOnDeactivate = false
        isMovableByWindowBackground = true
        isRestorable = false
        animationBehavior = .utilityWindow
        becomesKeyOnlyIfNeeded = false

        titleVisibility = .hidden
        titlebarAppearsTransparent = true
        standardWindowButton(.closeButton)?.isHidden = true
        standardWindowButton(.miniaturizeButton)?.isHidden = true
        standardWindowButton(.zoomButton)?.isHidden = true

        isOpaque = false
        backgroundColor = .windowBackgroundColor.withAlphaComponent(config.opacity)
        contentMinSize = NSSize(width: 240, height: 120)
        contentView = content

        // 套用历史位置。五个坑（都是实测踩出来的）：
        // 1. setFrameAutosaveName 的返回值只表示"名字设上了"，不代表有历史位置；
        // 2. 历史位置要到窗口显示时才被套用，所以要先启用自动保存、再自己摆位置；
        // 3. 想立即套用的 setFrameUsingName: 在这套 SDK 里没暴露给 Swift（setFrame(from:) 对应的是
        //    另一个方法 setFrameFromString:）；
        // 4. 纠正过位置后必须写回默认键，否则显示时系统又按旧值摆一遍，把纠正覆盖掉；
        // 5. 屏外判断必须对着默认键里的原始数值做：完全屏外的矩形一交给 setFrame(from:) 就被系统
        //    挪进屏内，事后再查就看不出它原来是屏外了。
        // AppKit 的默认键 "NSWindow Frame <名字>" 存的是 "x y w h 屏x 屏y 屏宽 屏高"。
        setFrameAutosaveName(Self.autosaveName)
        let savedFrame = UserDefaults.standard.string(forKey: "NSWindow Frame \(Self.autosaveName)")
        let savedIsOnScreen = savedFrame.map(Self.isOnScreen) ?? false
        if let savedFrame, savedIsOnScreen {
            setFrame(from: savedFrame)
        } else {
            placeAtDefault()
        }
        if savedFrame != nil, !savedIsOnScreen {
            saveFrame(usingName: Self.autosaveName)
        }
    }

    /// 第一次打开：落在当前屏幕右上角，不挡聊天输入框。
    private func placeAtDefault() {
        guard let screen = NSScreen.main ?? NSScreen.screens.first else { return }
        let visible = screen.visibleFrame
        setFrameOrigin(NSPoint(x: visible.maxX - frame.width - 28, y: visible.maxY - frame.height - 28))
    }

    /// 外接显示器拔掉后，上次保存的位置可能在所有屏幕之外、或只露出一小条——按快捷键也看不清窗口。
    private static func isOnScreen(_ descriptor: String) -> Bool {
        let n = descriptor.split(separator: " ").compactMap { Double($0) }
        guard n.count >= 4 else { return false }
        let rect = NSRect(x: n[0], y: n[1], width: n[2], height: n[3])
        return NSScreen.screens.contains { screen in
            let overlap = screen.visibleFrame.intersection(rect)
            return overlap.width >= 80 && overlap.height >= 40
        }
    }
}

/// 顶部拖拽条：按住任意空白处拖动窗口；底部画一条分隔线。
final class HeaderView: NSView {
    override var mouseDownCanMoveWindow: Bool { true }

    override func draw(_ dirtyRect: NSRect) {
        NSColor.separatorColor.setFill()
        NSRect(x: 0, y: 0, width: bounds.width, height: 1).fill()
    }
}

final class PanelContent: NSView {
    let textView: NoteTextView
    var onClear: () -> Void = {}
    var onHide: () -> Void = {}
    var onChipClick: (() -> Void)?
    var onModeChange: (() -> Void)?
    /// 统计页的数据源（AppDelegate 注入）
    var statsRowsProvider: (() -> [(today: Int, total: Int)])?
    var noteCharsProvider: (() -> Int)?
    private var pomodoroChip: NSButton?
    private(set) var showingStats = false
    /// 统计页是否正在显示（探针用）
    var isStatsVisible: Bool { !(statsStack?.isHidden ?? true) }
    private var scrollContainer: NSScrollView!
    private var clearButton: NSButton!
    private var modeButton: NSButton!
    private var statsStack: NSView!
    private var statsGrid: NSGridView!
    private var statsValueLabels: [(today: NSTextField, total: NSTextField)] = []
    private var noteCountLabel: NSTextField!
    /// 背景不透明度：由视图层自己画实心底（1.0 = 完全不透明）。
    /// 不能依赖窗口 backgroundColor 的半透明——macOS 26 的窗口玻璃材质会再叠一层，
    /// 半透明底色遇明亮背景会透出内容（用户实测「变成透明了」）。
    private let opacity: CGFloat

    init(config: Config, hotkeyLabel: String) {
        opacity = min(max(config.opacity, 0.3), 1.0)
        textView = NoteTextView(fontSize: config.fontSize)
        super.init(frame: NSRect(x: 0, y: 0, width: 380, height: 260))
        build(hotkeyLabel: hotkeyLabel)
    }

    required init?(coder: NSCoder) { fatalError("不使用 nib") }

    override func draw(_ dirtyRect: NSRect) {
        // 整块底色自己画：视图画的都是不透明像素，opacity=1.0 时在任何系统状态下都是实心的
        NSColor.windowBackgroundColor.withAlphaComponent(opacity).setFill()
        bounds.fill()
    }

    private func build(hotkeyLabel: String) {
        let header = HeaderView(frame: NSRect(x: 0, y: bounds.height - NotePanel.headerHeight,
                                              width: bounds.width, height: NotePanel.headerHeight))
        header.autoresizingMask = [.width, .minYMargin]

        // 番茄钟 chip：专注时的钟。等宽字体保证倒计时数字不跳动
        let chip = NSButton(frame: NSRect(x: 0, y: 4, width: 96, height: 22))
        chip.isBordered = false
        chip.setButtonType(.momentaryLight)
        chip.font = NSFont.monospacedDigitSystemFont(ofSize: 12, weight: .medium)
        chip.attributedTitle = attributedChip("▶ 25:00", color: .secondaryLabelColor)
        chip.toolTip = "番茄钟：点击开始/暂停；4 轮为一批，完成后不限时"
        chip.target = self
        chip.action = #selector(chipClicked)
        chip.lineBreakMode = .byClipping
        pomodoroChip = chip

        let title = NSTextField(labelWithString: "蜉蝣 · \(hotkeyLabel)")
        title.font = NSFont.systemFont(ofSize: 12, weight: .medium)
        title.textColor = .secondaryLabelColor
        title.sizeToFit()
        title.frame.origin = NSPoint(x: 12, y: (header.bounds.height - title.frame.height) / 2)
        title.autoresizingMask = [.maxXMargin]
        header.addSubview(title)

        // chip 落在标题右侧：固定宽度，倒计时走等宽字体不跳
        chip.frame.origin.x = title.frame.maxX + 16
        chip.frame.origin.y = (header.bounds.height - chip.frame.height) / 2
        header.addSubview(chip)

        let hide = iconButton("eye.slash", tooltip: "隐藏（按快捷键再唤出）", action: #selector(hideClicked))
        hide.frame.origin.x = bounds.width - 10 - hide.frame.width
        let clear = iconButton("trash", tooltip: "清空（旧内容存到 cleared.txt）", action: #selector(clearClicked))
        clear.frame.origin.x = hide.frame.minX - 2 - clear.frame.width
        let mode = iconButton("chart.bar", tooltip: "查看统计", action: #selector(modeClicked))
        mode.frame.origin.x = clear.frame.minX - 2 - mode.frame.width
        clearButton = clear
        modeButton = mode
        for button in [mode, clear, hide] {
            button.autoresizingMask = [.minXMargin]
            header.addSubview(button)
        }
        addSubview(header)

        let scroll = NSScrollView(frame: NSRect(x: 0, y: 0, width: bounds.width,
                                                height: bounds.height - NotePanel.headerHeight))
        scroll.autoresizingMask = [.width, .height]
        scroll.hasVerticalScroller = true
        scroll.autohidesScrollers = true
        scroll.borderType = .noBorder
        scroll.drawsBackground = false
        // 默认 YES 时，系统会因为透明标题栏给滚动区自动加内边距并压缩正文视图；
        // 顶栏已经把标题栏区域占掉了，这里不需要。实测不关会让正文比视口矮 8pt。
        scroll.automaticallyAdjustsContentInsets = false
        scroll.postsFrameChangedNotifications = true
        // 滚动时强制正文整体重绘：半透明窗口是图层托管的，滚动只搬 layer 会留下
        // 「末尾半行重复」的残影（用户实测）。逐帧重绘一个小窗口的正文，代价可忽略。
        scroll.contentView.postsBoundsChangedNotifications = true
        NotificationCenter.default.addObserver(forName: NSView.boundsDidChangeNotification,
                                               object: scroll.contentView, queue: .main) { [weak self] _ in
            self?.textView.needsDisplay = true
        }
        scroll.documentView = textView
        addSubview(scroll)
        scrollContainer = scroll
        fitDocument(to: scroll)

        // 统计页：与笔记互斥的两页之一，默认隐藏
        func statsCell(_ text: String, color: NSColor = .labelColor, mono: Bool = false) -> NSTextField {
            let l = NSTextField(labelWithString: text)
            l.font = mono ? NSFont.monospacedDigitSystemFont(ofSize: 13, weight: .regular) : NSFont.systemFont(ofSize: 13)
            l.textColor = color
            return l
        }
        var statsRows: [[NSView]] = [[statsCell("", color: .clear), statsCell("今日", color: .secondaryLabelColor), statsCell("累计", color: .secondaryLabelColor)]]
        for name in ["番茄开始", "专注完成", "清空批次", "归档字数"] {
            let t = statsCell("0", mono: true), a = statsCell("0", mono: true)
            statsValueLabels.append((t, a))
            statsRows.append([statsCell(name), t, a])
        }
        noteCountLabel = statsCell("0 字", mono: true)
        statsRows.append([statsCell("当前笔记"), noteCountLabel, statsCell("", color: .clear)])
        statsGrid = NSGridView(views: statsRows)
        statsGrid.rowSpacing = 12
        statsGrid.columnSpacing = 28
        // NSGridView 固定从自己 frame 顶端向下排：frame 明确排除顶栏区域，就压不上去
        statsGrid.frame = NSRect(x: 12, y: 0, width: bounds.width - 24, height: bounds.height - NotePanel.headerHeight)
        statsGrid.autoresizingMask = [.width, .height]
        statsGrid.isHidden = true
        addSubview(statsGrid)
        self.statsStack = statsGrid

        // 让正文视图始终铺满可视区：点空白处也能把光标放进正文
        NotificationCenter.default.addObserver(forName: NSView.frameDidChangeNotification, object: scroll, queue: .main) { [weak self, weak scroll] _ in
            if let scroll { self?.fitDocument(to: scroll) }
        }
    }

    private func iconButton(_ symbol: String, tooltip: String, action: Selector) -> NSButton {
        let button = NSButton(frame: NSRect(x: 0, y: 4, width: 28, height: 22))
        button.image = NSImage(systemSymbolName: symbol, accessibilityDescription: tooltip)
        button.imagePosition = .imageOnly
        button.isBordered = false
        button.contentTintColor = .secondaryLabelColor
        button.toolTip = tooltip
        button.target = self
        button.action = action
        return button
    }

    private func fitDocument(to scroll: NSScrollView) {
        textView.minSize = NSSize(width: 0, height: scroll.contentSize.height)
        textView.frame.size.width = scroll.contentSize.width
        textView.sizeToFit()
        // 改宽会触发重排，排版必须先落地再重绘，否则边界行画两遍
        textView.layoutManager?.ensureLayout(for: textView.textContainer!)
        textView.needsDisplay = true
    }

    // MARK: - 番茄钟 chip

    @objc private func chipClicked() { onChipClick?() }
    @objc private func modeClicked() { toggleMode() }

    /// 笔记页 ⇄ 统计页。统计页里 🗑 隐藏（没有笔记可清），回到笔记页恢复。
    func toggleMode() {
        showingStats.toggle()
        scrollContainer.isHidden = showingStats
        statsStack.isHidden = !showingStats
        clearButton.isHidden = showingStats
        modeButton.image = NSImage(systemSymbolName: showingStats ? "note.text" : "chart.bar",
                                   accessibilityDescription: showingStats ? "回到笔记" : "查看统计")
        modeButton.toolTip = showingStats ? "回到笔记" : "查看统计"
        if showingStats {
            refreshStatsIfVisible()
            window?.makeFirstResponder(nil)
        } else {
            // 切回笔记页时强制重绘，防同类图层残影
            textView.needsDisplay = true
        }
        onModeChange?()
    }

    func refreshStatsIfVisible() {
        guard showingStats else { return }
        noteCountLabel.stringValue = "\(noteCharsProvider?() ?? 0) 字"
        let rows = statsRowsProvider?() ?? []
        for (i, l) in statsValueLabels.enumerated() where i < rows.count {
            l.today.stringValue = "\(rows[i].today)"
            l.total.stringValue = "\(rows[i].total)"
        }
    }

    private func attributedChip(_ text: String, color: NSColor) -> NSAttributedString {
        NSAttributedString(string: text, attributes: [
            .font: NSFont.monospacedDigitSystemFont(ofSize: 12, weight: .medium),
            .foregroundColor: color,
        ])
    }

    /// 按番茄钟状态刷 chip：专注=琥珀字，休息=绿色，一批完成=绿色对勾，未开始/暂停=灰
    func refreshPomodoroChip(_ p: Pomodoro?) {
        guard let chip = pomodoroChip, let p else { return }
        let time = mmss(p.remaining)
        if !p.running && p.batchDone {
            // 一批完成：停下，不限时；下次点击开始新的一批
            chip.attributedTitle = attributedChip("✓ \(p.cyclesCompleted)/\(p.cyclesTotal) 完成", color: .systemGreen)
            return
        }
        let text: String
        let color: NSColor
        switch (p.running, p.phase) {
        case (true, .focus):
            text = "🍅 \(time) · \(min(p.cyclesCompleted + 1, p.cyclesTotal))/\(p.cyclesTotal)"
            color = .controlAccentColor
        case (true, _):
            text = "☕ \(time) · \(p.cyclesCompleted)/\(p.cyclesTotal)"
            color = .systemGreen
        default:
            text = "▶ \(time)"
            color = .secondaryLabelColor
        }
        chip.attributedTitle = attributedChip(text, color: color)
    }

    private func mmss(_ t: TimeInterval) -> String {
        let s = Int(t.rounded())
        return String(format: "%d:%02d", s / 60, s % 60)
    }

    @objc private func clearClicked() { onClear() }
    @objc private func hideClicked() { onHide() }
}

final class NoteTextView: NSTextView {
    /// NSTextView 在 macOS 上没有占位文字属性（那是 NSTextField / iOS UITextView 的），自己画
    private lazy var placeholder = NSAttributedString(string: "在这里记下想问的问题…", attributes: [
        .font: font as Any,
        .foregroundColor: NSColor.placeholderTextColor,
    ])

    convenience init(fontSize: CGFloat) {
        let storage = NSTextStorage()
        let layout = NSLayoutManager()
        storage.addLayoutManager(layout)
        let container = NSTextContainer(size: NSSize(width: 0, height: CGFloat.greatestFiniteMagnitude))
        container.widthTracksTextView = true
        container.lineFragmentPadding = 0
        layout.addTextContainer(container)
        self.init(frame: .zero, textContainer: container)

        isRichText = false
        importsGraphics = false
        usesFontPanel = false
        usesRuler = false
        allowsUndo = true
        font = NSFont.systemFont(ofSize: fontSize)
        textContainerInset = NSSize(width: 12, height: 10)
        drawsBackground = false
        isVerticallyResizable = true
        isHorizontallyResizable = false
        autoresizingMask = [.width]
        minSize = NSSize(width: 0, height: 0)
        maxSize = NSSize(width: CGFloat.greatestFiniteMagnitude, height: CGFloat.greatestFiniteMagnitude)

        // 中文笔记不需要这些自动行为
        isContinuousSpellCheckingEnabled = false
        isGrammarCheckingEnabled = false
        isAutomaticQuoteSubstitutionEnabled = false
        isAutomaticDashSubstitutionEnabled = false
        isAutomaticTextReplacementEnabled = false
        isAutomaticTextCompletionEnabled = false
    }

    override func draw(_ dirtyRect: NSRect) {
        super.draw(dirtyRect)
        guard string.isEmpty, let layout = layoutManager, let container = textContainer else { return }
        // 空文本没有字形，首行用的是"额外行片段"；按它定位占位文字，和真实首行严格对齐。
        // 注意 NSTextView 是 flipped 坐标（原点在左上），别按"原点在左下"手算 y——实测会画到面板底部。
        layout.ensureLayout(for: container)
        let firstLine = layout.numberOfGlyphs == 0
            ? layout.extraLineFragmentUsedRect
            : layout.lineFragmentUsedRect(forGlyphAt: 0, effectiveRange: nil)
        let inset = textContainerInset
        placeholder.draw(at: NSPoint(x: inset.width + firstLine.minX, y: inset.height + firstLine.minY))
    }

    /// 正文区拖动是选字，不是拖窗口（窗口由顶栏拖）。
    override var mouseDownCanMoveWindow: Bool { false }
}
