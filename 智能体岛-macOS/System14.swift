import SwiftUI
import AppKit
import ServiceManagement
import Carbon.HIToolbox

// Only a single registered chord reaches this handler. No keyboard event tap.
private let islandHotKey = EventHotKeyID(signature: 0x4149534C, id: 1)
private let handleIslandKey: EventHandlerUPP = { _, event, pointer in
    var key = EventHotKeyID()
    guard let event, let pointer,
          GetEventParameter(event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID),
                            nil, MemoryLayout<EventHotKeyID>.size, nil, &key) == noErr,
          key.signature == islandHotKey.signature, key.id == islandHotKey.id
    else { return OSStatus(eventNotHandledErr) }
    MainActor.assumeIsolated {
        Unmanaged<System14>.fromOpaque(pointer).takeUnretainedValue().toggleIsland()
    }
    return noErr
}

@MainActor final class System14: ObservableObject {
    private weak var store: Store?
    private weak var panel: NSPanel?
    private var widget: NSPanel?
    private var presentation: NSKeyValueObservation?
    private var keyRef: EventHotKeyRef?
    private var handler: EventHandlerRef?
    private var updateTask: Task<Void,Never>?
    private var hiddenForFullscreen = false
    private let defaults = UserDefaults.standard

    @Published private(set) var shortcut = false
    @Published private(set) var desktop = false
    @Published private(set) var hideFullscreen = false
    @Published private(set) var login: SMAppService.Status = .notRegistered
    @Published private(set) var loginMessage = ""
    @Published private(set) var keyMessage = ""
    @Published private(set) var checking = false
    @Published private(set) var versionMessage = ""
    @Published private(set) var hasUpdate = false
    let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "—"

    func start(store: Store, panel: NSPanel) {
        guard self.panel == nil, !store.testing else { return }
        self.store = store
        self.panel = panel
        hideFullscreen = defaults.bool(forKey: "islandHideFullscreen")
        presentation = NSApp.observe(\.currentSystemPresentationOptions, options: [.new]) { [weak self] _,_ in
            Task { @MainActor in self?.refreshVisibility() }
        }
        if defaults.bool(forKey: "islandShortcut") { setShortcut(true) }
        if defaults.bool(forKey: "islandDesktop") { setDesktop(true) }
        refreshVisibility()
    }

    func stop() {
        presentation?.invalidate()
        presentation = nil
        removeKey()
        shortcut = false
        updateTask?.cancel()
        widget?.close()
        widget = nil
        desktop = false
        panel = nil
        store = nil
    }

    func setHideFullscreen(_ enabled: Bool) {
        hideFullscreen = enabled
        defaults.set(enabled, forKey: "islandHideFullscreen")
        refreshVisibility()
    }

    func refreshVisibility() {
        guard let panel else { return }
        if hideFullscreen && NSApp.currentSystemPresentationOptions.contains(.fullScreen) && store?.modal != true {
            hiddenForFullscreen = true
            if panel.isVisible { panel.orderOut(nil) }
            widget?.orderOut(nil)
        } else if hiddenForFullscreen {
            hiddenForFullscreen = false
            panel.orderFrontRegardless()
            widget?.orderFrontRegardless()
        }
    }

    fileprivate func toggleIsland() {
        guard let store, !store.modal else { return }
        if hiddenForFullscreen { store.openStudio(nil) }
        else { store.toggle() }
    }

    private func removeKey() {
        if let keyRef { UnregisterEventHotKey(keyRef) }
        if let handler { RemoveEventHandler(handler) }
        keyRef = nil
        handler = nil
    }

    func setShortcut(_ enabled: Bool) {
        removeKey()
        keyMessage = ""
        shortcut = false
        if enabled {
            let target = GetApplicationEventTarget()
            var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
            guard InstallEventHandler(target, handleIslandKey, 1, &spec,
                                      Unmanaged.passUnretained(self).toOpaque(), &handler) == noErr,
                  RegisterEventHotKey(UInt32(kVK_ANSI_I), UInt32(cmdKey | optionKey),
                                      islandHotKey, target, 0, &keyRef) == noErr else {
                removeKey()
                keyMessage = "⌥⌘I 注册失败，请检查其他应用是否已占用此快捷键。"
                return
            }
            shortcut = true
        }
        defaults.set(enabled, forKey: "islandShortcut")
    }

    func setDesktop(_ enabled: Bool) {
        guard let store, desktop != enabled else { return }
        if enabled {
            let size = NSSize(width: 298, height: 164)
            let box = NSPanel(contentRect: NSRect(origin:.zero, size:size),
                              styleMask: [.borderless,.nonactivatingPanel], backing:.buffered, defer:false)
            box.isReleasedWhenClosed = false
            box.hidesOnDeactivate = false
            box.isOpaque = false
            box.backgroundColor = .clear
            box.hasShadow = true
            box.collectionBehavior = [.canJoinAllSpaces,.stationary,.ignoresCycle,.fullScreenNone]
            box.level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.desktopIconWindow)) + 1)
            box.appearance = NSAppearance(named:.darkAqua)
            box.contentView = NSHostingView(rootView: DesktopUsage14(store:store))
            let name = "AgentIslandUsage14"
            if !box.setFrameUsingName(name) || !NSScreen.screens.contains(where: { $0.visibleFrame.intersects(box.frame) }) {
                if let area = NSScreen.screens.first?.visibleFrame {
                    box.setFrameOrigin(.init(x:area.maxX-size.width-22, y:area.maxY-size.height-22))
                }
            }
            box.setFrameAutosaveName(name)
            widget = box
            box.orderFrontRegardless()
            refreshVisibility()
        } else {
            widget?.close()
            widget = nil
        }
        desktop = enabled
        defaults.set(enabled, forKey: "islandDesktop")
    }

    func readLogin() { login = SMAppService.mainApp.status }
    func setLogin(_ enabled: Bool) {
        loginMessage = ""
        do {
            if enabled { try SMAppService.mainApp.register() }
            else { try SMAppService.mainApp.unregister() }
        } catch {
            loginMessage = "无法修改登录项。请将应用安装到「应用程序」后重试。"
        }
        readLogin()
    }

    nonisolated static func releaseVersion(_ data: Data) throws -> String {
        guard data.count <= 65536,
              let plist = try PropertyListSerialization.propertyList(from:data, format:nil) as? [String:Any],
              plist["CFBundleIdentifier"] as? String == "local.sr.AgentIsland",
              let version = plist["CFBundleShortVersionString"] as? String,
              version.range(of: #"^[0-9]{1,6}(\.[0-9]{1,6}){1,2}$"#, options:.regularExpression) != nil
        else { throw URLError(.cannotParseResponse) }
        return version
    }

    func checkUpdate() {
        guard !checking, let url = URL(string:"https://raw.githubusercontent.com/Srain-1/MyProjects/main/智能体岛-macOS/Info.plist") else { return }
        checking = true
        hasUpdate = false
        versionMessage = "正在查询 GitHub…"
        updateTask = Task { [weak self] in
            guard let self else { return }
            defer { checking = false }
            do {
                let request = URLRequest(url:url, cachePolicy:.reloadIgnoringLocalCacheData, timeoutInterval:12)
                let (data,response) = try await URLSession.shared.data(for:request)
                guard response.url?.host == url.host, response.url?.scheme == "https",
                      (response as? HTTPURLResponse)?.statusCode == 200 else { throw URLError(.badServerResponse) }
                let remote = try Self.releaseVersion(data)
                hasUpdate = remote.compare(version, options:.numeric) == .orderedDescending
                versionMessage = hasUpdate ? "主分支已有 v\(remote)" : "主分支 v\(remote)，当前版本无需更新。"
            } catch {
                versionMessage = "无法读取 GitHub 版本，请稍后重试。"
            }
        }
    }
}

struct SystemPreferences14: View {
    @ObservedObject var system: System14
    var body: some View {
        VStack(alignment:.leading,spacing:12) {
            Text("系统与桌面").font(.headline)
            Toggle("桌面小组件",isOn:Binding(get:{system.desktop},set:system.setDesktop))
            Text("拖动调整位置，双击打开分析。小组件随智能体岛退出。")
                .font(.callout).foregroundStyle(.secondary)
            Toggle("全局快捷键　⌥⌘I",isOn:Binding(get:{system.shortcut},set:system.setShortcut))
            if !system.keyMessage.isEmpty { Text(system.keyMessage).foregroundStyle(.orange) }
            Toggle("全屏时隐藏灵动岛和小组件",isOn:Binding(get:{system.hideFullscreen},set:system.setHideFullscreen))
            Toggle("登录时启动智能体岛",isOn:Binding(get:{system.login == .enabled || system.login == .requiresApproval},set:system.setLogin))
            if system.login == .requiresApproval {
                Button("在系统设置中允许登录项") { SMAppService.openSystemSettingsLoginItems() }
                    .foregroundStyle(.cyan)
            }
            if !system.loginMessage.isEmpty { Text(system.loginMessage).foregroundStyle(.orange) }
            Divider()
            HStack {
                Text("智能体岛 v" + system.version)
                Spacer()
                if system.hasUpdate, let url = URL(string:"https://github.com/Srain-1/MyProjects/tree/main/智能体岛-macOS/releases") {
                    Link("查看安装包", destination:url).foregroundStyle(.cyan)
                }
                Button("检查更新") { system.checkUpdate() }.disabled(system.checking)
                    .buttonStyle(.bordered).controlSize(.small)
            }
            Text(system.versionMessage.isEmpty ? "仅在点击时查询 GitHub 主分支版本，不会自动安装。" : system.versionMessage)
                .font(.callout).foregroundStyle(.secondary)
        }
        .toggleStyle(.switch).tint(.green).frame(maxWidth:.infinity,alignment:.leading).padding(16).islandCard()
        .onAppear { system.readLogin() }
        .onReceive(NotificationCenter.default.publisher(for:NSApplication.didBecomeActiveNotification)) { _ in system.readLogin() }
    }
}

private struct DesktopUsage14: View {
    @ObservedObject var store: Store
    var body: some View {
        let today = Summary(store.usageRecords,days:1,now:store.now)
        VStack(spacing:12) {
            HStack {
                Image(nsImage:IslandMark.brandImage).accessibilityHidden(true)
                Text("Codex 剩余额度").font(.headline)
                Spacer()
                Text(store.now,style:.time).foregroundStyle(.secondary)
            }
            HStack(spacing:16) {
                meter("5 小时",store.fiveHour)
                meter("每周",store.weekly)
            }
            Divider()
            HStack(spacing:10) {
                figure("今日调用",today.count.formatted())
                figure("Token",today.tokenLabel())
                figure("估算费用",today.costLabel)
            }
        }
        .font(.system(size:12)).monospacedDigit().foregroundStyle(.white)
        .padding(17).frame(width:298,height:164)
        .background { IslandGlass() }
        .clipShape(RoundedRectangle(cornerRadius:22))
        .overlay(RoundedRectangle(cornerRadius:22).strokeBorder(.white.opacity(0.20)))
        .overlay { DragSurface14 { store.openStudio(nil) } }
        .preferredColorScheme(.dark)
        .accessibilityElement(children:.combine)
        .accessibilityAction { store.openStudio(nil) }
    }
    private func meter(_ label:String,_ value:QuotaWindow?) -> some View {
        VStack(spacing:6) {
            HStack {
                Text(label)
                Spacer()
                Text(value.map { "\($0.remaining)%" } ?? "—").font(.system(size:17,weight:.semibold))
            }
            ProgressView(value:Double(value?.remaining ?? 0),total:100)
                .tint(QuotaLevel(remaining:value?.remaining ?? 0,warningThreshold:store.warningThreshold).color)
        }
    }
    private func figure(_ name:String,_ value:String) -> some View {
        VStack(alignment:.leading,spacing:4) {
            Text(name).foregroundStyle(.secondary)
            Text(value).font(.system(size:15,weight:.semibold)).lineLimit(1).minimumScaleFactor(0.65)
        }.frame(maxWidth:.infinity,alignment:.leading)
    }
}

private struct DragSurface14: NSViewRepresentable {
    let open: ()->Void
    final class Surface: NSView {
        var open: ()->Void = {}
        override func acceptsFirstMouse(for event:NSEvent?) -> Bool { true }
        override func mouseDown(with event:NSEvent) {
            if event.clickCount == 2 { open() }
            else { window?.performDrag(with:event) }
        }
    }
    func makeNSView(context:Context) -> Surface { Surface() }
    func updateNSView(_ view:Surface,context:Context) { view.open = open }
}
