import AppKit
import SwiftUI

private struct ControlSlot: NSViewRepresentable {
    let control:NSView
    init(_ control:NSView) { self.control = control }
    func makeNSView(context:Context)->NSView { control }
    func updateNSView(_ view:NSView,context:Context) {}
    func sizeThatFits(_ proposal:ProposedViewSize,nsView:NSView,context:Context)->CGSize? {
        CGSize(width:proposal.width ?? 300,height:proposal.height ?? 28)
    }
}


final class SettingsWindowController: NSWindowController, NSTextFieldDelegate {
    private var keyOrigin = ""
    func controlTextDidChange(_ notification: Notification) {
        let address = baseURLField.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
        guard Prefs.originKey(address) != keyOrigin else { return }
        keyOrigin = Prefs.originKey(address)
        apiKeyField.stringValue = prefs.key(forBaseURL: address)
        applyProviderTraits()
    }
    override func showWindow(_ sender: Any?) {
        if window?.isVisible != true { load() }
        super.showWindow(sender)
    }
    private let prefs = Prefs.shared
    private let providerPopup = NSPopUpButton()
    private let baseURLField = NSTextField()
    private let modelCombo = NSComboBox()
    private let apiKeyField = NSSecureTextField()
    private let keyHintLabel = NSTextField(labelWithString: "")
    private let visionSwitch = NSButton(checkboxWithTitle: "把框选的图表/公式图片发给模型（需模型支持视觉）", target: nil, action: nil)
    private let statusLabel = NSTextField(labelWithString: "")
    private let client = LLMClient()
    private lazy var startLocal = NSButton(title: "启动本机服务", target: self, action: #selector(startServer))

    @objc private func startServer() {
        let task = Process()
        task.executableURL = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".lmstudio/bin/lms")
        task.arguments = ["server", "start", "--bind", "127.0.0.1", "--port", "1234"]
        task.standardOutput = FileHandle.nullDevice
        task.standardError = FileHandle.nullDevice
        task.terminationHandler = { [weak self] process in
            DispatchQueue.main.async {
                self?.startLocal.isEnabled = true
                self?.statusLabel.stringValue = process.terminationStatus == 0 ? "本机服务已启动，可测试翻译并保存。" : "请在 LM Studio 的 Developer 页检查服务状态。"
            }
        }
        do {
            try task.run()
            startLocal.isEnabled = false
            statusLabel.stringValue = "正在启动 LM Studio…"
        } catch { statusLabel.stringValue = "请打开 LM Studio → Developer → Start Server" }
    }
    private var currentProviderID = "deepseek"

    var onSave: (() -> Void)?

    convenience init() {
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 590, height: 548),
                              styleMask: [.titled, .closable, .fullSizeContentView],
                              backing: .buffered,
                              defer: false)
        window.titleVisibility = .hidden
        window.titlebarAppearsTransparent = true
        window.title = "Foliara · 模型设置"
        window.isReleasedWhenClosed = false
        window.center()
        self.init(window: window)
        build()
        load()
    }

    private func build() {
        guard let window else { return }
        for provider in LLMProviders.all {
            providerPopup.addItem(withTitle: provider.name)
            providerPopup.lastItem?.representedObject = provider.id
        }
        providerPopup.target = self
        providerPopup.action = #selector(providerChanged)

        baseURLField.delegate = self
        baseURLField.placeholderString = "https://api.deepseek.com"
        baseURLField.font = Theme.mono(11.5)
        modelCombo.font = Theme.mono(11.5)
        modelCombo.isEditable = true
        modelCombo.completes = true
        modelCombo.numberOfVisibleItems = 6
        apiKeyField.font = Theme.mono(11.5)

        for field in [baseURLField,apiKeyField] as [NSTextField] {
            field.isBordered = false
            field.drawsBackground = false
            field.focusRingType = .none
            field.font = Theme.text(14)
        }
        modelCombo.font = Theme.text(14)
        modelCombo.isBordered = false
        modelCombo.drawsBackground = false
        providerPopup.contentTintColor = Folio.accent
        providerPopup.isBordered = false
        apiKeyField.placeholderString = "输入此地址的密钥"
        keyHintLabel.font = Theme.text(12)
        keyHintLabel.textColor = .secondaryLabelColor
        keyHintLabel.lineBreakMode = .byWordWrapping
        keyHintLabel.maximumNumberOfLines = 2
        visionSwitch.font = Theme.text(13)
        statusLabel.font = Theme.text(13)
        statusLabel.lineBreakMode = .byWordWrapping
        statusLabel.maximumNumberOfLines = 2
        startLocal.isBordered = false
        startLocal.toolTip = "仅监听 127.0.0.1:1234。可在 LM Studio 停止。"
        let panel = ZStack {
            StudySky()
            SwiftUI.VStack(alignment:.leading,spacing:15) {
                HStack {
                    Text("模型设置").font(.system(size:27,weight:.bold))
                    Spacer()
                    Button { [weak self] in self?.save() } label:{
                        Label("保存",systemImage:"checkmark").font(.headline).padding(.horizontal,19).frame(height:40).background(Color(nsColor:Folio.glow),in:Capsule()).foregroundStyle(.black)
                    }.keyboardShortcut(.defaultAction)
                }
                SwiftUI.VStack(spacing:0) {
                    setting("模型服务","server.rack",providerPopup)
                    Divider()
                    setting("模型名称","cpu",modelCombo)
                    Divider()
                    setting("接口地址","link",baseURLField)
                    Divider()
                    setting("API Key","key",apiKeyField)
                }.padding(.horizontal,20).padding(.vertical,6).frost(24)
                ControlSlot(keyHintLabel).frame(height:32).padding(.horizontal,12)
                ControlSlot(visionSwitch).frame(height:28).padding(12).frost(18)
                ControlSlot(statusLabel).frame(height:34)
                HStack {
                    ControlSlot(startLocal).frame(width:120,height:32)
                    Spacer()
                    Button { [weak self] in self?.test() } label:{
                        Label("测试翻译",systemImage:"waveform.path.ecg").padding(.horizontal,18).frame(height:42)
                    }.floatingGlass()
                }
            }.padding(.horizontal,30).padding(.top,24)
        }.buttonStyle(.plain).frame(width:590,height:548).ignoresSafeArea()
        let host = NSHostingView(rootView:panel)
        host.sizingOptions = []
        window.contentView = host
        window.setFrame(NSRect(origin:window.frame.origin,size:NSSize(width:590,height:548)),display:false)
    }

    private func setting(_ name:String,_ symbol:String,_ control:NSView)->some View {
        HStack(spacing:10) {
            Image(systemName:symbol).frame(width:24).foregroundStyle(Color(nsColor:Folio.accent))
            Text(name).font(.system(size:14,weight:.medium)).frame(width:82,alignment:.leading)
            ControlSlot(control).frame(height:24)
        }.frame(height:48)
    }

    private func load() {
        currentProviderID = prefs.externalProvider
        selectProvider(currentProviderID, fillFields: true)
        if let saved = prefs.savedConfig(currentProviderID) {
            baseURLField.stringValue = saved.baseURL
            modelCombo.stringValue = saved.model
        } else if currentProviderID == "deepseek" {
            // Existing installs kept the DeepSeek endpoint and model here.
            baseURLField.stringValue = prefs.externalURL
            modelCombo.stringValue = prefs.externalModel
        }
        keyOrigin=Prefs.originKey(baseURLField.stringValue)
        apiKeyField.stringValue = prefs.key(forBaseURL: baseURLField.stringValue)
        visionSwitch.state = prefs.visionEnabled ? .on : .off
        applyProviderTraits()
        statusLabel.stringValue = prefs.basic || prefs.managed ? "保存后切换至自选模型。其他模式在 Foliara → 运行模式。":""
    }

    private func selectProvider(_ id: String, fillFields: Bool) {
        guard let index = LLMProviders.all.firstIndex(where: { $0.id == id }) else { return }
        providerPopup.selectItem(at: index)
        currentProviderID = id
        let provider = LLMProviders.all[index]
        keyHintLabel.stringValue = "· " + provider.keyHint
        modelCombo.removeAllItems()
        modelCombo.addItems(withObjectValues: provider.models)
        if fillFields {
            if let saved = prefs.savedConfig(id) {
                baseURLField.stringValue = saved.baseURL
                modelCombo.stringValue = saved.model
            } else {
                if !provider.baseURL.isEmpty { baseURLField.stringValue = provider.baseURL }
                if let first = provider.models.first { modelCombo.stringValue = first }
            }
            apiKeyField.stringValue = prefs.key(forBaseURL: baseURLField.stringValue)
        }
        applyProviderTraits()
    }

    private func applyProviderTraits() {
        keyOrigin = Prefs.originKey(baseURLField.stringValue.trimmingCharacters(in: .whitespacesAndNewlines))
        let provider = LLMProviders.provider(currentProviderID)
        startLocal.isHidden = currentProviderID != "lmstudio" || keyOrigin != "http://127.0.0.1:1234"
        visionSwitch.isEnabled = provider.supportsVision
        if !provider.supportsVision { visionSwitch.state = .off }
        apiKeyField.isEnabled = true
        let saved = !prefs.key(forBaseURL: baseURLField.stringValue).isEmpty
        keyHintLabel.stringValue = provider.isLocal ? provider.keyHint : "· " + provider.keyHint + (saved ? " · 当前地址已保存 Key" : " · 当前地址还没有 Key，不会复用其他地址")
    }

    @objc private func providerChanged() {
        client.cancel()
        currentProviderID = providerPopup.selectedItem?.representedObject as? String ?? "deepseek"
        selectProvider(currentProviderID, fillFields: true)
        statusLabel.stringValue = ""
    }

    @objc private func save() {
        let provider = LLMProviders.provider(currentProviderID)
        let base = baseURLField.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
        guard base != Prefs.managedURL,let url = URL(string: base), ["http", "https"].contains(url.scheme), url.host != nil, Prefs.originKey(base) == keyOrigin else {
            statusLabel.stringValue = "请填写完整的接口地址"
            return
        }
        prefs.launchMode="external"
        prefs.providerID = provider.id
        prefs.baseURL = base
        prefs.model = modelCombo.stringValue.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            ? (provider.models.first ?? "deepseek-chat")
            : modelCombo.stringValue
        prefs.saveConfig(provider.id, baseURL: prefs.baseURL, model: prefs.model)
        prefs.setKey(apiKeyField.stringValue, forBaseURL: prefs.baseURL)
        prefs.visionEnabled = provider.supportsVision && visionSwitch.state == .on
        statusLabel.stringValue = "已保存 ✓"
        statusLabel.textColor = .systemGreen
        onSave?()
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.6) { [weak self] in
            self?.statusLabel.stringValue = ""
            self?.statusLabel.textColor = .secondaryLabelColor
        }
    }

    @objc private func test() {
        statusLabel.textColor = .secondaryLabelColor
        statusLabel.stringValue = "正在测试流式翻译…"
        let base = baseURLField.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !base.isEmpty, Prefs.originKey(base) == keyOrigin else { statusLabel.stringValue = "请检查接口地址"; return }
        let model = modelCombo.stringValue.isEmpty ? (LLMProviders.provider(currentProviderID).models.first ?? "") : modelCombo.stringValue
        client.test(apiKey: apiKeyField.stringValue, baseURL: base, model: model) { [weak self] result in
            self?.statusLabel.stringValue = result
            self?.statusLabel.textColor = result.contains("✓") ? .systemGreen : .systemOrange
        }
    }

    @objc private func closeWindow() {
        window?.orderOut(nil)
    }
}
