import SwiftUI

final class AskOptions: ObservableObject {
    @Published var evidence = 0
    @Published var page = false
    @Published var detailed = Prefs.shared.answerDetail == .detailed
    @Published var model = Prefs.shared.model
    @Published var provider = Prefs.shared.providerID
    @Published var effort = Prefs.shared.askEffort
    var update:(()->Void)?
    var choose:((String,String)->Void)?
    var settings:(()->Void)?
    var ask:((Int)->Void)?
    func select(_ id:String,_ name:String) {
        guard !name.isEmpty else {settings?();return}
        choose?(id,name)
        provider = Prefs.shared.providerID
        model = Prefs.shared.model
        effort = Prefs.shared.askEffort
    }
}

struct AskSheet:View {
    @ObservedObject var options:AskOptions
    let models:Bool
    let questions:[String]
    private var mode:ThinkingMode { ThinkingMode(Prefs.shared.baseURL,options.model) }
    private let amber = Color(nsColor:Folio.glow)
    private func choices(_ titles:[String],_ selected:Int,change:@escaping(Int)->Void)->some View {
        HStack(spacing:2) {
            ForEach(titles.indices,id:\.self) { i in
                Button {
                    withAnimation(.easeOut(duration:0.16)) {change(i)}
                } label:{
                    Text(titles[i]).font(.system(size:14,weight:.medium))
                        .frame(maxWidth:.infinity,minHeight:34)
                        .foregroundStyle(i == selected ? Color.black:Color.primary)
                        .background(i == selected ? amber:.clear,in:Capsule()).contentShape(Capsule())
                }.accessibilityAddTraits(i == selected ? .isSelected:[])
            }
        }.padding(4).background(Color(nsColor:Folio.glow).opacity(0.19),in:Capsule())
    }
    private func caption(_ text:String)->some View {
        Text(text).font(.system(size:13,weight:.medium)).foregroundStyle(.secondary).padding(.leading,6)
    }
    var body:some View {
        SwiftUI.VStack(alignment:.leading,spacing:10) {
            HStack {
                Text(models ? "模型与推理":"提问方式").font(.system(size:21,weight:.semibold))
                Spacer()
                if models {
                    Button {options.settings?()} label:{Image(systemName:"gearshape").frame(width:34,height:34)}.floatingGlass().help("自定义模型与接口")
                }
            }.padding(.bottom,4)
            if models { modelPanel } else {
                caption("查阅范围")
                choices(["整篇论文","仅当前页"],options.page ? 1:0) { options.page = $0 == 1; options.update?() }
                caption("证据范围")
                choices(["原文","扩展","联网","推演"],options.evidence) {
                    options.evidence=$0;options.update?()
                }
                Text(["严格原文 · 仅依据提供的原文","扩展解释 · 背景知识单列","联网求证 · 由标题和问题生成检索词并发往学术数据库","研究推演 · 假设和验证步骤单列"][options.evidence]).font(.caption).foregroundStyle(.secondary)
                caption("回答篇幅").padding(.top,4)
                choices(["精简","详细"],options.detailed ? 1:0) {
                    options.detailed = $0 == 1
                    Prefs.shared.answerDetail = options.detailed ? .detailed:.concise
                    options.update?()
                }
                caption("直接提问 · 整篇论文").padding(.top,6)
                LazyVGrid(columns:[GridItem(.flexible()),GridItem(.flexible())],spacing:10) {
                    ForEach(questions.indices,id:\.self) { i in
                        Button { options.ask?(i) } label:{
                            Label(questions[i],systemImage:["text.alignleft","lightbulb","checkmark.seal","flag"][i])
                                .font(.system(size:14,weight:.medium)).frame(maxWidth:.infinity,minHeight:40).contentShape(Capsule())
                        }.floatingGlass()
                    }
                }
            }
        }.buttonStyle(.plain).padding(20).frame(width:326).fixedSize(horizontal:false,vertical:true).background(StudySky())
    }
    private var modelPanel:some View {
        let provider = LLMProviders.provider(options.provider)
        let names = provider.models.contains(options.model) ? provider.models:[options.model]+provider.models
        return SwiftUI.VStack(alignment:.leading,spacing:10) {
            Menu {
                ForEach(LLMProviders.all) { p in
                    Button(p.name) {
                        guard p.id != options.provider else {return}
                        options.select(p.id,Prefs.shared.savedConfig(p.id)?.model ?? p.models.first ?? "")
                    }
                }
            } label: {Label(provider.name,systemImage:Prefs.isLoopback(Prefs.shared.baseURL) ? "desktopcomputer":"cloud")}
            .menuStyle(.borderlessButton).padding(.horizontal,16).frame(maxWidth:.infinity,minHeight:38).floatingGlass()
            Menu {
                ForEach(names,id:\.self) { name in
                    Button(name) { options.select(provider.id,name) }
                }
                Button("自定义模型…"){ options.settings?() }
            } label:{Text(options.model).lineLimit(1)}
            .menuStyle(.borderlessButton).padding(.horizontal,16).frame(maxWidth:.infinity,minHeight:38).floatingGlass()
            caption("提问时的推理").padding(.top,6)
            if !mode.choices.isEmpty {
                choices(mode == .qwen ? ["关闭","开启"]:mode.choices.map{$0.title},mode.choices.firstIndex(of:options.effort) ?? 0) { index in
                    options.effort = mode.choices[index]
                    if mode == .qwen {Prefs.shared.qwenThinking = index == 1}
                    else {Prefs.shared.reasoningEffort = options.effort}
                    options.update?()
                }
            }
            Text(hint).font(.system(size:13)).foregroundStyle(.secondary).frame(maxWidth:.infinity,minHeight:42,alignment:.leading)
            if let receipt = LLMClient.lastChatReceipt {caption(receipt).lineLimit(3)}
        }.fixedSize(horizontal:false,vertical:true)
    }
    private var hint:String {
        if Prefs.shared.basic {return "基础模式支持搜索与系统翻译。请在 Foliara → 运行模式中开启模型。"}
        if Prefs.shared.managed {return "内置本机引擎 · 关闭深度思考，空闲 5 分钟自动释放。"}
        if !Prefs.shared.canRequest {return "尚未配置密钥，请打开右上角设置。"}
        switch mode {
        case .qwen:return "本机推理可能需要几分钟，可随时停止。翻译时关闭推理。"
        case .deepSeek:return "下一次提问生效。翻译时关闭推理，实际计算量由服务端决定。"
        case .openAI:return "下一次提问发送所选档位，实际计算量由服务端决定。"
        case .automatic:return Prefs.isLoopback(Prefs.shared.baseURL) && options.model.hasPrefix("qwen/") ? "此本机配置固定请求关闭推理。":"由模型服务决定，未指定推理档位。"
        }
    }
}
