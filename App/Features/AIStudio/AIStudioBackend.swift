import FirebaseAuth
import Foundation

struct AIStudioQuota: Codable, Equatable, Sendable {
    enum Plan: String, Codable, Sendable { case free, pro }
    var plan: Plan
    var limit: Int
    var used: Int
    var remaining: Int
    var resetsAt: Date?
    /// Whether the service still has room today. Only the quota endpoint reports it.
    var available: Bool?
}

struct AIStudioImage: Equatable, Sendable {
    var data: Data
    var contentType: String
    var quota: AIStudioQuota
}

enum AIStudioFailure: Error, Equatable, Sendable {
    case unavailable
    case offline
    case unauthorized
    case quotaReached(AIStudioQuota?)
    case busy
    case generationFailed
    case invalidResponse

    /// Stable analytics value; never includes user content.
    var reason: String {
        switch self {
        case .unavailable: "unavailable"
        case .offline: "offline"
        case .unauthorized: "unauthorized"
        case .quotaReached: "quota"
        case .busy: "busy"
        case .generationFailed: "generation"
        case .invalidResponse: "response"
        }
    }
}

protocol AIStudioBackend: Sendable {
    func quota() async throws -> AIStudioQuota
    func generate(_ selection: AIStudioSelection) async throws -> AIStudioImage
}

protocol AIStudioTokenProvider: Sendable {
    func idToken(forceRefresh: Bool) async throws -> String
}

/// Reads the Worker base URL from Info.plist (`AIStudioBaseURL`, fed by the `AI_STUDIO_BASE_URL` build setting).
enum AIStudioConfiguration {
    static let infoKey = "AIStudioBaseURL"

    static func baseURL(from value: Any?) -> URL? {
        guard let text = (value as? String)?.trimmingCharacters(in: .whitespacesAndNewlines), !text.isEmpty,
              let components = URLComponents(string: text), components.scheme == "https",
              let host = components.host, !host.isEmpty, components.query == nil, components.fragment == nil,
              components.user == nil, components.password == nil,
              let url = components.url else { return nil }
        return url
    }

    static var bundledBaseURL: URL? { baseURL(from: Bundle.main.object(forInfoDictionaryKey: infoKey)) }

    /// The live backend, or nil when no base URL is configured and the feature reports itself unavailable.
    static func liveBackend() -> AIStudioBackend? {
        guard let url = bundledBaseURL else { return nil }
        return HTTPAIStudioBackend(baseURL: url, tokens: FirebaseAIStudioTokenProvider())
    }
}

/// Pure mapping from transport results to the client's failure cases.
enum AIStudioResponseRules {
    private struct ErrorBody: Decodable {
        var error: String?
        var quota: AIStudioQuota?
    }

    static func decoder() -> JSONDecoder {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .custom { decoder in
            let text = try decoder.singleValueContainer().decode(String.self)
            let formatter = ISO8601DateFormatter()
            formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
            if let date = formatter.date(from: text) { return date }
            formatter.formatOptions = [.withInternetDateTime]
            if let date = formatter.date(from: text) { return date }
            throw DecodingError.dataCorrupted(.init(codingPath: decoder.codingPath, debugDescription: "date"))
        }
        return decoder
    }

    static func failure(status: Int, body: Data) -> AIStudioFailure {
        let parsed = try? decoder().decode(ErrorBody.self, from: body)
        switch (status, parsed?.error) {
        case (401, _), (403, _): return .unauthorized
        case (429, "quota_exceeded"): return .quotaReached(parsed?.quota)
        case (409, _), (429, _), (503, _): return .busy
        case (502, _), (500, _), (504, _): return .generationFailed
        default: return .invalidResponse
        }
    }

    static func failure(for error: Error) -> AIStudioFailure {
        if let failure = error as? AIStudioFailure { return failure }
        guard let urlError = error as? URLError else { return .invalidResponse }
        switch urlError.code {
        case .notConnectedToInternet, .networkConnectionLost, .dataNotAllowed, .internationalRoamingOff,
             .cannotFindHost, .cannotConnectToHost, .dnsLookupFailed:
            return .offline
        case .timedOut: return .busy
        default: return .invalidResponse
        }
    }

    private struct GenerateBody: Decodable {
        var image: String
        var contentType: String
        var quota: AIStudioQuota
    }

    static let allowedImageTypes: Set<String> = ["image/jpeg", "image/png", "image/webp"]
    static let maxImageBytes = 8 * 1024 * 1024

    static func image(from body: Data) throws -> AIStudioImage {
        guard let parsed = try? decoder().decode(GenerateBody.self, from: body),
              allowedImageTypes.contains(parsed.contentType),
              let data = Data(base64Encoded: parsed.image), !data.isEmpty, data.count <= maxImageBytes
        else { throw AIStudioFailure.invalidResponse }
        return AIStudioImage(data: data, contentType: parsed.contentType, quota: parsed.quota)
    }

    static func quota(from body: Data) throws -> AIStudioQuota {
        guard let quota = try? decoder().decode(AIStudioQuota.self, from: body) else { throw AIStudioFailure.invalidResponse }
        return quota
    }
}

struct HTTPAIStudioBackend: AIStudioBackend {
    let baseURL: URL
    let tokens: AIStudioTokenProvider
    var session: URLSession = .shared

    func quota() async throws -> AIStudioQuota {
        let body = try await send(path: "v1/quota", method: "GET", payload: nil, timeout: 20)
        return try AIStudioResponseRules.quota(from: body)
    }

    func generate(_ selection: AIStudioSelection) async throws -> AIStudioImage {
        guard selection.isValid else { throw AIStudioFailure.invalidResponse }
        let payload = try JSONEncoder().encode(selection)
        let body = try await send(path: "v1/generate", method: "POST", payload: payload, timeout: 90)
        return try AIStudioResponseRules.image(from: body)
    }

    /// Sends one request, refreshing the Firebase token once if the server rejects it.
    private func send(path: String, method: String, payload: Data?, timeout: TimeInterval) async throws -> Data {
        var refreshed = false
        while true {
            let token: String
            do { token = try await tokens.idToken(forceRefresh: refreshed) } catch {
                throw AIStudioResponseRules.failure(for: error) == .offline ? AIStudioFailure.offline : AIStudioFailure.unauthorized
            }
            var request = URLRequest(url: baseURL.appending(path: path), timeoutInterval: timeout)
            request.httpMethod = method
            request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
            request.setValue("application/json", forHTTPHeaderField: "Accept")
            if let payload {
                request.setValue("application/json", forHTTPHeaderField: "Content-Type")
                request.httpBody = payload
            }
            let data: Data
            let response: URLResponse
            do { (data, response) = try await session.data(for: request) } catch {
                throw AIStudioResponseRules.failure(for: error)
            }
            guard let http = response as? HTTPURLResponse else { throw AIStudioFailure.invalidResponse }
            if http.statusCode == 200 { return data }
            let failure = AIStudioResponseRules.failure(status: http.statusCode, body: data)
            if failure == .unauthorized, !refreshed {
                refreshed = true
                continue
            }
            throw failure
        }
    }
}

/// Uses the silent anonymous Firebase identity the app already creates for RevenueCat.
struct FirebaseAIStudioTokenProvider: AIStudioTokenProvider {
    @MainActor func idToken(forceRefresh: Bool) async throws -> String {
        _ = try await AuthenticationService.shared.userID()
        guard let user = Auth.auth().currentUser else { throw AIStudioFailure.unauthorized }
        return try await user.getIDToken(forcingRefresh: forceRefresh)
    }
}
