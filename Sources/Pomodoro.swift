import AppKit
import Foundation

/// 番茄钟状态机：专注 → 短休，为一轮；4 轮（可调）为一批。
/// 一批完成就停：不强制任何休息，接下来的时间不受限制；下次点开始 = 新的一批，轮次从头数。
/// 轮次/阶段持久化仅为重启接续；到点提醒：响一声 + chip 变色换文案（零权限零弹窗）。
/// 专注结束自动开短休；短休结束停在专注起点，等人点开始。
final class Pomodoro: NSObject {
    enum Phase: String {
        case focus, short
    }

    struct Durations {
        let focus: TimeInterval
        let short: TimeInterval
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

    /// 这一批（cycles 轮）是否已完成
    var batchDone: Bool {
        cyclesCompleted > 0 && cyclesCompleted % durations.cycles == 0
    }

    var cyclesTotal: Int { durations.cycles }

    func duration(of phase: Phase) -> TimeInterval {
        switch phase {
        case .focus: return durations.focus
        case .short: return durations.short
        }
    }

    // MARK: - 操作

    func toggle() {
        running ? pause() : start()
    }

    func start() {
        guard !running else { return }
        onStart?()
        if batchDone { cyclesCompleted = 0 } // 新的事情：新的一批，轮次从头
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
        guard running, let end = endDate, end.timeIntervalSinceNow <= 0 else { onUpdate?(); return }
        phaseDoneSound?.play()
        if phase == .focus {
            onFocusComplete?()
            cyclesCompleted += 1
        }
        if batchDone {
            // 这一批完成：停下，接下来的时间不受限制
            timer?.invalidate()
            timer = nil
            running = false
            pausedRemaining = nil
            persist()
            onUpdate?()
        } else if phase == .focus {
            // 还有轮次：自动开短休
            phase = .short
            running = true
            endDate = Date().addingTimeInterval(duration(of: phase))
            persist()
            schedule()
            onUpdate?()
        } else {
            // 短休到点：停在专注起点等人点
            timer?.invalidate()
            timer = nil
            running = false
            phase = .focus
            pausedRemaining = nil
            persist()
            onUpdate?()
        }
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
            // 离开期间到点的：按完成处理（不响、不自动开下一阶段）
            if phase == .focus {
                cyclesCompleted += 1
                if cyclesCompleted < durations.cycles { phase = .short }
            } else {
                phase = .focus
            }
            running = false
            persist()
        }
        onUpdate?()
    }
}
