import Foundation
import CryptoKit
import Darwin

struct LocalIssue: LocalizedError {
    let message:String
    init(_ text:String){message=text}
    var errorDescription:String? {message}
}

struct LocalModel: Identifiable, Equatable {
    let id:String, quant:String
    let bytes:Int64, minimum:Int
    let hash:String
    var name:String {"Qwen3-\(id)B"}
    var file:String {"\(name)-\(quant).gguf"}
    var directory:URL {Store.root.appendingPathComponent("Models",isDirectory:true)}
    var embedded:Bool { id=="0.6" }
    var url:URL {
        if embedded {return Bundle.main.bundleURL.appendingPathComponent("Contents/Resources/Models/"+file)}
        return directory.appendingPathComponent(file)
    }
    var partial:URL {url.appendingPathExtension("part")}
    var source:URL {URL(string:"https://modelscope.cn/models/Qwen/\(name)-GGUF/resolve/master/\(file)")!}
    var amount:String {ByteCountFormatter.string(fromByteCount:bytes,countStyle:.file)}
    func size(_ path:URL)->Int64 {((try? FileManager.default.attributesOfItem(atPath:path.path)[.size]) as? NSNumber)?.int64Value ?? 0}
    var ready:Bool {size(url)==bytes}
    var downloaded:Int64 {ready ? bytes:size(partial)}
    static let catalog=[
        LocalModel(id:"0.6",quant:"Q8_0",bytes:639446688,minimum:6,hash:"9465e63a22add5354d9bb4b99e90117043c7124007664907259bd16d043bb031"),
        LocalModel(id:"1.7",quant:"Q8_0",bytes:1834426016,minimum:8,hash:"061b54daade076b5d3362dac252678d17da8c68f07560be70818cace6590cb1a"),
        LocalModel(id:"4",quant:"Q4_K_M",bytes:2497280256,minimum:12,hash:"7485fe6f11af29433bc51cab58009521f205840f5b4ae3a32fa7f92e8534fdf5"),
        LocalModel(id:"8",quant:"Q4_K_M",bytes:5027783488,minimum:16,hash:"d98cdcbd03e17ce47681435b5150e34c1417f50b5c0019dd560e4882c5745785")
    ]
    static var chip:String {
        var n=0
        sysctlbyname("machdep.cpu.brand_string",nil,&n,nil,0)
        var buf=[CChar](repeating:0,count:max(n,1))
        sysctlbyname("machdep.cpu.brand_string",&buf,&n,nil,0)
        return String(cString:buf)
    }
    static var memory:Int {Int(ProcessInfo.processInfo.physicalMemory>>30)}
    static var disk:Int64 {((try? FileManager.default.attributesOfFileSystem(forPath:Store.root.path)[.systemFreeSize]) as? NSNumber)?.int64Value ?? 0}
    func fits(memory:Int=Self.memory,disk:Int64=Self.disk)->Bool {
        memory>=minimum && disk >= (embedded ? 256_000_000 : max(0,bytes-downloaded)+2_000_000_000)
    }
    static var best:LocalModel {catalog.last{$0.fits()} ?? catalog[0]}

    // Persist only complete HTTP ranges. An interrupted transfer loses at most one range.
    func install(progress:@escaping @Sendable (Int64)->Void) async throws {
        let fm=FileManager.default
        if embedded {
            guard ready else {throw LocalIssue("未找到完整的内置模型，请重新安装 Foliara。")}
        } else {
            try fm.createDirectory(at:directory,withIntermediateDirectories:true)
        }
        guard fits() else {throw LocalIssue("内存或可用空间不足，请选更小的模型，另需预留 2 GB。")}
        let existing=ready
        if !embedded && !existing && fm.fileExists(atPath:url.path) {
            try fm.moveItem(at:url,to:directory.appendingPathComponent(UUID().uuidString+".invalid"))
        }
        if !embedded && !existing {
            if !fm.fileExists(atPath:partial.path){fm.createFile(atPath:partial.path,contents:nil)}
            let out=try FileHandle(forWritingTo:partial)
            defer{try? out.close()}
            var offset=Int64(try out.seekToEnd())
            if offset>bytes {try out.truncate(atOffset:0);offset=0}
            let config=URLSessionConfiguration.ephemeral
            config.timeoutIntervalForRequest=60
            let session=URLSession(configuration:config)
            defer{session.invalidateAndCancel()}
            while offset<bytes {
                let end=min(bytes,offset+8*1024*1024)-1
                var request=URLRequest(url:source)
                request.setValue("bytes=\(offset)-\(end)",forHTTPHeaderField:"Range")
                request.setValue("identity",forHTTPHeaderField:"Accept-Encoding")
                var failures=0
                while true {
                    try Task.checkCancellation()
                    do {
                        let (file,response)=try await session.download(for:request)
                        defer{try? fm.removeItem(at:file)}
                        guard let http=response as? HTTPURLResponse,http.statusCode==206,http.url?.scheme=="https",
                              http.value(forHTTPHeaderField:"Content-Range")=="bytes \(offset)-\(end)/\(bytes)",
                              size(file)==end-offset+1 else {throw LocalIssue("下载源没有返回预期分段，已保留进度。")}
                        let data=try Data(contentsOf:file)
                        try Task.checkCancellation()
                        try out.seek(toOffset:UInt64(offset))
                        try out.write(contentsOf:data)
                        offset=end+1
                        progress(offset)
                        break
                    } catch {
                        try Task.checkCancellation()
                        failures+=1
                        if failures>=3 {throw error}
                        try await Task.sleep(nanoseconds:UInt64(failures)*1_000_000_000)
                    }
                }
            }
            try out.synchronize()
        }
        let path=existing ? url:partial
        let input=try FileHandle(forReadingFrom:path)
        defer{try? input.close()}
        var digest=SHA256()
        while let block=try input.read(upToCount:4*1024*1024),!block.isEmpty{
            try Task.checkCancellation()
            digest.update(data:block)
        }
        guard digest.finalize().map({String(format:"%02x",$0)}).joined()==hash else {
            if embedded {throw LocalIssue("内置模型校验失败，请重新安装 Foliara。")}
            try fm.removeItem(at:path)
            throw LocalIssue("模型校验失败，已移除损坏的文件，请重新下载。")
        }
        if !embedded && !existing {try fm.moveItem(at:partial,to:url)}
    }
}

@MainActor final class LocalInference {
    static let shared=LocalInference()
    private var server:Process?
    private var active=0
    private var timer:Timer?
    private var key="", base="", name=""
    private var loaded=false
    var idleSeconds:TimeInterval=300
    var running:Bool {server?.isRunning==true}
    func shutdown(){
        timer?.invalidate()
        if let server,server.isRunning {server.terminate()}
        server=nil;loaded=false;name=""
    }
    func release(){
        active=max(0,active-1)
        if active==0 {
            timer?.invalidate()
            timer=Timer.scheduledTimer(withTimeInterval:idleSeconds,repeats:false){_ in
                Task {@MainActor in if self.active==0 {self.shutdown()}}
            }
        }
    }
    func acquire(_ model:String) async throws -> (String,String) {
        guard let item=LocalModel.catalog.first(where:{$0.name==model}),item.ready else {
            throw LocalIssue("请从 Foliara 菜单打开「运行模式」，完成模型下载。")
        }
        if name != model && active>0 {throw LocalIssue("上一项本机任务还在运行，请先停止。")}
        timer?.invalidate()
        active+=1
        do {
            if !running || name != model {
                shutdown()
                let dir=Bundle.main.bundleURL.appendingPathComponent("Contents/Resources/Inference")
                let process=Process()
                process.executableURL=dir.appendingPathComponent("llama-server")
                process.currentDirectoryURL=dir
                let port=Int.random(in:49152...65534)
                key=UUID().uuidString+UUID().uuidString
                base="http://127.0.0.1:\(port)/v1"
                name=model
                process.environment=["LLAMA_API_KEY":key,"HOME":NSHomeDirectory(),"TMPDIR":NSTemporaryDirectory(),"PATH":"/usr/bin:/bin"]
                process.arguments=["-m",item.url.path,"--host","127.0.0.1","--port",String(port),"--alias",model,
                    "-c","16384","-np","1","--no-webui","--jinja","--no-context-shift","--no-warmup","--sleep-idle-seconds","300"]
                process.standardInput=FileHandle.nullDevice
                process.standardOutput=FileHandle.nullDevice
                process.standardError=FileHandle.nullDevice
                try process.run()
                server=process
            }
            guard let child=server else {throw LocalIssue("本机服务未启动")}
            for _ in 0..<360 {
                try Task.checkCancellation()
                guard child===server,child.isRunning else {throw LocalIssue("本机引擎未能加载，请检查可用内存，或选择较小模型。")}
                if loaded {return (base,key)}
                var req=URLRequest(url:URL(string:base+"/models")!,cachePolicy:.reloadIgnoringLocalCacheData,timeoutInterval:2)
                req.setValue("Bearer "+key,forHTTPHeaderField:"Authorization")
                if let (data,res)=try? await URLSession.shared.data(for:req),
                   (res as? HTTPURLResponse)?.statusCode==200,
                   let dict=try? JSONSerialization.jsonObject(with:data) as? [String:Any],
                   let rows=dict["data"] as? [[String:Any]],rows.contains(where:{$0["id"] as? String == model}),
                   child===server,child.isRunning {
                    loaded=true;return (base,key)
                }
                try await Task.sleep(nanoseconds:250_000_000)
            }
            throw LocalIssue("加载超时，请关闭占用大量内存的应用后重试。")
        }catch{release();if active==0{shutdown()};throw error}
    }
}
