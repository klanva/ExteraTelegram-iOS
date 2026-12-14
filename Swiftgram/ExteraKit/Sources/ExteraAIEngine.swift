import Foundation

public struct ExteraAIMessage: Identifiable, Codable, Equatable {
    public let id: String
    public let role: String // "user" or "assistant"
    public let text: String
    public let date: Date

    public init(id: String = UUID().uuidString, role: String, text: String, date: Date = Date()) {
        self.id = id
        self.role = role
        self.text = text
        self.date = date
    }
}

/// Real exteraGram 13.2.2 AI Engine (direct to user's own API key — ZERO third-party relay):
/// Supports Google Gemini, OpenAI / Responses API, Perplexity, and any OpenAI-compatible mirror.
public final class ExteraAIEngine: ObservableObject {
    public static let shared = ExteraAIEngine()
    private let historyKey = "exteragram.ai.history.v1"

    @Published public var history: [ExteraAIMessage] = []
    @Published public var isGenerating: Bool = false
    @Published public var lastError: String?

    private init() {
        if let data = UserDefaults.standard.data(forKey: historyKey),
           let decoded = try? JSONDecoder().decode([ExteraAIMessage].self, from: data) {
            self.history = Array(decoded.suffix(100))
        }
    }

    private func saveHistory() {
        if history.count > 100 { history.removeFirst(history.count - 100) }
        if let data = try? JSONEncoder().encode(history) {
            UserDefaults.standard.set(data, forKey: historyKey)
        }
    }

    public func clearHistory() {
        history = []
        lastError = nil
        saveHistory()
    }

    @MainActor
    public func sendPrompt(
        _ prompt: String,
        roleOverride: ExteraAIRole? = nil,
        appendToHistory: Bool = true
    ) async -> String? {
        guard !isGenerating else { return nil }
        let prefs = ExteraConfigStore.shared.preferences
        let apiKey = prefs.aiApiKey.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !apiKey.isEmpty else {
            lastError = "Укажите свой API-ключ в настройках ИИ exteraGram"
            return nil
        }
        let role = roleOverride ?? prefs.aiRoles.first(where: { $0.id == prefs.aiActiveRoleId }) ?? prefs.aiRoles.first
        let systemPrompt = role?.systemPrompt ?? "Отвечай кратко и точно."
        let temperature = role?.temperature ?? 0.7

        if appendToHistory {
            history.append(ExteraAIMessage(role: "user", text: prompt))
            saveHistory()
        }

        isGenerating = true
        lastError = nil
        defer { isGenerating = false }

        do {
            let reply: String
            switch prefs.aiProvider {
            case .gemini:
                reply = try await callGemini(
                    baseURL: prefs.aiBaseURL,
                    model: prefs.aiModel,
                    apiKey: apiKey,
                    system: systemPrompt,
                    userText: prompt,
                    temperature: temperature
                )
            case .openai, .perplexity, .custom:
                reply = try await callOpenAICompatible(
                    baseURL: prefs.aiBaseURL,
                    model: prefs.aiModel,
                    apiKey: apiKey,
                    system: systemPrompt,
                    userText: prompt,
                    temperature: temperature
                )
            }
            if appendToHistory {
                history.append(ExteraAIMessage(role: "assistant", text: reply))
                saveHistory()
            }
            return reply
        } catch {
            lastError = error.localizedDescription
            return nil
        }
    }

    private func callGemini(
        baseURL: String,
        model: String,
        apiKey: String,
        system: String,
        userText: String,
        temperature: Double
    ) async throws -> String {
        let cleanBase = baseURL.trimmingCharacters(in: CharacterSet(charactersIn: "/ "))
        guard let url = URL(string: "\(cleanBase)/models/\(model):generateContent?key=\(apiKey)") else {
            throw URLError(.badURL)
        }
        let body: [String: Any] = [
            "system_instruction": ["parts": [["text": system]]],
            "contents": [["role": "user", "parts": [["text": userText]]]],
            "generationConfig": ["temperature": temperature]
        ]
        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.httpBody = try JSONSerialization.data(withJSONObject: body)
        req.timeoutInterval = 35

        let (data, resp) = try await URLSession.shared.data(for: req)
        if let http = resp as? HTTPURLResponse, http.statusCode >= 400 {
            let msg = String(data: data, encoding: .utf8) ?? "HTTP \(http.statusCode)"
            throw NSError(domain: "ExteraAI", code: http.statusCode, userInfo: [NSLocalizedDescriptionKey: String(msg.prefix(240))])
        }
        guard let json = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let candidates = json["candidates"] as? [[String: Any]],
              let content = candidates.first?["content"] as? [String: Any],
              let parts = content["parts"] as? [[String: Any]],
              let text = parts.compactMap({ $0["text"] as? String }).first,
              !text.isEmpty else {
            throw NSError(domain: "ExteraAI", code: 0, userInfo: [NSLocalizedDescriptionKey: "Пустой ответ от Gemini"])
        }
        return text
    }

    private func callOpenAICompatible(
        baseURL: String,
        model: String,
        apiKey: String,
        system: String,
        userText: String,
        temperature: Double
    ) async throws -> String {
        let cleanBase = baseURL.trimmingCharacters(in: CharacterSet(charactersIn: "/ "))
        let endpoint = cleanBase.hasSuffix("/chat/completions") ? cleanBase : "\(cleanBase)/chat/completions"
        guard let url = URL(string: endpoint) else { throw URLError(.badURL) }

        let body: [String: Any] = [
            "model": model,
            "temperature": temperature,
            "messages": [
                ["role": "system", "content": system],
                ["role": "user", "content": userText]
            ]
        ]
        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")
        req.httpBody = try JSONSerialization.data(withJSONObject: body)
        req.timeoutInterval = 35

        let (data, resp) = try await URLSession.shared.data(for: req)
        if let http = resp as? HTTPURLResponse, http.statusCode >= 400 {
            let msg = String(data: data, encoding: .utf8) ?? "HTTP \(http.statusCode)"
            throw NSError(domain: "ExteraAI", code: http.statusCode, userInfo: [NSLocalizedDescriptionKey: String(msg.prefix(240))])
        }
        guard let json = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let choices = json["choices"] as? [[String: Any]],
              let message = choices.first?["message"] as? [String: Any],
              let text = message["content"] as? String,
              !text.isEmpty else {
            throw NSError(domain: "ExteraAI", code: 0, userInfo: [NSLocalizedDescriptionKey: "Пустой ответ от ИИ-провайдера"])
        }
        return text
    }
}
