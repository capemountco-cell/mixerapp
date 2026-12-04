import Foundation

enum AppConfig {
    static func string(_ key: String) -> String { Bundle.main.object(forInfoDictionaryKey: key) as? String ?? "" }
    static var supabaseURL: URL { URL(string: string("MixerSupabaseURL")) ?? URL(string: "https://invalid.local")! }
    /// Public (anon) key. Safe on device: all data access goes through token-checked RPCs.
    static var supabaseAnonKey: String { string("MixerSupabaseAnonKey") }
    static var elevenLabsAgentID: String { string("MixerElevenLabsAgentID") }
}

struct APIError: LocalizedError {
    var message: String
    var status: Int = 0
    var errorDescription: String? { message }
}

enum JSONCoding {
    static let decoder: JSONDecoder = {
        let d = JSONDecoder()
        d.keyDecodingStrategy = .convertFromSnakeCase
        d.dateDecodingStrategy = .custom { dec in
            let c = try dec.singleValueContainer()
            if let s = try? c.decode(String.self), let date = parseDate(s) { return date }
            if let t = try? c.decode(Double.self) { return Date(timeIntervalSinceReferenceDate: t) }
            throw DecodingError.dataCorruptedError(in: c, debugDescription: "Unrecognized date")
        }
        return d
    }()

    /// Encoder for recipe payloads (camelCase keys, ISO dates) stored as jsonb.
    static let encoder: JSONEncoder = {
        let e = JSONEncoder()
        e.dateEncodingStrategy = .iso8601
        return e
    }()

    private static let isoFrac: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return f
    }()
    private static let iso: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime]
        return f
    }()

    static func parseDate(_ s: String) -> Date? {
        if let d = isoFrac.date(from: s) ?? iso.date(from: s) { return d }
        // Postgres sends microseconds (and sometimes a space separator); trim to milliseconds.
        var fixed = s.replacingOccurrences(of: " ", with: "T")
        if let r = fixed.range(of: #"\.(\d+)"#, options: .regularExpression) {
            let digits = fixed[r].dropFirst()
            let ms = String((digits + "000").prefix(3))
            fixed.replaceSubrange(r, with: "." + ms)
        }
        return isoFrac.date(from: fixed) ?? iso.date(from: fixed)
    }
    static func string(_ date: Date) -> String { isoFrac.string(from: date) }

    static func jsonObject<T: Encodable>(_ value: T) throws -> Any {
        try JSONSerialization.jsonObject(with: encoder.encode(value))
    }
}

/// Minimal Supabase client: RPC calls, storage uploads and edge functions over URLSession.
struct SupabaseClient {
    var baseURL = AppConfig.supabaseURL
    var anonKey = AppConfig.supabaseAnonKey
    var session: URLSession = .shared

    private func request(_ path: String, method: String = "POST") -> URLRequest {
        var r = URLRequest(url: baseURL.appendingPathComponent(path))
        r.httpMethod = method
        r.setValue(anonKey, forHTTPHeaderField: "apikey")
        r.setValue("Bearer \(anonKey)", forHTTPHeaderField: "Authorization")
        r.setValue("application/json", forHTTPHeaderField: "Content-Type")
        r.timeoutInterval = 30
        return r
    }

    func rpcData(_ fn: String, _ params: [String: Any]) async throws -> Data {
        var r = request("rest/v1/rpc/\(fn)")
        r.httpBody = try JSONSerialization.data(withJSONObject: params)
        let (data, response) = try await session.data(for: r)
        try check(response, data)
        return data
    }

    func rpc<T: Decodable>(_ fn: String, _ params: [String: Any], as: T.Type) async throws -> T {
        let data = try await rpcData(fn, params)
        return try JSONCoding.decoder.decode(T.self, from: data)
    }

    func function<T: Decodable>(_ name: String, body: [String: Any], timeout: TimeInterval = 90, as: T.Type) async throws -> T {
        var r = request("functions/v1/\(name)")
        r.timeoutInterval = timeout
        r.httpBody = try JSONSerialization.data(withJSONObject: body)
        let (data, response) = try await session.data(for: r)
        try check(response, data)
        return try JSONCoding.decoder.decode(T.self, from: data)
    }

    /// Uploads a JPEG to the public `mixer-photos` bucket and returns its public URL.
    func uploadPhoto(_ jpeg: Data, teamID: UUID) async throws -> URL {
        let path = "\(teamID.uuidString.lowercased())/\(UUID().uuidString.lowercased()).jpg"
        var r = request("storage/v1/object/mixer-photos/\(path)")
        r.setValue("image/jpeg", forHTTPHeaderField: "Content-Type")
        r.setValue("false", forHTTPHeaderField: "x-upsert")
        r.httpBody = jpeg
        r.timeoutInterval = 60
        let (data, response) = try await session.data(for: r)
        try check(response, data)
        return baseURL.appendingPathComponent("storage/v1/object/public/mixer-photos/\(path)")
    }

    private func check(_ response: URLResponse, _ data: Data) throws {
        guard let http = response as? HTTPURLResponse else { throw APIError(message: "No response") }
        guard (200..<300).contains(http.statusCode) else {
            var message = "Server error \(http.statusCode)"
            if let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
                message = (obj["message"] as? String) ?? (obj["error"] as? String) ?? message
            }
            throw APIError(message: message, status: http.statusCode)
        }
    }
}
