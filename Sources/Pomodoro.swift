import AppKit
import Foundation

/// 番茄钟状态机：专注 → 短休，×cycles → 长休 → 循环。
/// 设计边界（蜉蝣哲学）：只做节奏，不做统计——轮次持久化仅为重启接续，
/// 退出重装都不产生任何「历史记录」。
/// 到点提醒：响一声 + chip 变色换文案（声音走 NSSound，零权限零弹窗）。
/// 专注结束自动开休息；休息结束停在专注起点，等人点开始。
final class Pomodoro: NSObject {
    enum Phase: String {
        case focus, short, long
    }

    struct Durations {
        let focus: TimeInterval
        let short: TimeInterval
        let long: TimeInterval
        let cycles: Int
    }

    private let durations: Durations
    private let defaults: UserDefaults
    private var timer: Timer?
    private let phaseDoneSound = NSSound(named: "Glass")

    private(set) var phase: Phase = .focus
    private(set) var cyclesCompleted = 0
    private(set) var running = false
    private(set) var endDate: Date?
    private var pausedRemaining: TimeInterval?

    /// 每次状态变化/每秒刷新都会调用（用于刷 chip）
    var onUpdate: (() -> Void)?
    /// 显式点了开始（含暂停后恢复）——喂给统计
    var onStart: (() -> Void)?
    /// 一个专注阶段走完——喂给统计
    var onFocusComplete: (() -> Void)?

    init(durations: Durations, defaults: UserDefaults = .standard) {
        self.durations = durations
        self.defaults = defaults
        super.init()
        restore()
    }

    // MARK: - 状态查询

    var remaining: TimeInterval {
        if running, let endDate { return max(0, endDate.timeIntervalSinceNow) }
        if let pausedRemaining { return pausedRemaining }
        return duration(of: phase)
    }

    /// 轮次显示：专注中 = 第 n 轮；休息中 = 刚完成第 n 轮
    var cycleDisplay: Int {
        let n = phase == .focus ? cyclesCompleted + 1 : cyclesCompleted
        return min(n, durations.cycles)
    }

    var cyclesTotal: Int { durations.cycles }

    func duration(of phase: Phase) -> TimeInterval {
        switch phase {
        case .focus: return durations.focus
        case .short: return durations.short
        case .long: return durations.long
        }
    }

    // MARK: - 操作

    func toggle() {
        running ? pause() : start()
    }

    func start() {
        guard !running else { return }
        onStart?()
        endDate = Date().addingTimeInterval(pausedRemaining ?? duration(of: phase))
        pausedRemaining = nil
        running = true
        persist()
        schedule()
        onUpdate?()
    }

    func pause() {
        guard running, let endDate else { return }
        timer?.invalidate()
        timer = nil
        pausedRemaining = max(0, endDate.timeIntervalSinceNow)
        running = false
        persist()
        onUpdate?()
    }

    private func schedule() {
        timer?.invalidate()
        timer = Timer.scheduledTimer(withTimeInterval: 0.5, repeats: true) { [weak self] _ in
            self?.tick()
        }
    }

    private func tick() {
        guard running, let endDate, endDate.timeIntervalSinceNow <= 0 else { onUpdate?(); return }
        phaseDoneSound?.play()
        if phase == .focus { onFocusComplete?() }
        advance()
        // 专注结束 → 自动开休息；休息结束 → 停在专注起点等人点
        if phase != .focus {
            startAfterAdvance()
        } else {
            running = false
            pausedRemaining = nil
            persist()
            onUpdate?()
        }
    }

    /// 推进状态机：专注完成 → 轮次 +1 → （够数进长休，否则短休）；休息完成 → 回专注
    private func advance() {
        if phase == .focus {
            cyclesCompleted += 1
            phase = cyclesCompleted % durations.cycles == 0 ? .long : .short
        } else {
            phase = .focus
            if cyclesCompleted >= durations.cycles { cyclesCompleted = 0 }
        }
    }

    private func startAfterAdvance() {
        running = true
        pausedRemaining = nil
        endDate = Date().addingTimeInterval(duration(of: phase))
        persist()
        schedule()
        onUpdate?()
    }

    // MARK: - 持久化（UserDefaults：阶段/轮次/截止时间，重启接续）

    private enum Keys {
        static let phase = "pomo.phase"
        static let cycles = "pomo.cycles"
        static let running = "pomo.running"
        static let end = "pomo.endDate"
        static let pausedRemaining = "pomo.pausedRemaining"
    }

    private func persist() {
        defaults.set(phase.rawValue, forKey: Keys.phase)
        defaults.set(cyclesCompleted, forKey: Keys.cycles)
        defaults.set(running, forKey: Keys.running)
        if running, let endDate { defaults.set(endDate, forKey: Keys.end) }
        if let pausedRemaining { defaults.set(pausedRemaining, forKey: Keys.pausedRemaining) }
    }

    private func restore() {
        phase = Phase(rawValue: defaults.string(forKey: Keys.phase) ?? "") ?? .focus
        cyclesCompleted = defaults.object(forKey: Keys.cycles) as? Int ?? 0
        running = defaults.bool(forKey: Keys.running)
        let end = defaults.object(forKey: Keys.end) as? Date
        let paused = defaults.object(forKey: Keys.pausedRemaining) as? TimeInterval
        guard running, let end else {
            if let paused { pausedRemaining = paused }
            running = false
            return
        }
        if end > Date() {
            // 走时中途退出的：接着倒计时
            endDate = end
            schedule()
        } else {
            // 离开期间到点的：推进一次（不响），停在下一阶段起点
            advance()
            running = false
            persist()
        }
        onUpdate?()
    }
}
