import AppKit
import SwiftUI

final class Panel:NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }
    override func cancelOperation(_ sender:Any?) { if let owner = NSApp.delegate as? IslandApp, owner.store.expanded { owner.store.toggle() } }
}

struct CanvasView:View {
    @ObservedObject var store:Store
    var body:some View {
        IslandRoot(store:store)
            .frame(width:store.canvasExpanded ? IslandSize.width : 286, height:store.canvasExpanded ? 706+store.notch : 34,alignment:.top)
            .scaleEffect(store.scale,anchor:.top)
            .frame(width:(store.canvasExpanded ? IslandSize.width : 286)*store.scale,
                   height:(store.canvasExpanded ? 706+store.notch : 34)*store.scale,alignment:.top)
    }
}

@main @MainActor final class IslandApp:NSObject,NSApplicationDelegate {
    let store = Store()
    var panel: Panel!
    var studio: NSWindow?
    var status:NSStatusItem!
    var clicks:Any?
    var timer:Timer?
    static func main() {
        let app = NSApplication.shared
        let owner = IslandApp()
        if let id = Bundle.main.bundleIdentifier, let other = NSRunningApplication.runningApplications(withBundleIdentifier:id).first(where:{$0.processIdentifier != ProcessInfo.processInfo.processIdentifier}) {
            other.activate(options:[])
            return
        }
        app.delegate = owner
        app.setActivationPolicy(.accessory)
        withExtendedLifetime(owner) { app.run() }
    }

    func applicationDidFinishLaunching(_ notification:Notification) {
        let menus = NSMenu()
        let item = menus.addItem(withTitle:"编辑",action:nil,keyEquivalent:"")
        let edit = NSMenu(title:"编辑")
        for (name,sel,key) in [("撤销","undo:","z"),("剪切","cut:","x"),("复制","copy:","c"),("粘贴","paste:","v"),("全选","selectAll:","a")] {
            edit.addItem(withTitle:name,action:NSSelectorFromString(sel),keyEquivalent:key)
        }
        item.submenu = edit
        NSApp.mainMenu = menus
        status = NSStatusBar.system.statusItem(withLength:NSStatusItem.variableLength)
        status.button?.image = IslandMark.menuImage
        status.button?.toolTip = "智能体岛 · 点击切换，右键打开菜单"
        status.button?.target = self
        status.button?.action = #selector(menuPress)
        status.button?.sendAction(on:[.leftMouseUp,.rightMouseUp])
        panel = Panel(contentRect:NSRect(x:0,y:0,width:612,height:706),styleMask:[.borderless,.nonactivatingPanel],backing:.buffered,defer:false)
        panel.isFloatingPanel = true
        panel.hidesOnDeactivate = false
        panel.isReleasedWhenClosed = false
        panel.level = NSWindow.Level(rawValue:NSWindow.Level.statusBar.rawValue + 1)
        panel.collectionBehavior = [.canJoinAllSpaces,.fullScreenAuxiliary,.stationary,.ignoresCycle]
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.appearance = NSAppearance(named:.darkAqua)
        let host = NSHostingView(rootView:CanvasView(store:store))
        host.sizingOptions = []
        panel.contentView = host
        store.onResize = { [weak self] in self?.position() }
        NotificationCenter.default.addObserver(self,selector:#selector(position),name:NSApplication.didChangeScreenParametersNotification,object:nil)
        clicks = NSEvent.addGlobalMonitorForEvents(matching:[.leftMouseDown,.rightMouseDown]) { [weak self] _ in
            guard let self, self.store.expanded, self.store.page != .settings, !self.store.modal, !self.store.pinned else { return }
            self.store.toggle()
        }
        store.openStudio = { [weak self] path in self?.presentStudio(project:path) }
        store.showIsland = { [weak self] in self?.show() }
        position()
        store.system.start(store:store, panel:panel)
        store.refresh()
        timer = Timer.scheduledTimer(withTimeInterval:30,repeats:true) { [weak self] _ in
            Task { @MainActor in
                guard let self else { return }
                self.store.now = Date()
                if self.store.now.timeIntervalSince(self.store.refreshed) >= 300 { self.store.refresh() }
                else if self.store.now.timeIntervalSince(self.store.localScanDate ?? .distantPast) >= 55 {
                    await self.store.refreshLocal()
                }
            }
        }
    }
    @objc private func showStudio() { presentStudio(project:nil) }

    private func presentStudio(project: String?) {
        if store.expanded { store.setExpanded(false) }
        store.studioProject = project
        if studio == nil {
            let frame = NSScreen.main?.visibleFrame.size ?? CGSize(width:1280, height:800)
            let size = NSSize(width:min(1100,frame.width-36), height:min(770,frame.height-68))
            let window = NSWindow(contentRect:NSRect(origin:.zero,size:size),
                                  styleMask:[.titled,.closable,.miniaturizable,.resizable],
                                  backing:.buffered,defer:false)
            window.isReleasedWhenClosed = false
            window.isOpaque = false
            window.backgroundColor = .clear
            window.title = "智能体岛 · 分析工作台"
            window.appearance = NSAppearance(named:.darkAqua)
            window.contentMinSize = NSSize(width:min(920,size.width),height:min(640,size.height))
            window.center()
            window.setFrameAutosaveName("AgentIslandStudio")
            studio = window
        }
        guard let studio else { return }
        let host = NSHostingView(rootView: StudioContainer14(store:store))
        host.sizingOptions = []
        studio.contentView = host
        if studio.isMiniaturized { studio.deminiaturize(nil) }
        NSApp.activate(ignoringOtherApps:true)
        studio.makeKeyAndOrderFront(nil)
    }

    @objc func position() {
        guard let screen = NSScreen.screens.first else { return }
        let bounds = screen.frame
        let notch = screen.safeAreaInsets.top
        let scale = IslandSize.scale(bounds.size,notch:notch)
        store.notch = notch/scale
        store.scale = store.canvasExpanded ? scale : 1
        store.collapsedInset = (max(notch,bounds.maxY-screen.visibleFrame.maxY)+4)/scale
        let w = store.canvasExpanded ? IslandSize.width*scale : 286
        let h = store.canvasExpanded ? ceil(706*scale + notch) : 34
        let y = bounds.maxY - h - (store.canvasExpanded ? 0 : max(notch,bounds.maxY-screen.visibleFrame.maxY)+4)
        panel.setFrame(NSRect(x:round(bounds.midX-w/2),y:y,width:w,height:h),display:true)
        panel.orderFrontRegardless()
        if store.canvasExpanded { panel.makeKey() } else { panel.resignKey() }
        store.system.refreshVisibility()
    }
    func applicationShouldHandleReopen(_ sender:NSApplication,hasVisibleWindows flag:Bool)->Bool {
        show()
        return true
    }
    @objc func show() { store.setExpanded(true) }
    @objc func prefs() { if store.page != .settings { store.settings() }; show() }
    @objc private func revealApp() {
        NSWorkspace.shared.activateFileViewerSelecting([Bundle.main.bundleURL])
    }
    @objc func menuPress() {
        guard let btn = status.button else { return }
        if NSApp.currentEvent?.type == .rightMouseUp {
            let menu = NSMenu()
            menu.addItem(withTitle:"打开智能体岛",action:#selector(show),keyEquivalent:"").target = self
            menu.addItem(withTitle:"分析工作台",action:#selector(showStudio),keyEquivalent:"").target = self
            menu.addItem(withTitle:"设置",action:#selector(prefs),keyEquivalent:",").target = self
            menu.addItem(withTitle:"在访达中显示",action:#selector(revealApp),keyEquivalent:"").target = self
            menu.addItem(.separator())
            menu.addItem(withTitle:"退出",action:#selector(NSApplication.terminate(_:)),keyEquivalent:"q")
            menu.popUp(positioning:nil,at:NSPoint(x:0,y:btn.bounds.minY),in:btn)
        } else { store.toggle() }
    }
    func applicationShouldTerminate(_ sender:NSApplication) -> NSApplication.TerminateReply {
        timer?.invalidate()
        store.system.stop()
        guard store.busy || store.refreshing else { return .terminateNow }
        store.shutdown()
        Task {
            for _ in 0..<50 where store.busy || store.refreshing { try? await Task.sleep(for:.milliseconds(60)) }
            sender.reply(toApplicationShouldTerminate:true)
        }
        return .terminateLater
    }
}
