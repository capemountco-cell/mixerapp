import Foundation
import Security
import SwiftUI

/// Everything the app persists locally.
struct PersistedState: Codable {
    var recipes: [Recipe] = SeedData.recipes
    var session: TeamSession?
    var members: [Member] = []
    var changes: [RecipeChange] = []
    var garnishPhotos: [String: GarnishPhoto] = [:]
    var progress = StudyProgress()
    var favorites: Set<UUID> = []
    var lastServerTime: Date?
    var lastNotifiedChangeID: Int = 0
    var lastReadChangeID: Int = 0
    var profileName: String = ""
    var profileEmoji: String = "🍸"
    var profileColor: String = "#D9468F"
    var onboarded = false
    var shakeHistory: [ShakeAttempt] = []
    var prepChecked: [String: Bool] = [:]
    var prepDay: Date?
    var expectedDrinks: Int = 120
    var narrationOn = true
    var game = GameState()
}

/// Tolerant decoding: a missing or changed field falls back to its default instead of wiping saved state.
extension PersistedState {
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.init()
        if let v = try? c.decodeIfPresent([Recipe].self, forKey: .recipes) { recipes = v }
        if let v = try? c.decodeIfPresent(TeamSession.self, forKey: .session) { session = v }
        if let v = try? c.decodeIfPresent([Member].self, forKey: .members) { members = v }
        if let v = try? c.decodeIfPresent([RecipeChange].self, forKey: .changes) { changes = v }
        if let v = try? c.decodeIfPresent([String: GarnishPhoto].self, forKey: .garnishPhotos) { garnishPhotos = v }
        if let v = try? c.decodeIfPresent(StudyProgress.self, forKey: .progress) { progress = v }
        if let v = try? c.decodeIfPresent(Set<UUID>.self, forKey: .favorites) { favorites = v }
        if let v = try? c.decodeIfPresent(Date.self, forKey: .lastServerTime) { lastServerTime = v }
        if let v = try? c.decodeIfPresent(Int.self, forKey: .lastNotifiedChangeID) { lastNotifiedChangeID = v }
        if let v = try? c.decodeIfPresent(Int.self, forKey: .lastReadChangeID) { lastReadChangeID = v }
        if let v = try? c.decodeIfPresent(String.self, forKey: .profileName) { profileName = v }
        if let v = try? c.decodeIfPresent(String.self, forKey: .profileEmoji) { profileEmoji = v }
        if let v = try? c.decodeIfPresent(String.self, forKey: .profileColor) { profileColor = v }
        if let v = try? c.decodeIfPresent(Bool.self, forKey: .onboarded) { onboarded = v }
        if let v = try? c.decodeIfPresent([ShakeAttempt].self, forKey: .shakeHistory) { shakeHistory = v }
        if let v = try? c.decodeIfPresent([String: Bool].self, forKey: .prepChecked) { prepChecked = v }
        if let v = try? c.decodeIfPresent(Date.self, forKey: .prepDay) { prepDay = v }
        if let v = try? c.decodeIfPresent(Int.self, forKey: .expectedDrinks) { expectedDrinks = v }
        if let v = try? c.decodeIfPresent(Bool.self, forKey: .narrationOn) { narrationOn = v }
        if let v = try? c.decodeIfPresent(GameState.self, forKey: .game) { game = v }
    }
}

struct ShakeAttempt: Codable, Hashable, Identifiable {
    var id = UUID()
    var date: Date
    var score: Int
    var source: String
    var headline: String
}

/// Pure merge logic for a sync response (unit tested).
enum SyncMerge {
    static func apply(_ rows: [ServerRecipe], to recipes: [Recipe]) -> [Recipe] {
        var byID = Dictionary(recipes.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        var order = recipes.map(\.id)
        for row in rows {
            if row.deleted {
                byID[row.id] = nil
                order.removeAll { $0 == row.id }
            } else {
                if byID[row.id] == nil { order.append(row.id) }
                byID[row.id] = row.recipe
            }
        }
        return order.compactMap { byID[$0] }
    }

    /// New changes by teammates (not this member) that haven't been notified yet.
    static func toNotify(_ changes: [RecipeChange], me: UUID?, after lastID: Int) -> [RecipeChange] {
        changes.filter { $0.id > lastID && $0.memberId != me }.sorted { $0.id < $1.id }
    }

    static func mergeFeed(_ existing: [RecipeChange], _ incoming: [RecipeChange], limit: Int = 300) -> [RecipeChange] {
        var byID = Dictionary(existing.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        for c in incoming { byID[c.id] = c }
        return Array(byID.values.sorted { $0.id > $1.id }.prefix(limit))
    }
}

@MainActor
final class AppStore: ObservableObject {
    @Published private(set) var state: PersistedState
    @Published var syncing = false
    @Published var lastError: String?
    @Published var openRecipeID: UUID?
    @Published var toasts: [GameToast] = []
    @Published var openTab: AppTab?
    var progressTask: Task<Void, Never>?

    let client: SupabaseClient
    private let fileURL: URL
    private var saveTask: Task<Void, Never>?
    private var pollTask: Task<Void, Never>?

    init(fileURL: URL? = nil, client: SupabaseClient = SupabaseClient()) {
        self.client = client
        let url = fileURL ?? AppStore.defaultFileURL
        self.fileURL = url
        if let data = try? Data(contentsOf: url), let decoded = try? AppStore.localDecoder.decode(PersistedState.self, from: data) {
            state = decoded
        } else {
            state = PersistedState()
        }
    }

    static var defaultFileURL: URL {
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appendingPathComponent("mixer-state.json")
    }

    static let localEncoder: JSONEncoder = { let e = JSONEncoder(); e.dateEncodingStrategy = .iso8601; return e }()
    static let localDecoder: JSONDecoder = { let d = JSONDecoder(); d.dateDecodingStrategy = .iso8601; return d }()

    // MARK: Accessors

    var recipes: [Recipe] { state.recipes }
    var session: TeamSession? { state.session }
    var progress: StudyProgress { state.progress }
    var members: [Member] { state.members }
    var changes: [RecipeChange] { state.changes }
    var unreadCount: Int { state.changes.filter { $0.id > state.lastReadChangeID && $0.memberId != state.session?.member.id }.count }

    func recipe(_ id: UUID?) -> Recipe? { state.recipes.first { $0.id == id } }
    func member(_ id: UUID?) -> Member? {
        guard let id else { return nil }
        if let m = state.members.first(where: { $0.id == id }) { return m }
        if state.session?.member.id == id { return state.session?.member }
        return nil
    }
    func changes(for recipeID: UUID) -> [RecipeChange] { state.changes.filter { $0.recipeId == recipeID } }
    func isFavorite(_ id: UUID) -> Bool { state.favorites.contains(id) }
    func garnishPhotoURL(_ key: String) -> URL? { state.garnishPhotos[key].flatMap { URL(string: $0.photoUrl) } }

    var featured: Recipe? {
        let featured = state.recipes.filter(\.isFeatured)
        let pool = featured.isEmpty ? state.recipes : featured
        guard !pool.isEmpty else { return nil }
        let day = Calendar.current.ordinality(of: .day, in: .era, for: Date()) ?? 0
        return pool[day % pool.count]
    }

    // MARK: Mutations

    func update(_ change: (inout PersistedState) -> Void) {
        change(&state)
        scheduleSave()
    }

    func toggleFavorite(_ id: UUID) {
        update { s in if s.favorites.contains(id) { s.favorites.remove(id) } else { s.favorites.insert(id) } }
    }

    func markFeedRead() {
        let maxID = state.changes.map(\.id).max() ?? 0
        if maxID > state.lastReadChangeID { update { $0.lastReadChangeID = maxID } }
        Notifier.setBadge(0)
    }

    /// Spaced-repetition and accuracy bookkeeping for one answered question. XP is awarded per lesson or drill.
    func recordAnswer(recipeID: UUID?, correct: Bool) {
        update { s in
            if let recipeID, s.recipes.contains(where: { $0.id == recipeID }) {
                s.progress.cards[recipeID] = Leitner.review(s.progress.cards[recipeID], correct: correct, now: Date())
            }
            s.progress.questionsAnswered += 1
            if correct { s.progress.questionsCorrect += 1 }
        }
    }

    private func scheduleSave() {
        saveTask?.cancel()
        saveTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 300_000_000)
            guard !Task.isCancelled else { return }
            self?.saveNow()
        }
    }

    func saveNow() {
        if let data = try? AppStore.localEncoder.encode(state) { try? data.write(to: fileURL, options: .atomic) }
    }

    // MARK: Team

    private static func newToken() -> String {
        var bytes = [UInt8](repeating: 0, count: 32)
        _ = SecRandomCopyBytes(kSecRandomDefault, bytes.count, &bytes)
        return bytes.map { String(format: "%02x", $0) }.joined()
    }

    func createTeam(name: String) async throws {
        let token = Self.newToken()
        let payload = try await client.rpc("mixer_create_team", [
            "p_team_name": name, "p_display_name": state.profileName, "p_emoji": state.profileEmoji,
            "p_color": state.profileColor, "p_token": token,
        ], as: SessionPayload.self)
        let seeds = try state.recipes.map { try JSONCoding.jsonObject($0) }
        update { s in
            s.session = TeamSession(team: payload.team, member: payload.member, token: token)
            s.members = [payload.member]
            s.changes = []
            s.lastServerTime = nil
            s.lastNotifiedChangeID = 0
            s.lastReadChangeID = 0
            s.onboarded = true
        }
        _ = try? await client.rpcData("mixer_seed_recipes", ["p_token": token, "p_recipes": seeds])
        await sync(notify: false)
        checkAchievements()
        await reportProgress()
    }

    func joinTeam(code: String) async throws {
        let token = Self.newToken()
        let payload = try await client.rpc("mixer_join_team", [
            "p_code": code, "p_display_name": state.profileName, "p_emoji": state.profileEmoji,
            "p_color": state.profileColor, "p_token": token,
        ], as: SessionPayload.self)
        update { s in
            s.session = TeamSession(team: payload.team, member: payload.member, token: token)
            s.recipes = []
            s.changes = []
            s.lastServerTime = nil
            s.onboarded = true
        }
        await sync(notify: false)
        // Joining marks the existing feed as read and already notified.
        let maxID = state.changes.map(\.id).max() ?? 0
        update { s in s.lastNotifiedChangeID = maxID; s.lastReadChangeID = maxID }
        if state.recipes.isEmpty { update { $0.recipes = SeedData.recipes } }
        checkAchievements()
        await reportProgress()
    }

    func leaveTeam() async {
        if let token = state.session?.token {
            _ = try? await client.rpcData("mixer_leave_team", ["p_token": token])
        }
        update { s in
            s.session = nil
            s.members = []
            s.changes = []
            s.garnishPhotos = [:]
            s.lastServerTime = nil
        }
    }

    func updateProfile(name: String, emoji: String, color: String) async {
        update { s in s.profileName = name; s.profileEmoji = emoji; s.profileColor = color }
        guard let token = state.session?.token else { return }
        do {
            let payload = try await client.rpc("mixer_update_profile", ["p_token": token, "p_display_name": name, "p_emoji": emoji, "p_color": color],
                                               as: SessionPayload.self)
            update { s in
                s.session?.member = payload.member
                if let i = s.members.firstIndex(where: { $0.id == payload.member.id }) { s.members[i] = payload.member }
            }
        } catch { lastError = error.localizedDescription }
    }

    // MARK: Sync

    func startPolling() {
        pollTask?.cancel()
        pollTask = Task { [weak self] in
            while !Task.isCancelled {
                await self?.sync()
                try? await Task.sleep(nanoseconds: 30_000_000_000)
            }
        }
    }

    func stopPolling() { pollTask?.cancel(); pollTask = nil }

    @discardableResult
    func sync(notify: Bool = true) async -> Bool {
        guard let token = state.session?.token, !syncing else { return false }
        syncing = true
        defer { syncing = false }
        do {
            var params: [String: Any] = ["p_token": token]
            params["p_since"] = state.lastServerTime.map { JSONCoding.string($0) } ?? NSNull()
            let payload = try await client.rpc("mixer_sync", params, as: SyncPayload.self)
            let me = payload.member.id
            let fresh = SyncMerge.toNotify(payload.changes, me: me, after: state.lastNotifiedChangeID)
            let aheadBefore = leagueAhead()
            update { s in
                s.recipes = SyncMerge.apply(payload.recipes, to: s.recipes)
                s.members = payload.members
                s.session?.team = payload.team
                s.session?.member = payload.member
                s.changes = SyncMerge.mergeFeed(s.changes, payload.changes)
                s.garnishPhotos = Dictionary(payload.garnishPhotos.map { ($0.garnishKey, $0) }, uniquingKeysWith: { a, _ in a })
                s.lastServerTime = payload.serverTime
                if let maxID = payload.changes.map(\.id).max() { s.lastNotifiedChangeID = max(s.lastNotifiedChangeID, maxID) }
            }
            if notify {
                for c in fresh.suffix(5) { Notifier.post(change: c, by: member(c.memberId)) }
                if !fresh.isEmpty { Notifier.setBadge(unreadCount) }
                notifyLeaguePasses(since: aheadBefore)
            }
            updateLeagueSnapshot()
            lastError = nil
            return !fresh.isEmpty
        } catch {
            if let api = error as? APIError, api.message.contains("not a team member") {
                update { $0.session = nil }
            }
            lastError = error.localizedDescription
            return false
        }
    }

    // MARK: Recipes

    /// Saves a new or edited recipe. With a team, the server bumps the version and notifies everyone.
    func save(recipe: Recipe) async throws {
        let old = state.recipes.first { $0.id == recipe.id }
        let details = old.map { RecipeDiff.details(old: $0, new: recipe) } ?? []
        if old != nil && details.isEmpty { return }
        let kind: ChangeKind = old == nil ? .added : .edited
        let summary = old == nil ? "New drink: \(recipe.name)" : RecipeDiff.summary(details)

        if let session = state.session {
            let detailObjs = try details.map { try JSONCoding.jsonObject($0) }
            let row = try await client.rpc("mixer_save_recipe", [
                "p_token": session.token, "p_recipe": try JSONCoding.jsonObject(recipe), "p_kind": kind.rawValue,
                "p_summary": summary, "p_details": detailObjs, "p_notify": true,
            ], as: ServerRecipe.self)
            update { s in s.recipes = SyncMerge.apply([row], to: s.recipes) }
            await sync(notify: false)
        } else {
            var r = recipe
            r.version = (old?.version ?? 0) + 1
            r.updatedAt = Date()
            update { s in s.recipes = SyncMerge.apply([ServerRecipe(id: r.id, data: r, version: r.version, updatedBy: nil, updatedAt: Date(), deleted: false)], to: s.recipes) }
        }
        recordSpecEdit()
    }

    func delete(recipe: Recipe) async throws {
        if let session = state.session {
            _ = try await client.rpcData("mixer_delete_recipe", ["p_token": session.token, "p_id": recipe.id.uuidString])
            await sync(notify: false)
        }
        update { s in s.recipes.removeAll { $0.id == recipe.id } }
    }

    func uploadPhoto(_ jpeg: Data) async throws -> URL {
        guard let session = state.session else { throw APIError(message: "Join or create a team to share photos.") }
        return try await client.uploadPhoto(jpeg, teamID: session.team.id)
    }

    func setGarnishPhoto(_ jpeg: Data, guide: GarnishGuide) async throws {
        guard let session = state.session else { throw APIError(message: "Join or create a team to share photos.") }
        let url = try await client.uploadPhoto(jpeg, teamID: session.team.id)
        _ = try await client.rpcData("mixer_set_garnish_photo", ["p_token": session.token, "p_key": guide.key, "p_url": url.absoluteString, "p_name": guide.name])
        await sync(notify: false)
    }

    // MARK: Prep list

    func prepChecked(_ key: String) -> Bool {
        guard let day = state.prepDay, Calendar.current.isDateInToday(day) else { return false }
        return state.prepChecked[key] ?? false
    }

    func togglePrep(_ key: String) {
        update { s in
            if let day = s.prepDay, Calendar.current.isDateInToday(day) {} else { s.prepChecked = [:]; s.prepDay = Date() }
            s.prepChecked[key] = !(s.prepChecked[key] ?? false)
        }
    }

    /// The house specs as text for the AI coach.
    var houseSpecsText: String {
        state.recipes.prefix(40).map { r in
            let ings = r.ingredients.map { "\($0.amountText) \($0.name)" }.joined(separator: ", ")
            return "\(r.name): \(ings). \(r.method.title), \(r.glass.title) glass, ice: \(r.ice.title.lowercased()), garnish: \(r.garnish.isEmpty ? "none" : r.garnish)."
        }.joined(separator: "\n")
    }
}
