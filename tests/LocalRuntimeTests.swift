import AppKit
enum Debug { static func log(_ text:String){} }
@main struct LocalRuntimeTests {
    @MainActor static func main() async throws {
        guard ProcessInfo.processInfo.environment["PAPER_COMPANION_HOME"] != nil else {fatalError("Use a temporary test library")}
        Store.prepare()
        let item=LocalModel.catalog[0]
        let runtime=LocalInference.shared
        defer{runtime.shutdown()}
        let p=Prefs.shared, prior=p.externalModel
        p.launchMode="basic"
        precondition(p.launchMode.isEmpty)
        precondition(item.embedded && item.ready && !FileManager.default.fileExists(atPath:item.directory.path))
        p.managedName=item.name;p.launchMode="local"
        precondition(p.canRequest && p.apiKey.isEmpty && p.externalModel==prior)
        precondition(!item.fits(memory:3,disk:9000000000))
        precondition(!item.fits(memory:24,disk:0))
        try await item.install{_ in fatalError("Unexpected network download")}
        runtime.idleSeconds=2
        for round in 1...2 {
            let client=LLMClient()
            let answer:String=try await withCheckedThrowingContinuation{ continuation in
                client.stream(apiKey:p.apiKey,baseURL:p.baseURL,model:p.model,messages:[["role":"user","content":"请将 The study compares three methods. 翻译成中文，仅返回中文译文。"]],translation:true,temperature:0,maxTokens:160,onDelta:{_ in},onFinish:{result in continuation.resume(with:result)})
            }
            print(round,answer.prefix(160))
            precondition(!answer.isEmpty && !answer.contains("<think>"))
            try await Task.sleep(nanoseconds:4_000_000_000)
            precondition(!runtime.running)
        }
        print("PASS managed inference, idle release, wake, no API key")
    }
}
