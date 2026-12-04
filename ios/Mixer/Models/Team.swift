import Foundation

struct Team: Codable, Hashable {
    var id: UUID
    var name: String
    var joinCode: String
}

struct Member: Codable, Hashable, Identifiable {
    var id: UUID
    var displayName: String
    var avatarEmoji: String
    var avatarColor: String
    var role: String
    var lastSeenAt: Date?
    var totalXp: Int?
    var weeklyXp: Int?
    var xpWeek: String?
    var streak: Int?
    var levelTitle: String?

    var isManager: Bool { role == "manager" }
}

/// What this device holds to act as a team member. The token is the only credential; the server stores its hash.
struct TeamSession: Codable, Hashable {
    var team: Team
    var member: Member
    var token: String
}

struct ChangeDetail: Codable, Hashable {
    var field: String
    var from: String
    var to: String
    var text: String
}

enum ChangeKind: String, Codable {
    case added, edited, deleted, photo

    var verb: String {
        switch self {
        case .added: return "added"
        case .edited: return "updated"
        case .deleted: return "removed"
        case .photo: return "posted a photo for"
        }
    }
    var symbol: String {
        switch self {
        case .added: return "plus.circle.fill"
        case .edited: return "pencil.circle.fill"
        case .deleted: return "trash.circle.fill"
        case .photo: return "camera.circle.fill"
        }
    }
}

struct RecipeChange: Codable, Hashable, Identifiable {
    var id: Int
    var recipeId: UUID
    var recipeName: String
    var memberId: UUID?
    var kind: ChangeKind
    var summary: String
    var details: [ChangeDetail]
    var createdAt: Date

    enum CodingKeys: String, CodingKey { case id, recipeId, recipeName, memberId, kind, summary, details, createdAt }

    init(id: Int, recipeId: UUID, recipeName: String, memberId: UUID?, kind: ChangeKind, summary: String,
         details: [ChangeDetail], createdAt: Date) {
        self.id = id; self.recipeId = recipeId; self.recipeName = recipeName; self.memberId = memberId
        self.kind = kind; self.summary = summary; self.details = details; self.createdAt = createdAt
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(Int.self, forKey: .id)
        recipeId = try c.decode(UUID.self, forKey: .recipeId)
        recipeName = try c.decode(String.self, forKey: .recipeName)
        memberId = try? c.decodeIfPresent(UUID.self, forKey: .memberId)
        kind = (try? c.decode(ChangeKind.self, forKey: .kind)) ?? .edited
        summary = (try? c.decode(String.self, forKey: .summary)) ?? ""
        details = (try? c.decodeIfPresent([ChangeDetail].self, forKey: .details)) ?? []
        createdAt = try c.decode(Date.self, forKey: .createdAt)
    }
}

struct GarnishPhoto: Codable, Hashable {
    var garnishKey: String
    var photoUrl: String
    var updatedBy: UUID?
    var updatedAt: Date?
}

/// A recipe row as the server returns it.
struct ServerRecipe: Codable {
    var id: UUID
    var data: Recipe
    var version: Int
    var updatedBy: UUID?
    var updatedAt: Date
    var deleted: Bool

    /// The recipe with server metadata applied.
    var recipe: Recipe {
        var r = data
        r.id = id
        r.version = version
        r.updatedBy = updatedBy
        r.updatedAt = updatedAt
        return r
    }
}

struct SyncPayload: Codable {
    var team: Team
    var member: Member
    var serverTime: Date
    var members: [Member]
    var recipes: [ServerRecipe]
    var changes: [RecipeChange]
    var garnishPhotos: [GarnishPhoto]
}

struct SessionPayload: Codable {
    var team: Team
    var member: Member
}
