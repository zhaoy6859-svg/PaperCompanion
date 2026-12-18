import Foundation

enum LLMError: LocalizedError {
    case badURL
    case http(Int, String)
    case noAPIKey
    case interrupted(String)
    case empty

    var errorDescription: String? {
        switch self {
        case .badURL:
            return "接口地址不对，检查一下设置里的 Base URL"
        case let .http(code, body):
            switch code {
            case 401:
                return "API Key 无效或已过期（401）。请核对当前服务和密钥。"
            case 402:
                return "账户余额不足（402）。"
            case 429:
                return "请求太频繁了（429），等几秒再问。"
            case 400:
                return "请求被拒绝（400）：\(body.prefix(200))"
            case -1:
                return "网络请求失败：\(body.prefix(160))"
            default:
                return "接口返回 \(code)：\(body.prefix(200))"
            }
        case .noAPIKey:
            return "还没有填 API Key"
        case let .interrupted(message): return message
        case .empty:
            return "没有收到正文，请检查模型和上下文长度后重试。"
        }
    }
}

/// Accept both Chat Completions SSE and servers that return one JSON message.
struct CompletionStream {
    private(set) var text = ""
    private(set) var reportedModel:String?
    private(set) var reasoning = false
    private var finished = false
    mutating func consume(_ raw: String) throws -> String? {
        let line = raw.trimmingCharacters(in:.whitespacesAndNewlines)
        let sse = line.hasPrefix("data:")
        guard sse || line.hasPrefix("{") else { return nil }
        let payload = sse ? String(line.dropFirst(5)).trimmingCharacters(in:.whitespaces) : line
        if payload == "[DONE]" { finished = true; return nil }
        guard !payload.isEmpty else { return nil }
        guard let obj = try? JSONSerialization.jsonObject(with:Data(payload.utf8)) as? [String:Any] else {
            throw LLMError.interrupted("模型返回的数据格式异常，请检查接口。")
        }
        if let error = obj["error"] as? [String:Any] {
            throw LLMError.interrupted(String((error["message"] as? String ?? "模型服务异常").prefix(240)))
        }
        if let name = obj["model"] as? String, !name.isEmpty {reportedModel = name}
        guard let choice = (obj["choices"] as? [[String:Any]])?.first else { return nil }
        if let reason = choice["finish_reason"] as? String, !reason.isEmpty {
            switch reason {
            case "stop": finished = true
            case "length": throw LLMError.interrupted("已达到模型输出上限，未保存不完整的结果。请关闭深度思考或增大模型上下文。")
            default: throw LLMError.interrupted("模型提前结束（" + reason + "），未保存不完整的结果。")
            }
        }
        if choice["message"] != nil { finished = true }
        guard let delta = (choice["delta"] ?? choice["message"]) as? [String:Any] else { return nil }
        if let r = delta["reasoning_content"] as? String, !r.isEmpty { reasoning = true }
        guard let piece = delta["content"] as? String, !piece.isEmpty else { return nil }
        text += piece
        return piece
    }
    func result() throws -> String {
        if text.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty {
            if reasoning { throw LLMError.interrupted("只收到了思考过程，没有正文。请关闭模型的深度思考。") }
            throw LLMError.empty
        }
        guard finished else { throw LLMError.interrupted("响应中断，未保存不完整的结果。请重试。") }
        return text
    }
}

final class LLMClient {
    static var lastChatReceipt:String?
    private var requestID = UUID()
    private var task: Task<Void, Never>?

    var isRunning: Bool { task != nil }

    func cancel() {
        requestID = UUID()
        task?.cancel()
        task = nil
    }

    /// Streams a chat completion. Callbacks fire on the main thread.
    func stream(apiKey: String,
                baseURL: String,
                model: String,
                messages: [[String: Any]],
                translation: Bool = false,
                temperature: Double = 0.25,
                reasoning: ReasoningEffort? = nil,
                maxTokens: Int? = nil,
                timeout: TimeInterval = 180,
                onDelta: @escaping (String) -> Void,
                onFinish: @escaping (Result<String, Error>) -> Void) {
        cancel()
        let token = requestID
        guard !apiKey.isEmpty || Prefs.isLoopback(baseURL) else {
            DispatchQueue.main.async { onFinish(.failure(LLMError.noAPIKey)) }
            return
        }
        guard let url = Self.endpoint(baseURL) else {
            DispatchQueue.main.async { onFinish(.failure(LLMError.badURL)) }
            return
        }

        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.timeoutInterval = timeout
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("text/event-stream", forHTTPHeaderField: "Accept")
        if !apiKey.isEmpty { request.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization") }

        var body: [String: Any] = [
            "model": model,
            "messages": messages,
            "stream": true,
            "temperature": temperature,
        ]
        let managed = baseURL == Prefs.managedURL
        if managed {
            body["chat_template_kwargs"]=["enable_thinking":false]
            body["max_tokens"]=min(maxTokens ?? 4096,4096)
        }
        let mode = ThinkingMode(baseURL,model)
        mode.apply(to:&body,effort:reasoning,translation:translation)
        if mode == .automatic, Prefs.isLoopback(baseURL), model.hasPrefix("qwen/") {
            body["reasoning_effort"] = "none"
        }
        if translation && URL(string:baseURL)?.host?.lowercased() == "api.deepseek.com" {
            body["thinking"] = ["type":"disabled"]
        }
        if model.contains("reasoner") { body.removeValue(forKey:"temperature") }
        if let maxTokens,!managed {
            body["max_tokens"] = maxTokens
        }
        guard let payload = try? JSONSerialization.data(withJSONObject: body) else {
            DispatchQueue.main.async { onFinish(.failure(LLMError.badURL)) }
            return
        }
        request.httpBody = payload

        task = Task { [weak self] in
            var stream = CompletionStream()
            do {
                var leased=false
                defer {if leased {Task {@MainActor in LocalInference.shared.release()}}}
                if managed {
                    let (local,secret)=try await LocalInference.shared.acquire(model)
                    leased=true
                    try Task.checkCancellation()
                    request.url=Self.endpoint(local)
                    request.setValue("Bearer "+secret,forHTTPHeaderField:"Authorization")
                }
                let (bytes, response) = try await URLSession.shared.bytes(for: request)
                guard let http = response as? HTTPURLResponse else {
                    throw LLMError.empty
                }
                Debug.log("http status=\(http.statusCode)")
                guard http.statusCode == 200 else {
                    var raw = ""
                    for try await line in bytes.lines {
                        raw += line
                        if raw.count > 4000 { break }
                    }
                    throw LLMError.http(http.statusCode, raw)
                }

                for try await line in bytes.lines {
                    try Task.checkCancellation()
                    if let piece = try stream.consume(line) {
                        await MainActor.run { [weak self] in
                            guard self?.requestID == token else { return }
                            onDelta(piece)
                        }
                    }
                    if line.hasSuffix("[DONE]") { break }
                }
                let answer = try stream.result()
                let receipt = "上次提问 · 接口返回 " + (stream.reportedModel ?? "未知模型") + (stream.reasoning ? " · 收到推理字段":" · 未见推理字段")
                Debug.log("stream complete chars=\(answer.count)")
                await MainActor.run { [weak self] in
                    guard self?.requestID == token else { return }
                    if reasoning != nil { Self.lastChatReceipt = receipt }
                    onFinish(.success(answer))
                }
            } catch is CancellationError {
                Debug.log("cancelled")
                // Cancellation never marks a partial answer as complete.
            } catch {
                let ns = error as NSError
                Debug.log("stream error domain=\(ns.domain) code=\(ns.code) url=\(request.url?.absoluteString ?? "-")")
                let message = Prefs.isLoopback(baseURL) && ns.code == NSURLErrorCannotConnectToHost ? "请启动本机模型服务（LM Studio → Developer → Start Server，或 Ollama），再重试。" : error.localizedDescription
                await MainActor.run { [weak self] in
                    guard self?.requestID == token else { return }
                    onFinish(.failure((error as? LLMError) ?? LLMError.http(-1, message)))
                }
            }
            await MainActor.run { [weak self] in
                if self?.requestID == token { self?.task = nil }
            }
        }
    }

    /// Quick connectivity check used by the settings window.
    func test(apiKey: String, baseURL: String, model: String, completion: @escaping (String) -> Void) {
        stream(apiKey: apiKey, baseURL: baseURL, model: model,
               messages: [["role":"system","content":"只将原文翻译成简体中文。"],
                          ["role":"user","content":"The study uses satellite images."]],
               translation:true, temperature:0.1, maxTokens:256, timeout:90, onDelta:{ _ in }) { result in
            switch result {
            case let .failure(error): completion(error.localizedDescription)
            case let .success(text):
                guard text.range(of:"[一-龥]", options:.regularExpression) != nil else {
                    completion("已连接，但未收到中文译文。请检查模型。")
                    return
                }
                completion("翻译测试通过 ✓ " + text.prefix(26))
            }
        }
    }

    private static func endpoint(_ baseURL: String) -> URL? {
        var base = baseURL.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !base.isEmpty else { return nil }
        while base.hasSuffix("/") { base.removeLast() }
        if base.hasSuffix("/chat/completions") { return URL(string: base) }
        if !base.hasSuffix("/v1") && !base.contains("/v1/") { base += "/v1" }
        return URL(string: base + "/chat/completions")
    }
}
