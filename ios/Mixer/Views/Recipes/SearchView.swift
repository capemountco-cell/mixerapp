import SwiftUI

struct SearchView: View {
    @EnvironmentObject private var store: AppStore
    @State private var query = ""
    @State private var scope: Scope = .all
    @State private var showNew = false

    enum Scope: String, CaseIterable, Identifiable {
        case all = "All", favorites = "Favorites", updated = "Recently Updated"
        var id: String { rawValue }
    }

    private var results: [Recipe] {
        var list = store.recipes.filter { $0.matches(query) }
        switch scope {
        case .all: list.sort { $0.name < $1.name }
        case .favorites: list = list.filter { store.isFavorite($0.id) }
        case .updated: list = list.filter { $0.updatedAt != nil }.sorted { ($0.updatedAt ?? .distantPast) > ($1.updatedAt ?? .distantPast) }
        }
        return list
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    HStack(spacing: 10) {
                        Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                        TextField("Find something...", text: $query)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                        if !query.isEmpty {
                            Button { query = "" } label: { Image(systemName: "xmark.circle.fill").foregroundStyle(.secondary) }
                                .accessibilityLabel("Clear search")
                        }
                    }
                    .padding(.horizontal, 14)
                    .frame(minHeight: 48)
                    .background(RoundedRectangle(cornerRadius: 14).fill(Color(.secondarySystemBackground)))

                    HStack(spacing: 22) {
                        ForEach(Scope.allCases) { s in
                            Button { scope = s } label: {
                                Text(s.rawValue)
                                    .font(.subheadline.weight(scope == s ? .semibold : .regular))
                                    .foregroundStyle(scope == s ? Color.primary : Color.secondary)
                                    .frame(minHeight: 44)
                            }
                            .buttonStyle(.plain)
                        }
                    }

                    if results.isEmpty {
                        ContentUnavailableView(scope == .favorites ? "No favorites yet" : "No drinks found",
                                               systemImage: scope == .favorites ? "heart" : "magnifyingglass",
                                               description: Text(scope == .favorites ? "Tap the heart on a drink to save it here." : "Try an ingredient, like \"lime\" or \"gin\"."))
                            .padding(.top, 40)
                    } else {
                        LazyVGrid(columns: [GridItem(.flexible(), spacing: 14), GridItem(.flexible(), spacing: 14)], spacing: 18) {
                            ForEach(results) { r in
                                NavigationLink(value: r.id) { SearchCard(recipe: r) }.buttonStyle(.plain)
                            }
                        }
                    }
                }
                .padding(.horizontal, 20)
                .padding(.bottom, 24)
            }
            .navigationTitle("Search")
            .navigationDestination(for: UUID.self) { RecipeDetailView(recipeID: $0) }
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button { showNew = true } label: { Image(systemName: "plus.circle.fill").font(.title3) }
                        .accessibilityLabel("Add a drink")
                }
            }
            .sheet(isPresented: $showNew) { RecipeEditorView(original: nil) }
        }
    }
}

struct SearchCard: View {
    let recipe: Recipe
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            DrinkArt(recipe: recipe)
                .frame(height: 180)
                .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            Text(recipe.name).font(.subheadline.weight(.semibold)).lineLimit(1)
            VStack(alignment: .leading, spacing: 4) {
                ForEach(recipe.ingredients.prefix(3)) { IngredientPill(text: "\($0.amountText) \($0.name)") }
            }
        }
        .accessibilityElement(children: .combine)
    }
}
