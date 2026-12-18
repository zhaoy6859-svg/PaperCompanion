import AppKit
import WebKit

@MainActor final class Welcome:NSObject,WKScriptMessageHandler,NSWindowDelegate,WKNavigationDelegate {
    private var page:WKWebView!
    private var panel:NSWindow!
    private var work:Task<Void,Never>?
    private var done:((String)->Void)?
    private var first=false, repeatLaunch=false
    private var still:Bool {NSWorkspace.shared.accessibilityDisplayShouldReduceMotion || UserDefaults.standard.bool(forKey:"FolioStill")}
    func show(startup:Bool,done:@escaping(String)->Void) {
        self.done=done
        first=startup
        repeatLaunch=startup && !Prefs.shared.launchMode.isEmpty
        let config=WKWebViewConfiguration()
        config.websiteDataStore = .nonPersistent()
        config.userContentController.add(self,name:"welcome")
        page=WKWebView(frame:.zero,configuration:config)
        page.setValue(false,forKey:"drawsBackground")
        let screen=NSScreen.main?.visibleFrame.size ?? CGSize(width:1100,height:720)
        let w=NSWindow(contentRect:NSRect(x:0,y:0,width:min(screen.width-20,1030),height:min(screen.height-22,636)),styleMask:[.fullSizeContentView,.titled,.closable,.miniaturizable],backing:.buffered,defer:false)
        w.isReleasedWhenClosed=false;panel=w;w.delegate=self
        w.isMovableByWindowBackground=true;w.title="Foliara";w.titleVisibility = .hidden;w.titlebarAppearsTransparent=true
        w.backgroundColor=NSColor(srgbRed:0.043,green:0.125,blue:0.155,alpha:1)
        w.standardWindowButton(.zoomButton)?.isHidden=true
        page.navigationDelegate=self
        w.contentView=page
        let dir=Bundle.main.resourceURL!.appendingPathComponent("Chat")
        page.loadFileURL(dir.appendingPathComponent("welcome.html"),allowingReadAccessTo:dir)
        w.center();w.makeKeyAndOrderFront(nil);NSApp.activate(ignoringOtherApps:true)
        if repeatLaunch {
            DispatchQueue.main.asyncAfter(deadline:.now()+4){[weak self] in self?.finish("continue")}
        }
    }
    func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
        cancel()
        webView.reload()
    }
    func front(){panel.makeKeyAndOrderFront(nil)}
    func windowWillClose(_ notification:Notification){
        if first {NSApp.terminate(nil)} else {finish("cancel")}
    }
    func cancel(){work?.cancel();work=nil}
    private func finish(_ mode:String) {
        guard let action=done else{return}
        done=nil;cancel()
        page.configuration.userContentController.removeScriptMessageHandler(forName:"welcome")
        panel.delegate=nil
        panel.orderOut(nil)
        action(mode)
        panel.close()
    }
    private func update(_ event:String,_ values:[String:Any]=[:]){
        guard done != nil,let data=try? JSONSerialization.data(withJSONObject:[event,values]) else{return}
        page.evaluateJavaScript("window.receive(..."+String(decoding:data,as:UTF8.self)+")")
    }
    private func configure(){
        let p=Prefs.shared
        let options:[[String:Any]]=LocalModel.catalog.map{
            ["id":$0.id,"name":$0.name,"quant":$0.quant,"bytes":$0.bytes,"size":$0.amount,
             "done":$0.downloaded,"allowed":$0.fits(),"installed":$0.ready]
        }
        let supported:Bool
        if #available(macOS 13.3,*) {supported=LocalModel.chip.contains("Apple")} else {supported=false}
        update("setup",["chip":LocalModel.chip,"memory":LocalModel.memory,"disk":ByteCountFormatter.string(fromByteCount:LocalModel.disk,countStyle:.file),
            "models":options,"best":LocalModel.best.id,"current":p.managed ? p.managedName:"",
            "still":still,"splash":repeatLaunch,"first":first,"supported":supported,
            "system":ProcessInfo.processInfo.operatingSystemVersion.majorVersion>=15])
    }
    func userContentController(_ userContentController:WKUserContentController,didReceive message:WKScriptMessage) {
        guard message.frameInfo.isMainFrame,message.frameInfo.request.url?.isFileURL==true,
              let args=message.body as? [String],let op=args.first else{return}
        switch op {
        case "ready":configure()
        case "enter":if repeatLaunch {finish("continue")}
        case "cancel":if !first {finish("cancel")}
        case "external":
            if work==nil && !repeatLaunch {finish(op)}
        case "pause":work?.cancel()
        case "local","builtin":
            guard !repeatLaunch,work==nil,#available(macOS 13.3,*),
                  let item=LocalModel.catalog.first(where:{$0.id == (op=="builtin" ? "0.6" : args.last)}) else{return}
            work=Task { [weak self] in
                guard let self else{return}
                do {
                    try await item.install{[weak self] bytes in
                        Task{@MainActor in self?.update("progress",["done":bytes])}
                    }
                    try Task.checkCancellation()
                    update("loading")
                    _=try await LocalInference.shared.acquire(item.name)
                    LocalInference.shared.release()
                    try Task.checkCancellation()
                    Prefs.shared.managedName=item.name
                    finish("local")
                }catch{
                    let paused=Task.isCancelled
                    work=nil
                    update("stop",["done":item.downloaded,"message":paused ? "已暂停，可从上次进度继续。":error.localizedDescription])
                }
            }
        default:break
        }
    }
}
