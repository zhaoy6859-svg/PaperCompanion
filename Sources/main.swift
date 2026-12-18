import AppKit
import PDFKit

enum Debug {
    static let enabled = ProcessInfo.processInfo.environment["PAPER_COMPANION_DEBUG"] == "1"
    static func log(_ message: String) {
        guard enabled else { return }
        let line = "[paper-companion] " + message + "\n"
        FileHandle.standardError.write(line.data(using: .utf8)!)
        if let path = ProcessInfo.processInfo.environment["PAPER_COMPANION_LOG"] {
            let url = URL(fileURLWithPath: path)
            if let handle = try? FileHandle(forWritingTo: url) {
                handle.seekToEndOfFile()
                handle.write(line.data(using: .utf8)!)
                try? handle.close()
            } else {
                try? line.data(using: .utf8)?.write(to: url)
            }
        }
    }
}

// MARK: - App delegate

final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private var welcome:Welcome?
    private var pendingOpen: URL?
    private var mainWindow: MainWindowController!
    private var settingsWindow: SettingsWindowController?
    private var shelfMenu: NSMenu?

    func applicationWillTerminate(_ notification:Notification) { welcome?.cancel();LocalInference.shared.shutdown();mainWindow?.flushNotes() }

    func applicationDidFinishLaunching(_ notification: Notification) {
        if ProcessInfo.processInfo.environment["PAPER_COMPANION_PREFS_SUITE"] == nil {
            let previous = (UserDefaults.standard.persistentDomain(forName: "com.papercompanion.app") ?? [:])
                .merging(UserDefaults.standard.persistentDomain(forName:"com.papercompanion.studio") ?? [:]) { _, newer in newer }
                .merging(UserDefaults.standard.persistentDomain(forName:"com.papercompanion.folio") ?? [:]) { _, newer in newer }
            let keys = ["providerID", "model", "baseURL", "providerConfigs", "translationLanguage", "translationPrompt", "visionEnabled", "reasoningEffort","Literature.ZoteroData","answerDetail","navigatorVisible"]
            UserDefaults.standard.register(defaults: previous.filter { keys.contains($0.key) })
        }
        Store.prepare()
        if CommandLine.arguments.contains("--snapshot") || CommandLine.arguments.contains("--frames") {
            enterLibrary()
        } else {
            let startupMenu=NSMenu()
            let item=NSMenuItem()
            item.submenu=NSMenu()
            item.submenu?.addItem(withTitle:"退出 Foliara",action:#selector(NSApplication.terminate(_:)),keyEquivalent:"q")
            startupMenu.addItem(item);NSApp.mainMenu=startupMenu
            showWelcome()
        }
    }

    @MainActor @objc private func showWelcome(){
        if let welcome {welcome.front();return}
        let controller=Welcome()
        welcome=controller
        controller.show(startup:mainWindow==nil){[weak self] mode in
            guard let self else{return}
            self.welcome=nil
            if mode=="cancel" {return}
            if mode != "continue" {Prefs.shared.launchMode=mode}
            if !Prefs.shared.managed {LocalInference.shared.shutdown()}
            if self.mainWindow==nil {self.enterLibrary()} else {
                self.mainWindow.settingsDidChange()
                self.mainWindow.keyDidLoad()
                self.mainWindow.showWindow(nil)
            }
            if mode=="external" {self.showSettings()}
        }
    }

    private func enterLibrary(){
        buildMenu()
        var startup = pendingOpen
        if let index = CommandLine.arguments.firstIndex(of: "--doc"), index + 1 < CommandLine.arguments.count {
            startup = URL(fileURLWithPath: CommandLine.arguments[index + 1])
        }
        mainWindow = MainWindowController(startupDocument: startup)
        mainWindow.onOpenSettings = { [weak self] in self?.showSettings() }

        mainWindow.showWindow(nil)
        NSApp.activate(ignoringOtherApps: true)
        Prefs.shared.warmUpKey { [weak self] in
            guard let self else { return }
            self.mainWindow.keyDidLoad()
            self.settingsWindow?.window.map { _ in }
        }



        handleAutomationFlags()
    }

    private func handleAutomationFlags() {
        let arguments = CommandLine.arguments
        if arguments.contains("--focus-composer") {
            UserDefaults.standard.set(8000, forKey: "NSTextInsertionPointBlinkPeriodOn")
            UserDefaults.standard.set(200, forKey: "NSTextInsertionPointBlinkPeriodOff")
        }
        if arguments.contains("--frames") {
            runFrameCapture()
            return
        }
        guard let snapshotIndex = arguments.firstIndex(of: "--snapshot"), snapshotIndex + 1 < arguments.count else {
            return
        }
        let path = arguments[snapshotIndex + 1]

        let tabValue: Int? = {
            guard let tabIndex = arguments.firstIndex(of: "--tab"), tabIndex + 1 < arguments.count else { return nil }
            return Int(arguments[tabIndex + 1])
        }()
        if let selectionIndex = arguments.firstIndex(of: "--selection"), selectionIndex + 1 < arguments.count {
            let text = arguments[selectionIndex + 1]
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.4) { [self] in
                mainWindow.debugSelection(text, page: 0)
            }
        }
        if let regionIndex = arguments.firstIndex(of: "--region"), regionIndex + 1 < arguments.count {
            let spec = arguments[regionIndex + 1]
            let parts = spec.split(separator: ",").compactMap { Double($0) }
            if parts.count == 5 {
                let rect = CGRect(x: parts[1], y: parts[2], width: parts[3], height: parts[4])
                DispatchQueue.main.asyncAfter(deadline: .now() + 1.4) { [self] in
                    mainWindow.debugRegion(page: Int(parts[0]), rect: rect)
                }
            }
        }

        if let pageIndex = arguments.firstIndex(of: "--page"), pageIndex + 1 < arguments.count,
           let page = Int(arguments[pageIndex + 1]) {
            DispatchQueue.main.asyncAfter(deadline: .now() + 2.0) { [self] in
                mainWindow.debugGoToPage(page)
            }
        }

        if let levelIndex = arguments.firstIndex(of: "--level"), levelIndex + 1 < arguments.count,
           let level = Int(arguments[levelIndex + 1]) {
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) { [self] in
                mainWindow.debugChooseLevel(level)
            }
        }
        if arguments.contains("--compare") {
            DispatchQueue.main.asyncAfter(deadline: .now() + 6.0) { [self] in
                mainWindow.debugToggleCompare()
            }
        }
        if arguments.contains("--study") {
            DispatchQueue.main.asyncAfter(deadline: .now() + 2.2) { [self] in
                mainWindow.debugGenerateStudyNotes()
            }
        }
        if arguments.contains("--collapse") {
            DispatchQueue.main.asyncAfter(deadline: .now() + 2.0) { [self] in
                mainWindow.debugToggleSidebar()
            }
        }
        if arguments.contains("--thumbs") {
            DispatchQueue.main.asyncAfter(deadline: .now() + 2.2) { [self] in
                mainWindow.debugShowThumbnails()
            }
        }
        if let findIndex = arguments.firstIndex(of: "--find"), findIndex + 1 < arguments.count {
            let query = arguments[findIndex + 1]
            DispatchQueue.main.asyncAfter(deadline: .now() + 2.2) { [self] in
                mainWindow.debugFind(query)
            }
        }
        if let askIndex = arguments.firstIndex(of: "--ask"), askIndex + 1 < arguments.count {
            let question = arguments[askIndex + 1]
            DispatchQueue.main.asyncAfter(deadline: .now() + (arguments.contains("--level") ? 2.4 : 1.2)) { [self] in
                mainWindow.debugAsk(question)
            }
        }
        if arguments.contains("--focus-page") {
            DispatchQueue.main.asyncAfter(deadline:.now()+1) { [self] in mainWindow.toggleFocusMode() }
        }
        #if STUDIO_TEST
        if let i = arguments.firstIndex(of:"--native-preview"), i+1 < arguments.count {
            DispatchQueue.main.asyncAfter(deadline:.now()+1.1) { [self] in mainWindow.previewRoute(arguments[i+1]) }
        }
        #endif
        if let tabValue {
            DispatchQueue.main.asyncAfter(deadline: .now() + 1) { [self] in mainWindow.debugSelectTab(tabValue) }
        }
        if arguments.contains("--review") { mainWindow.showReview() }
        var delay: Double = 2.0
        if arguments.contains("--ask") || arguments.contains("--selection") { delay = 9.0 }
        if arguments.contains("--region") { delay = 16.0 }
        if let delayIndex = arguments.firstIndex(of: "--delay"), delayIndex + 1 < arguments.count,
           let custom = Double(arguments[delayIndex + 1]) {
            delay = custom
        }
        if arguments.contains("--focus-composer") {
            DispatchQueue.main.asyncAfter(deadline: .now() + max(0.3, delay - 0.35)) { [self] in
                mainWindow.debugFocusComposer()
            }
        }
        Debug.log("snapshot scheduled in \(delay)s -> \(path)")
        if arguments.contains("--settings") {
            showSettings()
        }
        let snapshotTimer = Timer(timeInterval: delay, repeats: false) { [self] _ in
            Debug.log("snapshot timer fired")
            if arguments.contains("--settings") {
                if let view = settingsWindow?.window?.contentView,
                   let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds) {
                    view.cacheDisplay(in: view.bounds, to: rep)
                    if let data = rep.representation(using: .png, properties: [:]) {
                        try? data.write(to: URL(fileURLWithPath: path))
                    }
                }
                exit(0)
            }

            if let pageIndex = arguments.firstIndex(of: "--page"), pageIndex + 1 < arguments.count,
               let page = Int(arguments[pageIndex + 1]) { mainWindow.debugGoToPage(page) }
            RunLoop.main.run(until: Date().addingTimeInterval(0.6))
            if arguments.contains("--snapshot-chat") { mainWindow.snapshotChat(to: path) { exit(0) }; return }
            mainWindow.snapshot(to: path)
            exit(0)
        }
        RunLoop.main.add(snapshotTimer, forMode: .common)
    }

    /// Writes a short PNG sequence for the README GIFs. `--scene` is study, reader, or companion.
    private func runFrameCapture() {
        let arguments = CommandLine.arguments
        guard let index = arguments.firstIndex(of: "--frames"), index + 1 < arguments.count else { return }
        let directory = arguments[index + 1]
        try? FileManager.default.createDirectory(atPath: directory, withIntermediateDirectories: true)
        let scene = arguments.firstIndex(of: "--scene").flatMap { flag -> String? in
            guard flag + 1 < arguments.count else { return nil }
            return arguments[flag + 1]
        } ?? "study"
        struct Shot {
            var at: Double
            var file: String
            var act: () -> Void
        }
        let shots: [Shot]
        switch scene {
        case "reader":
            shots = [
                Shot(at: 2.2, file: "01.png", act: { self.mainWindow.debugSetSidebar(visible: false) }),
                Shot(at: 3.1, file: "02.png", act: {}),
                Shot(at: 3.6, file: "03.png", act: { self.mainWindow.toggleNavigatorFromMenu() }),
                Shot(at: 4.5, file: "04.png", act: {}),
                Shot(at: 5.0, file: "05.png", act: { self.mainWindow.debugFind("坡面径流") }),
                Shot(at: 6.2, file: "06.png", act: {}),
                Shot(at: 6.8, file: "07.png", act: {
                    self.mainWindow.debugEndFind()
                    self.mainWindow.debugShowThumbnails()
                }),
                Shot(at: 7.8, file: "08.png", act: {}),
            ]
        case "companion":
            shots = [
                Shot(at: 2.2, file: "01.png", act: {}),
                Shot(at: 3.2, file: "02.png", act: {}),
                Shot(at: 3.8, file: "03.png", act: { self.mainWindow.debugSelectDetail(detailed: true) }),
                Shot(at: 4.8, file: "04.png", act: {}),
                Shot(at: 5.4, file: "05.png", act: { self.mainWindow.debugSelectDetail(detailed: false) }),
                Shot(at: 6.4, file: "06.png", act: {}),
            ]
        default:
            shots = [
                Shot(at: 0.9, file: "01.png", act: { self.mainWindow.debugSetSidebar(visible: false) }),
                Shot(at: 1.8, file: "02.png", act: {}),
                Shot(at: 2.4, file: "03.png", act: { self.mainWindow.debugSetLibrarySearch("坡") }),
                Shot(at: 3.2, file: "04.png", act: { self.mainWindow.debugSetLibrarySearch("坡面") }),
                Shot(at: 4.3, file: "05.png", act: {}),
                Shot(at: 5.0, file: "06.png", act: { self.mainWindow.debugSetLibrarySearch("") }),
                Shot(at: 5.9, file: "07.png", act: {}),
            ]
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { [self] in
            mainWindow.prepareShowcaseFrame()
        }
        let last = shots.last?.file
        for shot in shots {
            DispatchQueue.main.asyncAfter(deadline: .now() + shot.at) { [self] in
                shot.act()
                mainWindow.window?.contentView?.layoutSubtreeIfNeeded()
                mainWindow.snapshot(to: (directory as NSString).appendingPathComponent(shot.file))
                if shot.file == last { exit(0) }
            }
        }
    }

    // MARK: Menu

    @objc private func toggleMotion(_ sender:NSMenuItem) {
        sender.state = sender.state == .on ? .off:.on
        UserDefaults.standard.set(sender.state == .off,forKey:"FolioStill")
    }

    private func buildMenu() {
        let mainMenu = NSMenu()

        let appItem = NSMenuItem()
        mainMenu.addItem(appItem)
        let appMenu = NSMenu()
        appMenu.addItem(withTitle: "关于 Foliara", action: #selector(NSApplication.orderFrontStandardAboutPanel(_:)), keyEquivalent: "")
        appMenu.addItem(.separator())
        let settings = NSMenuItem(title: "设置…", action: #selector(showSettingsMenu), keyEquivalent: ",")
        settings.target = self
        appMenu.addItem(settings)
        let mode=NSMenuItem(title:"运行模式…",action:#selector(showWelcome),keyEquivalent:"")
        mode.target=self
        appMenu.addItem(mode)
        let motion = NSMenuItem(title:"启用空间动效",action:#selector(toggleMotion(_:)),keyEquivalent:"")
        motion.target=self
        motion.state = UserDefaults.standard.bool(forKey:"FolioStill") ? .off:.on
        appMenu.addItem(motion)
        appMenu.addItem(.separator())
        appMenu.addItem(withTitle: "隐藏 Foliara", action: #selector(NSApplication.hide(_:)), keyEquivalent: "h")
        appMenu.addItem(.separator())
        appMenu.addItem(withTitle: "退出 Foliara", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        appItem.submenu = appMenu

        let fileItem = NSMenuItem()
        mainMenu.addItem(fileItem)
        let fileMenu = NSMenu(title: "文件")
        let open = NSMenuItem(title: "打开论文…", action: #selector(openDocument), keyEquivalent: "o")
        open.target = self
        fileMenu.addItem(open)
        let discover = NSMenuItem(title: "在线查文献…", action: #selector(discoverMenu), keyEquivalent: "f")
        discover.keyEquivalentModifierMask = [.command, .shift]
        discover.target = self
        fileMenu.addItem(discover)
        let review = NSMenuItem(title: "多篇研读…", action: #selector(reviewMenu), keyEquivalent: "m")
        review.keyEquivalentModifierMask = [.command,.shift]
        review.target = self
        fileMenu.addItem(review)
        let library = NSMenuItem(title: "书房", action: #selector(showLibraryMenu), keyEquivalent: "l")
        library.keyEquivalentModifierMask = [.command, .shift]
        library.target = self
        fileMenu.addItem(library)
        let search = NSMenuItem(title:"搜索整个书房…",action:#selector(quickFind),keyEquivalent:"k")
        search.target=self
        fileMenu.addItem(search)
        let addShelf = NSMenuItem(title: "加入书架", action: nil, keyEquivalent: "")
        let shelves = NSMenu(title: "加入书架")
        shelves.delegate = self
        shelfMenu = shelves
        addShelf.submenu = shelves
        fileMenu.addItem(addShelf)
        let importFolder = NSMenuItem(title: "导入文件夹…", action: #selector(importFolderMenu), keyEquivalent: "")
        importFolder.target = self
        fileMenu.addItem(importFolder)
        let zotero = NSMenuItem(title: "同步 Zotero 文献库…", action: #selector(importZoteroMenu), keyEquivalent: "")
        zotero.target = self
        fileMenu.addItem(zotero)
        let attachments = NSMenuItem(title: "导入 Zotero 附件到书房…", action: #selector(importZoteroAttachments), keyEquivalent: "")
        attachments.target = self
        fileMenu.addItem(attachments)
        fileMenu.addItem(withTitle: "关闭窗口", action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
        fileItem.submenu = fileMenu

        let editItem = NSMenuItem()
        mainMenu.addItem(editItem)
        let editMenu = NSMenu(title: "编辑")
        editMenu.addItem(withTitle: "撤销", action: Selector(("undo:")), keyEquivalent: "z")
        editMenu.addItem(withTitle: "重做", action: Selector(("redo:")), keyEquivalent: "Z")
        editMenu.addItem(.separator())
        editMenu.addItem(withTitle: "剪切", action: #selector(NSText.cut(_:)), keyEquivalent: "x")
        editMenu.addItem(withTitle: "拷贝", action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        editMenu.addItem(withTitle: "粘贴", action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        editMenu.addItem(withTitle: "全选", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
        editMenu.addItem(.separator())
        let find = NSMenuItem(title: "查找…", action: #selector(findMenu), keyEquivalent: "f")
        find.target = self
        editMenu.addItem(find)
        let findNext = NSMenuItem(title: "查找下一个", action: #selector(findNextMenu), keyEquivalent: "g")
        findNext.target = self
        editMenu.addItem(findNext)
        let findPrevious = NSMenuItem(title: "查找上一个", action: #selector(findPreviousMenu), keyEquivalent: "G")
        findPrevious.target = self
        editMenu.addItem(findPrevious)
        editItem.submenu = editMenu

        let viewItem = NSMenuItem()
        mainMenu.addItem(viewItem)
        let viewMenu = NSMenu(title: "视图")
        let region = NSMenuItem(title: "框选提问", action: #selector(toggleRegionMenu), keyEquivalent: "r")
        region.keyEquivalentModifierMask = [.command, .shift]
        region.target = self
        let focus = viewMenu.addItem(withTitle:"进入 / 退出专注阅读", action:#selector(focusMode), keyEquivalent:"i")
        focus.keyEquivalentModifierMask = [.command,.shift]
        focus.target = self
        let dark = viewMenu.addItem(withTitle:"深色模式", action:#selector(togglePaper(_:)), keyEquivalent:"")
        dark.target = self
        dark.state = UserDefaults.standard.bool(forKey:"FolioEspresso") ? .on : .off
        viewMenu.addItem(.separator())
        viewMenu.addItem(region)
        let translation = NSMenuItem(title: "对照译文", action: #selector(showTranslationMenu), keyEquivalent: "t")
        translation.keyEquivalentModifierMask = [.command, .shift]
        translation.target = self
        viewMenu.addItem(translation)
        let navigator = NSMenuItem(title: "显示 / 收起目录", action: #selector(toggleNavigatorMenu), keyEquivalent: "d")
        navigator.keyEquivalentModifierMask = [.command, .shift]
        navigator.target = self
        viewMenu.addItem(navigator)
        let sidebar = NSMenuItem(title: "收起 / 展开助手", action: #selector(toggleSidebarMenu), keyEquivalent: "s")
        sidebar.keyEquivalentModifierMask = [.command, .shift]
        sidebar.target = self
        viewMenu.addItem(sidebar)
        viewMenu.addItem(.separator())
        viewMenu.addItem(withTitle: "放大", action: #selector(zoomInMenu), keyEquivalent: "+")
        viewMenu.addItem(withTitle: "缩小", action: #selector(zoomOutMenu), keyEquivalent: "-")
        viewItem.submenu = viewMenu

        let windowItem = NSMenuItem()
        mainMenu.addItem(windowItem)
        let windowMenu = NSMenu(title: "窗口")
        windowMenu.addItem(withTitle: "最小化", action: #selector(NSWindow.performMiniaturize(_:)), keyEquivalent: "m")
        windowMenu.addItem(withTitle: "缩放", action: #selector(NSWindow.performZoom(_:)), keyEquivalent: "")
        windowItem.submenu = windowMenu
        NSApp.windowsMenu = windowMenu

        NSApp.mainMenu = mainMenu
    }

    @objc private func openDocument() {
        mainWindow.pickFile()
    }

    @objc private func quickFind() { mainWindow.quickFind() }
    @objc private func showLibraryMenu() { mainWindow.showLibrary() }
    @objc private func importFolderMenu() { mainWindow.importFolderPanel() }
    @objc private func reviewMenu() { mainWindow.showReview() }
    @objc private func discoverMenu() { mainWindow.discover() }
    @objc private func importZoteroAttachments() { mainWindow.importZoteroAttachments() }
    @objc private func importZoteroMenu() { mainWindow.importZotero() }

    @objc private func toggleShelfItem(_ sender: NSMenuItem) {
        guard let path = mainWindow.currentPaperPath(),
              let id = sender.representedObject as? UUID else { return }
        mainWindow.toggleShelf(path: path, collection: id)
    }

    @objc private func createShelfMenu() {
        mainWindow.promptNewShelf(assignCurrent: mainWindow.currentPaperPath() != nil)
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        guard menu === shelfMenu else { return }
        menu.removeAllItems()
        let path = mainWindow?.currentPaperPath()
        let index = ShelfStore.read()
        let membership = path.map { ShelfStore.membership(path: $0) } ?? []
        if path == nil {
            menu.addItem(withTitle: "先打开一篇论文", action: nil, keyEquivalent: "")
        } else if index.collections.isEmpty {
            menu.addItem(withTitle: "还没有书架", action: nil, keyEquivalent: "")
        }
        for collection in index.collections {
            let item = NSMenuItem(title: collection.name, action: #selector(toggleShelfItem(_:)), keyEquivalent: "")
            item.target = self
            item.state = membership.contains(collection.id) ? .on : .off
            item.representedObject = collection.id
            item.isEnabled = path != nil
            menu.addItem(item)
        }
        menu.addItem(.separator())
        let create = NSMenuItem(title: "新建书架…", action: #selector(createShelfMenu), keyEquivalent: "")
        create.target = self
        menu.addItem(create)
    }

    @objc private func showSettingsMenu() {
        showSettings()
    }

    @objc private func toggleRegionMenu() {
        mainWindow.toggleRegionFromMenu()
    }

    @objc private func showTranslationMenu() {
        mainWindow.showTranslationFromMenu()
    }

    @objc private func findMenu() { mainWindow.findInDocument() }
    @objc private func findNextMenu() { mainWindow.findNextInDocument() }
    @objc private func findPreviousMenu() { mainWindow.findPreviousInDocument() }
    @objc private func toggleNavigatorMenu() { mainWindow.toggleNavigatorFromMenu() }
    @objc private func focusMode() { mainWindow.toggleFocusMode() }
    @objc private func togglePaper(_ item: NSMenuItem) {
        let dark = item.state != .on
        UserDefaults.standard.set(dark, forKey:"FolioEspresso")
        item.state = dark ? .on : .off
        let tones = [Folio.canvas,Folio.page,Folio.well,Folio.hairline,Folio.accent,Folio.accentSoft,Folio.chip,Folio.ink,Folio.secondary]
        let before = tones.map { $0.cgColor }
        NSApp.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
        NSApp.effectiveAppearance.performAsCurrentDrawingAppearance {
            func refresh(_ view: NSView) {
                if let layer = view.layer {
                    if let bg = layer.backgroundColor, let i = before.firstIndex(of:bg) { layer.backgroundColor = tones[i].cgColor }
                    if let border = layer.borderColor, let i = before.firstIndex(of:border) { layer.borderColor = tones[i].cgColor }
                }
                view.needsDisplay = true
                view.subviews.forEach(refresh)
            }
            for window in NSApp.windows { if let root = window.contentView { refresh(root) } }
        }
    }
    @objc private func toggleSidebarMenu() { mainWindow.toggleSidebarFromMenu() }
    @objc private func zoomInMenu() { mainWindow.zoomInFromMenu() }
    @objc private func zoomOutMenu() { mainWindow.zoomOutFromMenu() }

    private func showSettings() {
        if let welcome {MainActor.assumeIsolated {welcome.front()};return}
        if settingsWindow == nil {
            settingsWindow = SettingsWindowController()
            settingsWindow?.onSave = { [weak self] in
                MainActor.assumeIsolated {LocalInference.shared.shutdown()}
                self?.mainWindow.settingsDidChange()
            }
        }
        settingsWindow?.showWindow(nil)
        settingsWindow?.window?.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }

    func application(_ application: NSApplication, open urls: [URL]) {
        guard let url = urls.first(where: { $0.pathExtension.lowercased() == "pdf" }) else { return }
        guard let mainWindow else { pendingOpen = url; return }
        mainWindow.showWindow(nil)
        mainWindow.open(url: url)
    }
}

// MARK: - LaTeX sample (verification)

if let index = CommandLine.arguments.firstIndex(of: "--texsample"), index + 1 < CommandLine.arguments.count {
    let out = URL(fileURLWithPath: CommandLine.arguments[index + 1])
    let sampleFile = CommandLine.arguments.count > index + 2 ? CommandLine.arguments[index + 2] : ""
    let sample: String
    if !sampleFile.isEmpty, let loaded = try? String(contentsOf: URL(fileURLWithPath: sampleFile), encoding: .utf8) {
        sample = loaded
    } else {
    sample = """
    ## 3.1 模型平均估计量

    令 $\\hat{\\theta}_k$ 为第 $k$ 个候选模型的估计量，权重 $w \\in \\mathcal{W}$ 满足 $\\sum_{k=1}^{K} w_k = 1$。模型平均估计量定义为

    $$\\hat{\\theta}(w) = \\sum_{k=1}^{K} w_k \\hat{\\theta}_k, \\qquad \\mathcal{W} = \\left\\{ w \\in [0,1]^K : \\sum_{k=1}^{K} w_k = 1 \\right\\}.$$

    在假设 (A1)–(A3) 下，当 $n \\to \\infty$ 时

    $$\\sqrt{n}\\,(\\hat{\\theta}(w) - \\theta_0) \\xrightarrow{d} N(0, \\Sigma(w)).$$

    其中 $\\Sigma(w)$ 是渐近协方差矩阵，$\\alpha \\le \\beta$ 且 $\\lambda_{\\min} > 0$。

    | 方法 | 权重 | 风险 |
    | --- | --- | --- |
    | 模型平均 | $w_k$ | $R(w)$ |
    | 模型选择 | $1\\{k=\\hat{k}\\}$ | $R(\\hat{k})$ |

    - **一致性**：$\\hat{\\theta}(w)$ 依概率收敛到 $\\theta_0$；
    - 当 $\\Sigma(w)$ 可逆时，$\\hat{\\theta}(w)$ 渐近正态。
    """
    }
    let layoutSource = CommandLine.arguments.count > index + 3 ? CommandLine.arguments[index + 3] : "/tmp/sample.pdf"
    var doc = PaperDoc(path: layoutSource, title: "Frequentist Model Averaging", pages: [], language: .english,
                       needsOCR: false, truncated: false, fullText: "", charCount: 0, captions: [:])
    doc.pages = [PaperPage(index: 0, text: sample)]
    let tex = TranslationTeX.document(doc: doc, pages: [0: sample], language: "简体中文")
    let result = LearningReport.exportSource(tex, to: out)
    print("pdf: " + (result.pdf?.path ?? "nil"))
    print("message: " + result.message)
    exit(result.pdf == nil ? 1 : 0)
}

if let index = CommandLine.arguments.firstIndex(of: "--halves"), index + 2 < CommandLine.arguments.count {
    let pdf = PDFDocument(url: URL(fileURLWithPath: CommandLine.arguments[index + 1]))!
    let prefix = CommandLine.arguments[index + 2]
    let halves = RegionCapture.pageHalves(page: pdf.page(at: 0)!)
    for (i, data) in halves.enumerated() {
        try? data.write(to: URL(fileURLWithPath: prefix + "\(i).jpg"))
        print("half \(i): \(data.count) bytes")
    }
    exit(0)
}

// MARK: - Entry point

let app = NSApplication.shared
app.appearance = NSAppearance(named: UserDefaults.standard.bool(forKey:"FolioEspresso") ? .darkAqua : .aqua)
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.regular)
app.run()
