import AppKit

/// 统计窗口：普通窗口（不置顶、可关闭），从菜单栏「统计…」打开。
/// 只有三列数字（今日/累计）加一行实时字数——蜉蝣不做图表和时间线。
final class StatsWindowController {
    private let window: NSWindow
    private let stats: StatsStore
    private let noteChars: () -> Int
    private var valueLabels: [(today: NSTextField, total: NSTextField)] = []
    private var noteLabel: NSTextField!

    init(stats: StatsStore, noteChars: @escaping () -> Int) {
        self.stats = stats
        self.noteChars = noteChars
        window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 300, height: 240),
                          styleMask: [.titled, .closable], backing: .buffered, defer: false)
        window.title = "蜉蝣 · 统计"
        window.isReleasedWhenClosed = false

        func cell(_ text: String, color: NSColor = .labelColor, mono: Bool = false) -> NSTextField {
            let l = NSTextField(labelWithString: text)
            l.font = mono ? NSFont.monospacedDigitSystemFont(ofSize: 13, weight: .regular) : NSFont.systemFont(ofSize: 13)
            l.textColor = color
            return l
        }

        var rows: [[NSView]] = [[cell("", color: .clear), cell("今日", color: .secondaryLabelColor), cell("累计", color: .secondaryLabelColor)]]
        for name in ["番茄开始", "专注完成", "清空批次", "归档字数"] {
            let t = cell("0", mono: true), a = cell("0", mono: true)
            valueLabels.append((t, a))
            rows.append([cell(name), t, a])
        }
        let grid = NSGridView(views: rows)
        grid.rowSpacing = 10
        grid.columnSpacing = 28

        noteLabel = cell("0 字", mono: true)
        let noteGrid = NSGridView(views: [[cell("当前笔记"), noteLabel]])
        noteGrid.rowSpacing = 10
        noteGrid.columnSpacing = 28

        let separator = NSBox()
        separator.boxType = .separator
        let stack = NSStackView(views: [grid, separator, noteGrid])
        stack.orientation = .vertical
        stack.spacing = 12
        stack.edgeInsets = NSEdgeInsets(top: 14, left: 18, bottom: 16, right: 18)
        window.contentView = stack
        refresh()
    }

    func show() {
        refresh()
        window.center()
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
    }

    /// 窗口开着时刷新（番茄 tick / 打字时调用都便宜）
    func refreshIfVisible() {
        guard window.isVisible else { return }
        refresh()
    }

    private func refresh() {
        let rows = stats.rows()
        for row in valueLabels.indices {
            valueLabels[row].today.stringValue = "\(rows[row].today)"
            valueLabels[row].total.stringValue = "\(rows[row].total)"
        }
        noteLabel.stringValue = "\(noteChars()) 字"
    }
}
