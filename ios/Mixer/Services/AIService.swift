import Foundation

/// Calls the `mixer-ai` Supabase edge function, which holds the OpenAI key server-side.
struct AIReview: Codable, Hashable {
    struct Issue: Codable, Hashable {
        var title: String
        var detail: String
        var fix: String
        var severity: String
    }
    var score: Int
    var headline: String
    var issues: [Issue]
    var strengths: [String]
    var drill: String
    var spoken: String
}

private struct AIReviewResponse: Codable { var review: AIReview }
private struct AICoachResponse: Codable { var reply: String }

enum AIService {
    static func reviewShake(token: String, metrics: ShakeMetrics, framesBase64: [String],
                            client: SupabaseClient = SupabaseClient()) async throws -> AIReview {
        let metricsObj = try JSONSerialization.jsonObject(with: JSONEncoder().encode(metrics))
        let response = try await client.function("mixer-ai", body: [
            "action": "shake_review", "token": token, "metrics": metricsObj, "frames": framesBase64,
        ], timeout: 120, as: AIReviewResponse.self)
        return response.review
    }

    static func coach(token: String, prompt: String, client: SupabaseClient = SupabaseClient()) async throws -> String {
        try await client.function("mixer-ai", body: ["action": "coach", "token": token, "prompt": prompt], as: AICoachResponse.self).reply
    }
}
