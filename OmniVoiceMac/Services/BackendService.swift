import Foundation

@MainActor
final class BackendService {
    private let baseURL = URL(string: "http://127.0.0.1:8765")!
    private let session: URLSession
    private var authToken: String = ""

    init() {
        let config = URLSessionConfiguration.default
        config.timeoutIntervalForRequest = 300
        session = URLSession(configuration: config)
    }

    func setAuthToken(_ token: String) {
        authToken = token
    }

    private func authorizedRequest(url: URL) -> URLRequest {
        var req = URLRequest(url: url)
        if !authToken.isEmpty {
            req.setValue("Bearer \(authToken)", forHTTPHeaderField: "Authorization")
        }
        return req
    }

    // MARK: - Health

    nonisolated func checkHealth() async throws -> HealthResponse {
        let url = URL(string: "http://127.0.0.1:8765/health")!
        let config = URLSessionConfiguration.default
        config.timeoutIntervalForRequest = 5
        let session = URLSession(configuration: config)
        let (data, _) = try await session.data(from: url)
        return try JSONDecoder().decode(HealthResponse.self, from: data)
    }

    // MARK: - Auto Voice

    func generateAuto(request: GenerateAutoRequest) async throws -> Data {
        let url = baseURL.appendingPathComponent("generate/auto")
        var urlReq = authorizedRequest(url: url)
        urlReq.httpMethod = "POST"
        urlReq.setValue("application/json", forHTTPHeaderField: "Content-Type")
        urlReq.httpBody = try JSONEncoder().encode(request)
        return try await sendGeneration(urlReq)
    }

    // MARK: - Voice Design

    func generateDesign(request: GenerateDesignRequest) async throws -> Data {
        let url = baseURL.appendingPathComponent("generate/design")
        var urlReq = authorizedRequest(url: url)
        urlReq.httpMethod = "POST"
        urlReq.setValue("application/json", forHTTPHeaderField: "Content-Type")
        urlReq.httpBody = try JSONEncoder().encode(request)
        return try await sendGeneration(urlReq)
    }

    // MARK: - Voice Cloning

    func generateClone(
        text: String,
        refAudioURL: URL,
        refText: String?,
        params: GenerationParams
    ) async throws -> Data {
        let url = baseURL.appendingPathComponent("generate/clone")
        let boundary = UUID().uuidString

        var urlReq = authorizedRequest(url: url)
        urlReq.httpMethod = "POST"
        urlReq.setValue("multipart/form-data; boundary=\(boundary)", forHTTPHeaderField: "Content-Type")

        var body = Data()

        func addField(_ name: String, _ value: String) {
            body.append("--\(boundary)\r\n".data(using: .utf8)!)
            body.append("Content-Disposition: form-data; name=\"\(name)\"\r\n\r\n".data(using: .utf8)!)
            body.append("\(value)\r\n".data(using: .utf8)!)
        }

        addField("text", text)
        addField("num_step", "\(params.numStep)")
        addField("guidance_scale", "\(params.guidanceScale)")
        addField("t_shift", "\(params.tShift)")
        addField("position_temperature", "\(params.positionTemperature)")
        addField("class_temperature", "\(params.classTemperature)")

        if let speed = params.speed {
            addField("speed", "\(speed)")
        }
        if let refText, !refText.isEmpty {
            addField("ref_text", refText)
        }

        // File part
        let audioData = try Data(contentsOf: refAudioURL)
        body.append("--\(boundary)\r\n".data(using: .utf8)!)
        body.append("Content-Disposition: form-data; name=\"ref_audio\"; filename=\"ref.wav\"\r\n".data(using: .utf8)!)
        body.append("Content-Type: audio/wav\r\n\r\n".data(using: .utf8)!)
        body.append(audioData)
        body.append("\r\n".data(using: .utf8)!)

        body.append("--\(boundary)--\r\n".data(using: .utf8)!)
        urlReq.httpBody = body

        return try await sendGeneration(urlReq)
    }

    // MARK: - Private

    private func sendGeneration(_ request: URLRequest) async throws -> Data {
        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse else {
            throw BackendError.serverError("No response")
        }
        guard http.statusCode == 200 else {
            // Try to parse structured error
            if let json = try? JSONDecoder().decode(ErrorResponse.self, from: data) {
                throw BackendError.serverError(json.detail ?? json.error ?? "Unknown error")
            }
            let body = String(data: data, encoding: .utf8) ?? "HTTP \(http.statusCode)"
            throw BackendError.serverError(body)
        }
        return data
    }
}

private struct ErrorResponse: Codable {
    let error: String?
    let detail: String?
}

enum BackendError: LocalizedError {
    case serverError(String)

    var errorDescription: String? {
        switch self {
        case .serverError(let msg): return msg
        }
    }
}
