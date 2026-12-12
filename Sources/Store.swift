import Cocoa

/// 配置：~/Library/Application Support/FloatingNote/config.json，缺项或写错都用默认值。
struct Config {
    var hotkey = "option+shift+space"
    var opacity = 0.96
    var fontSize: CGFloat = 14
    /// true：点浮窗不抢前台应用的激活态（聊天窗口不会失焦）；若输入法在浮窗里行为异常，改成 false。
    var nonActivating = true

    static let defaultJSON = """
    {
      "hotkey": "option+shift+space",
      "opacity": 0.96,
      "fontSize": 14,
      "nonActivating": true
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
        }
        cfg.opacity = min(max(cfg.opacity, 0.3), 1.0)
        cfg.fontSize = min(max(cfg.fontSize, 10), 32)
        return cfg
    }
}

enum Paths {
    static let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        .appendingPathComponent("FloatingNote", isDirectory: true)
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
            NSLog("速记浮窗：写文件失败 \(error)")
        }
    }
}
