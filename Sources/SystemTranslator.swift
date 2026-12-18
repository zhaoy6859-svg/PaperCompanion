import SwiftUI
import Translation
import NaturalLanguage

enum SystemTranslator {
    static let languages=["简体中文":"zh-Hans","繁體中文":"zh-Hant","English":"en","日本語":"ja","한국어":"ko","Français":"fr","Deutsch":"de","Español":"es","Português":"pt","Русский":"ru","العربية":"ar"]
    static func start(_ text:String,finish:@escaping(Result<String,Error>)->Void)->NSView? {
        let target=Prefs.shared.translationLanguage
        guard #available(macOS 15,*),let code=languages[target],let root=NSApp.mainWindow?.contentView else {
            DispatchQueue.main.async{finish(.failure(LocalIssue("系统翻译需要 macOS 15 或更高版本，请选择列表中的目标语言。")))}
            return nil
        }
        let source=NLLanguageRecognizer.dominantLanguage(for:String(text.prefix(2500)))?.rawValue
        guard !text.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty else {
            DispatchQueue.main.async{finish(.failure(LocalIssue("未提取到可翻译的文字。")))}
            return nil
        }
        if source==code {
            DispatchQueue.main.async{finish(.success(text))}
            return nil
        }
        let host=NSHostingView(rootView:TranslationRunner(text:text,source:source,target:code,finish:finish))
        host.frame=NSRect(x:0,y:0,width:1,height:1)
        root.addSubview(host)
        return host
    }
}

@available(macOS 15,*)
private struct TranslationRunner:View {
    let text:String, source:String?, target:String
    let finish:(Result<String,Error>)->Void
    private final class Ticket {var started=false}
    private let ticket=Ticket()
    var body:some View {
        Color.clear.frame(width:1,height:1)
            .translationTask(source:source.map{Locale.Language(identifier:$0)},target:Locale.Language(identifier:target)){session in
                guard !ticket.started else{return}
                ticket.started=true
                let result:Result<String,Error>
                do {
                    var output=[String]()
                    for piece in TranslationService.localChunks(text) {
                        try Task.checkCancellation()
                        let response=try await session.translate(piece)
                        guard !response.targetText.isEmpty else {throw LocalIssue("系统未返回译文")}
                        output.append(response.targetText)
                    }
                    result = .success(output.joined(separator:"\n\n"))
                }catch{
                    result = .failure(LocalIssue("系统翻译未完成。请在系统设置 → 通用 → 语言与地区中下载相应语言，检查目标语种后重试。\(error.localizedDescription)"))
                }
                guard !Task.isCancelled else{return}
                await MainActor.run{finish(result)}
            }
    }
}
