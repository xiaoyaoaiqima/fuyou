import AppKit
import Foundation

/// 统计：只有累计与今日两组计数器，无时间线无图表。
/// 事件：番茄开始 / 专注完成 / 清空批次 / 归档字数。
/// 今日按本地日期翻转重置；首次初始化会把 cleared.txt 里的历史清空次数与字数补成基线。
final class StatsStore {
    struct Counters: Codable, Equatable {
        var pomodoroStarted = 0
        var pomodoroCompleted = 0
        var clears = 0
        var archivedChars = 0

        mutating func add(_ other: Counters) {
            pomodoroStarted += other.pomodoroStarted
            pomodoroCompleted += other.pomodoroCompleted
            clears += other.clears
            archivedChars += other.archivedChars
        }
    }

    private let defaults: UserDefaults
    private let clearedURL: URL
    private let todayProvider: () -> String
    private(set) var total = Counters()
    private(set) var today = Counters()
    private var todayDate: String

    private enum Keys {
        static let stats = "stats.blob"
        static let seeded = "stats.seeded"
    }

    /// - Parameters:
    ///   - clearedURL: cleared.txt 路径，仅首次初始化时用来补历史基线
    ///   - defaults: 测试可注入隔离域
    ///   - todayProvider: 「今天」的来源，测试注入固定日期来驱动翻日
    init(clearedURL: URL, defaults: UserDefaults = .standard,
         todayProvider: @escaping () -> String = { StatsStore.todayString() }) {
        self.defaults = defaults
        self.clearedURL = clearedURL
        self.todayProvider = todayProvider
        if let data = defaults.data(forKey: Keys.stats),
           let blob = try? JSONDecoder().decode(Blob.self, from: data) {
            total = blob.total
            today = blob.today
            todayDate = blob.date
        } else {
            todayDate = todayProvider()
            seedFromClearedHistory()
            persist()
            return
        }
        rolloverIfNeeded()
    }

    // MARK: - 记录

    func recordPomodoroStart() { bump { $0.pomodoroStarted += 1 } }
    func recordPomodoroComplete() { bump { $0.pomodoroCompleted += 1 } }
    func recordClear(archivedChars: Int) { bump { $0.clears += 1; $0.archivedChars += archivedChars } }

    private func bump(_ mutate: (inout Counters) -> Void) {
        rolloverIfNeeded()
        mutate(&total)
        mutate(&today)
        persist()
    }

    // MARK: - 今日翻转与基线

    private struct Blob: Codable {
        var date: String
        var total: Counters
        var today: Counters
    }

    private static func todayString() -> String {
        let f = DateFormatter()
        f.dateFormat = "yyyy-MM-dd"
        return f.string(from: Date())
    }

    private func rolloverIfNeeded() {
        let now = todayProvider()
        if now != todayDate {
            todayDate = now
            today = Counters()
            persist()
        }
    }

    /// 历史基线：统计上线前已有 1 次清空、若干字在 cleared.txt 里，只补一次
    private func seedFromClearedHistory() {
        guard defaults.object(forKey: Keys.seeded) == nil else { return }
        defaults.set(true, forKey: Keys.seeded)
        guard let text = try? String(contentsOf: clearedURL, encoding: .utf8) else { return }
        let marks = text.components(separatedBy: "----- ").count - 1
        total.clears += marks
        total.archivedChars += text.count
        today.clears += marks
        today.archivedChars += text.count
    }

    private func persist() {
        if let data = try? JSONEncoder().encode(Blob(date: todayDate, total: total, today: today)) {
            defaults.set(data, forKey: Keys.stats)
        }
    }

    /// 与统计窗口行顺序一致：番茄开始 / 专注完成 / 清空批次 / 归档字数
    func rows() -> [(today: Int, total: Int)] {
        [(today.pomodoroStarted, total.pomodoroStarted),
         (today.pomodoroCompleted, total.pomodoroCompleted),
         (today.clears, total.clears),
         (today.archivedChars, total.archivedChars)]
    }
}
