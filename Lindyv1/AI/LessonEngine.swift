import Foundation

nonisolated protocol LessonStreaming: Sendable {
    /// Raw text deltas in the tagged stream format.
    func stream(_ request: LessonRequest) -> AsyncThrowingStream<String, Error>
}

nonisolated enum LessonError: LocalizedError {
    case http(Int, String)
    case missingKey
    var errorDescription: String? {
        switch self {
        case .http(let code, let body): return "The model service returned \(code). \(body.prefix(160))"
        case .missingKey: return "Add an OpenRouter key in Settings."
        }
    }
}

/// Prototype-only: calls OpenRouter directly from the device. PRD 5.3 puts this behind the
/// llm-proxy Edge Function; swap this type for a proxy client at M4 (see docs/decisions.md).
nonisolated struct OpenRouterStreamer: LessonStreaming {
    let apiKey: String
    let model: String
    let deepModel: String

    func stream(_ request: LessonRequest) -> AsyncThrowingStream<String, Error> {
        AsyncThrowingStream { continuation in
            let task = Task {
                do {
                    var req = URLRequest(url: AppConfig.openRouterURL)
                    req.httpMethod = "POST"
                    req.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")
                    req.setValue("application/json", forHTTPHeaderField: "Content-Type")
                    req.setValue("https://lindy.app", forHTTPHeaderField: "HTTP-Referer")
                    req.setValue("Lindy", forHTTPHeaderField: "X-Title")
                    let body: [String: Any] = [
                        "model": request.deep ? deepModel : model,
                        "stream": true,
                        "max_tokens": AppConfig.maxOutputTokens,
                        "messages": [
                            ["role": "system", "content": PromptBuilder.systemPrompt],
                            ["role": "user", "content": PromptBuilder.userMessage(for: request)],
                        ],
                    ]
                    req.httpBody = try JSONSerialization.data(withJSONObject: body)
                    let (bytes, response) = try await URLSession.shared.bytes(for: req)
                    if let http = response as? HTTPURLResponse, http.statusCode != 200 {
                        var text = ""
                        for try await line in bytes.lines { text += line }
                        throw LessonError.http(http.statusCode, text)
                    }
                    for try await line in bytes.lines {
                        guard line.hasPrefix("data:") else { continue }
                        let payload = line.dropFirst(5).trimmingCharacters(in: .whitespaces)
                        if payload == "[DONE]" { break }
                        guard let data = payload.data(using: .utf8),
                              let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                              let choices = obj["choices"] as? [[String: Any]],
                              let delta = choices.first?["delta"] as? [String: Any],
                              let piece = delta["content"] as? String, !piece.isEmpty else { continue }
                        continuation.yield(piece)
                    }
                    continuation.finish()
                } catch {
                    continuation.finish(throwing: error)
                }
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }
}

/// Offline demo engine so the whole app works without a key. Emits the same tagged format.
nonisolated struct MockStreamer: LessonStreaming {
    func stream(_ request: LessonRequest) -> AsyncThrowingStream<String, Error> {
        let script = MockContent.script(for: request)
        return AsyncThrowingStream { continuation in
            let task = Task {
                try? await Task.sleep(for: .milliseconds(350)) // simulated time to first token
                var index = script.startIndex
                while index < script.endIndex {
                    if Task.isCancelled { break }
                    let next = script.index(index, offsetBy: 7, limitedBy: script.endIndex) ?? script.endIndex
                    continuation.yield(String(script[index..<next]))
                    index = next
                    try? await Task.sleep(for: .milliseconds(14))
                }
                continuation.finish()
            }
            continuation.onTermination = { _ in task.cancel() }
        }
    }
}
