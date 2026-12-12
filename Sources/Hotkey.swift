import Carbon.HIToolbox

/// 全局快捷键：把 "option+shift+space" 这类写法翻成 Carbon 虚拟键码 + 修饰键位。
struct Hotkey: Equatable {
    let keyCode: UInt32
    let modifiers: UInt32
    let display: String

    init?(_ text: String) {
        var mods: UInt32 = 0
        var key: UInt32?
        for raw in text.lowercased().split(separator: "+") {
            let token = raw.trimmingCharacters(in: .whitespaces)
            switch token {
            case "cmd", "command", "⌘": mods |= UInt32(cmdKey)
            case "ctrl", "control", "⌃": mods |= UInt32(controlKey)
            case "opt", "option", "alt", "⌥": mods |= UInt32(optionKey)
            case "shift", "⇧": mods |= UInt32(shiftKey)
            default:
                // 只允许一个主键，"a+b" 这种写法直接判非法
                guard key == nil, let code = Self.keyCodes[token] else { return nil }
                key = UInt32(code)
            }
        }
        guard let key else { return nil }
        keyCode = key
        modifiers = mods
        // 显示串按系统菜单的惯例排序：⌃⌥⇧⌘
        var symbols = ""
        for (flag, symbol) in [(controlKey, "⌃"), (optionKey, "⌥"), (shiftKey, "⇧"), (cmdKey, "⌘")] where mods & UInt32(flag) != 0 {
            symbols += symbol
        }
        display = symbols + Self.displayName(key)
    }

    static let keyCodes: [String: Int] = [
        "a": kVK_ANSI_A, "b": kVK_ANSI_B, "c": kVK_ANSI_C, "d": kVK_ANSI_D, "e": kVK_ANSI_E,
        "f": kVK_ANSI_F, "g": kVK_ANSI_G, "h": kVK_ANSI_H, "i": kVK_ANSI_I, "j": kVK_ANSI_J,
        "k": kVK_ANSI_K, "l": kVK_ANSI_L, "m": kVK_ANSI_M, "n": kVK_ANSI_N, "o": kVK_ANSI_O,
        "p": kVK_ANSI_P, "q": kVK_ANSI_Q, "r": kVK_ANSI_R, "s": kVK_ANSI_S, "t": kVK_ANSI_T,
        "u": kVK_ANSI_U, "v": kVK_ANSI_V, "w": kVK_ANSI_W, "x": kVK_ANSI_X, "y": kVK_ANSI_Y,
        "z": kVK_ANSI_Z,
        "0": kVK_ANSI_0, "1": kVK_ANSI_1, "2": kVK_ANSI_2, "3": kVK_ANSI_3, "4": kVK_ANSI_4,
        "5": kVK_ANSI_5, "6": kVK_ANSI_6, "7": kVK_ANSI_7, "8": kVK_ANSI_8, "9": kVK_ANSI_9,
        "f1": kVK_F1, "f2": kVK_F2, "f3": kVK_F3, "f4": kVK_F4, "f5": kVK_F5, "f6": kVK_F6,
        "f7": kVK_F7, "f8": kVK_F8, "f9": kVK_F9, "f10": kVK_F10, "f11": kVK_F11, "f12": kVK_F12,
        "space": kVK_Space, "tab": kVK_Tab, "return": kVK_Return, "enter": kVK_Return,
        "escape": kVK_Escape, "esc": kVK_Escape, "delete": kVK_Delete, "backspace": kVK_Delete,
        "home": kVK_Home, "end": kVK_End, "pageup": kVK_PageUp, "pagedown": kVK_PageDown,
        "left": kVK_LeftArrow, "right": kVK_RightArrow, "up": kVK_UpArrow, "down": kVK_DownArrow,
        "`": kVK_ANSI_Grave, "-": kVK_ANSI_Minus, "=": kVK_ANSI_Equal, "plus": kVK_ANSI_Equal,
        "[": kVK_ANSI_LeftBracket, "]": kVK_ANSI_RightBracket, "\\": kVK_ANSI_Backslash,
        ";": kVK_ANSI_Semicolon, "'": kVK_ANSI_Quote, ",": kVK_ANSI_Comma, ".": kVK_ANSI_Period,
        "/": kVK_ANSI_Slash,
    ]

    private static let names: [Int: String] = [
        kVK_Space: "Space", kVK_Tab: "Tab", kVK_Return: "↩", kVK_Escape: "Esc", kVK_Delete: "⌫",
        kVK_Home: "Home", kVK_End: "End", kVK_PageUp: "PageUp", kVK_PageDown: "PageDown",
        kVK_LeftArrow: "←", kVK_RightArrow: "→", kVK_UpArrow: "↑", kVK_DownArrow: "↓",
        kVK_ANSI_Grave: "`", kVK_ANSI_Minus: "-", kVK_ANSI_Equal: "=", kVK_ANSI_LeftBracket: "[",
        kVK_ANSI_RightBracket: "]", kVK_ANSI_Backslash: "\\", kVK_ANSI_Semicolon: ";",
        kVK_ANSI_Quote: "'", kVK_ANSI_Comma: ",", kVK_ANSI_Period: ".", kVK_ANSI_Slash: "/",
    ]

    private static func displayName(_ code: UInt32) -> String {
        if let name = names[Int(code)] { return name }
        return keyCodes.first { $0.value == Int(code) }?.key.uppercased() ?? "键\(code)"
    }
}

/// Carbon 全局热键：不依赖"辅助功能"权限，在任何应用前台时都能收到。
///
/// 注意：别的应用注册了同一个组合时，这里**不会**报错——实测另一个进程注册同一组合照样返回成功
/// （-9878 只在同一个进程内重复注册时出现）。所以跨应用的快捷键冲突检测不了，按了没反应时只能换组合排查。
final class HotkeyCenter {
    private let signature: OSType = 0x46524E54 // 'FRNT'
    private var handler: EventHandlerRef?
    private var registration: EventHotKeyRef?
    private(set) var current: Hotkey?
    var onPress: () -> Void = {}

    init() {
        var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(GetApplicationEventTarget(), { _, _, userData in
            // 这里只跑在主线程；只注册了一个热键，收到的就是我自己的
            Unmanaged<HotkeyCenter>.fromOpaque(userData!).takeUnretainedValue().onPress()
            return noErr
        }, 1, &spec, Unmanaged.passUnretained(self).toOpaque(), &handler)
    }

    /// 返回 nil 表示注册成功；否则返回失败原因。注册成功不代表没和别的应用撞快捷键（见类注释）。
    func register(_ hotkey: Hotkey) -> String? {
        unregister()
        current = hotkey
        let id = EventHotKeyID(signature: signature, id: 1)
        let status = RegisterEventHotKey(hotkey.keyCode, hotkey.modifiers, id,
                                         GetApplicationEventTarget(), 0, &registration)
        switch Int(status) {
        case Int(noErr):
            return nil
        case Int(eventHotKeyExistsErr):
            return "快捷键 \(hotkey.display) 在本应用内被重复注册"
        default:
            return "注册快捷键 \(hotkey.display) 失败（OSStatus \(status)）"
        }
    }

    func unregister() {
        if let registration { UnregisterEventHotKey(registration) }
        registration = nil
    }
}
