import Foundation

extension AppSettings {
    func writerAPI(localKey: String) -> WriterAPI? {
        WriterAPI(base: llmApiBase, model: llmModel,
                  key: WriterAPI.isLocal(llmApiBase) ? localKey : llmApiKey)
    }
}

/// One endpoint for both local deployments and hosted Chat Completions services.
struct WriterAPI {
    let url: URL
    let model: String
    private let key: String

    static func isLocal(_ base: String) -> Bool {
        let host = URL(string: base.trimmingCharacters(in: .whitespacesAndNewlines))?.host?.lowercased()
        return ["localhost", "127.0.0.1", "[::1]", "::1"].contains(host ?? "")
    }

    init?(base: String, model: String, key: String) {
        let base = base.trimmingCharacters(in: .whitespacesAndNewlines)
        let model = model.trimmingCharacters(in: .whitespacesAndNewlines)
        let key = key.trimmingCharacters(in: .whitespacesAndNewlines)
        let local = Self.isLocal(base)
        guard let root = URL(string: base), let host = root.host, !host.isEmpty,
              root.user == nil, root.password == nil, root.query == nil, root.fragment == nil,
              root.scheme == "https" || (local && root.scheme == "http"),
              !model.isEmpty, local || !key.isEmpty else { return nil }
        url = root.appendingPathComponent("chat/completions")
        self.model = model
        self.key = key
    }

    // A local service must never redirect the source text to another host.
    private final class NoRedirect: NSObject, URLSessionTaskDelegate {
        func urlSession(_ session: URLSession, task: URLSessionTask,
                        willPerformHTTPRedirection response: HTTPURLResponse, newRequest request: URLRequest,
                        completionHandler: @escaping (URLRequest?) -> Void) {
            completionHandler(nil)
        }
    }
    private static let session = URLSession(configuration: .ephemeral, delegate: NoRedirect(), delegateQueue: nil)

    func reply(system: String, user: String) async -> String? {
        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        req.timeoutInterval = 60
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        if !key.isEmpty {
            req.setValue("Bearer \(key)", forHTTPHeaderField: "Authorization")
        }

        let body: [String: Any] = [
            "model": model,
            "temperature": 0.7,
            "messages": [
                ["role": "system", "content": system],
                ["role": "user", "content": user],
            ],
        ]
        req.httpBody = try? JSONSerialization.data(withJSONObject: body)

        do {
            let (data, resp) = try await Self.session.data(for: req)
            guard let http = resp as? HTTPURLResponse, (200...299).contains(http.statusCode) else {
                return nil
            }
            if let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
               let choices = json["choices"] as? [[String: Any]],
               let msg = choices.first?["message"] as? [String: Any],
               let content = msg["content"] as? String {
                return content
            }
        } catch {
            return nil
        }
        return nil
    }
}
