import Cocoa

// 已有实例在跑时：让它把浮窗亮出来，自己退出，避免两个实例抢同一个全局快捷键。
if NSRunningApplication.runningApplications(withBundleIdentifier: bundleID).count > 1 {
    DistributedNotificationCenter.default().postNotificationName(.floatingNoteShow, object: nil,
                                                                 userInfo: nil, deliverImmediately: true)
    exit(0)
}

let app = NSApplication.shared
app.setActivationPolicy(.accessory) // 无 Dock 图标、不进 ⌘Tab
let delegate = AppDelegate()
app.delegate = delegate
app.run()
