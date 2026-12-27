import AppKit

@main @MainActor final class Launcher: NSObject, NSApplicationDelegate {
    private let workspace = NSWorkspace.shared
    private let mainID = "local.sr.AgentIsland"
    private var item: NSStatusItem!
    private var opening = false
    private var target: URL {
        Bundle.main.bundleURL.resolvingSymlinksInPath().deletingLastPathComponent()
            .appendingPathComponent("智能体岛.app")
    }

    static func main() {
        let app = NSApplication.shared
        let owner = Launcher()
        app.delegate = owner
        app.setActivationPolicy(.accessory)
        withExtendedLifetime(owner) { app.run() }
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        if let button = item.button {
            button.image = NSImage(systemSymbolName: "play.circle.fill", accessibilityDescription: "启动智能体岛")
            button.toolTip = "启动智能体岛 · 右键打开启动台菜单"
            button.target = self
            button.action = #selector(pressed)
            button.sendAction(on: [.leftMouseUp, .rightMouseUp])
        }
        launch()
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
        launch()
        return true
    }

    @objc private func pressed() {
        guard NSApp.currentEvent?.type == .rightMouseUp, let button = item.button else {
            launch()
            return
        }
        let menu = NSMenu()
        menu.addItem(withTitle: "打开智能体岛", action: #selector(launch), keyEquivalent: "").target = self
        menu.addItem(withTitle: "在访达中显示", action: #selector(reveal), keyEquivalent: "").target = self
        menu.addItem(.separator())
        menu.addItem(withTitle: "退出启动台", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        menu.popUp(positioning: nil, at: .zero, in: button)
    }

    @objc private func reveal() { workspace.activateFileViewerSelecting([target]) }

    @objc private func launch() {
        guard !opening else { return }
        guard Bundle(url: target)?.bundleIdentifier == mainID else {
            report("请将启动台与智能体岛.app 放在同一文件夹，或在项目目录运行 ./build.sh。")
            return
        }
        opening = true
        let config = NSWorkspace.OpenConfiguration()
        config.createsNewApplicationInstance = false
        config.activates = true
        workspace.openApplication(at: target, configuration: config) { _, error in
            Task { @MainActor in
                self.opening = false
                if let error { self.report(error.localizedDescription) }
            }
        }
    }

    private func report(_ message: String) {
        let alert = NSAlert()
        alert.messageText = "未能启动智能体岛"
        alert.informativeText = message
        alert.addButton(withTitle: "好")
        NSApp.activate(ignoringOtherApps: true)
        alert.runModal()
    }
}
