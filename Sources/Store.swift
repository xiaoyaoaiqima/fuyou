import Cocoa

/// 番茄钟节奏（分钟）：25/5 ×4 + 30，可在 config.json 调整
struct PomodoroConfig {
    var focus = 25
    var short = 5
    var long = 30
    var cycles = 4

    static func parse(_ dict: [String: Any]) -> PomodoroConfig {
        var c = PomodoroConfig()
        if let v = dict["focus"] as? Int, (1...120).contains(v) { c.focus = v }
        if let v = dict["short"] as? Int, (1...60).contains(v) { c.short = v }
        if let v = dict["long"] as? Int, (1...120).contains(v) { c.long = v }
        if let v = dict["cycles"] as? Int, (1...12).contains(v) { c.cycles = v }
        return c
    }
}

/// 配置：~/Library/Application Support/Fuyou/config.json，缺项或写错都用默认值。
struct Config {
    var hotkey = "option+p"
    var opacity = 1.0
    var fontSize: CGFloat = 14
    /// true：点浮窗不抢前台应用的激活态（聊天窗口不会失焦）；若输入法在浮窗里行为异常，改成 false。
    var nonActivating = true
    var pomodoro = PomodoroConfig()

    static let defaultJSON = """
    {
      "hotkey": "option+p",
      "opacity": 1.0,
      "fontSize": 14,
      "nonActivating": true,
      "pomodoro": { "focus": 25, "short": 5, "long": 30, "cycles": 4 }
    }
    """

    static func load(from url: URL) -> Config {
        var cfg = Config()
        if let data = try? Data(contentsOf: url),
           let dict = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
            if let v = dict["hotkey"] as? String, !v.isEmpty { cfg.hotkey = v }
            if let v = dict["opacity"] as? Double { cfg.opacity = v }
            if let v = dict["fontSize"] as? Double { cfg.fontSize = CGFloat(v) }
            if let v = dict["nonActivating"] as? Bool { cfg.nonActivating = v }
            if let d = dict["pomodoro"] as? [String: Any] { cfg.pomodoro = PomodoroConfig.parse(d) }
        }
        cfg.opacity = min(max(cfg.opacity, 0.3), 1.0)
        cfg.fontSize = min(max(cfg.fontSize, 10), 32)
        return cfg
    }
}

enum Paths {
    static let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        .appendingPathComponent("Fuyou", isDirectory: true)
    static let config = dir.appendingPathComponent("config.json")
    static let note = dir.appendingPathComponent("note.txt")
    static let cleared = dir.appendingPathComponent("cleared.txt")
}

/// 笔记落盘：每次改动同步写 note.txt，不给丢字留时间窗。
final class NoteStore {
    let noteURL: URL
    let clearedURL: URL

    init(note: URL = Paths.note, cleared: URL = Paths.cleared) {
        noteURL = note
        clearedURL = cleared
    }

    func loadNote() -> String {
        (try? String(contentsOf: noteURL, encoding: .utf8)) ?? ""
    }

    func saveNote(_ text: String) {
        write(text, to: noteURL)
    }

    /// 清空前把旧内容连同时间戳追加到 cleared.txt，误点也能找回。
    func archive(_ text: String) {
        let entry = "\n----- \(ISO8601DateFormatter().string(from: Date())) -----\n\(text)\n"
        write(entry, to: clearedURL, append: true)
    }

    private func write(_ text: String, to url: URL, append: Bool = false) {
        do {
            try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            if append, FileManager.default.fileExists(atPath: url.path) {
                let handle = try FileHandle(forWritingTo: url)
                defer { try? handle.close() }
                try handle.seekToEnd()
                try handle.write(contentsOf: Data(text.utf8))
            } else {
                try text.write(to: url, atomically: true, encoding: .utf8)
            }
        } catch {
            NSLog("蜉蝣：写文件失败 \(error)")
        }
    }
}
