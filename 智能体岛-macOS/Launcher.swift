import AppKit

// Keep existing Dock links and desktop aliases working. The main app alone
// owns the status item and handles both a fresh launch and a reopen.
@main @MainActor final class Launcher: NSObject, NSApplicationDelegate {
    static func main() {
        let app = NSApplication.shared
        let owner = Launcher()
        app.delegate = owner
        app.setActivationPolicy(.accessory)
        withExtendedLifetime(owner) { app.run() }
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        let target = Bundle.main.bundleURL.resolvingSymlinksInPath().deletingLastPathComponent()
            .appendingPathComponent("智能体岛.app")
        guard Bundle(url:target)?.bundleIdentifier == "local.sr.AgentIsland" else {
            finish(error:"请将智能体岛启动台和智能体岛.app 放在同一文件夹。")
            return
        }
        let config = NSWorkspace.OpenConfiguration()
        config.createsNewApplicationInstance = false
        config.activates = true
        NSWorkspace.shared.openApplication(at:target, configuration:config) { _, error in
            Task { @MainActor in self.finish(error:error?.localizedDescription) }
        }
    }

    private func finish(error:String?) {
        if let error {
            let alert = NSAlert()
            alert.messageText = "未能启动智能体岛"
            alert.informativeText = error
            alert.addButton(withTitle:"好")
            NSApp.activate(ignoringOtherApps:true)
            alert.runModal()
        }
        NSApp.terminate(nil)
    }
}
