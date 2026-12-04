import SwiftUI

struct HomeView: View {
    @EnvironmentObject private var store: AppStore
    @Binding var tab: AppTab
    @State private var category: DrinkCategory?
    @State private var showProfile = false
    @State private var showSearch = false

    private var popular: [Recipe] {
        store.recipes.filter { category == nil || $0.category == category }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 26) {
                    header
                    if store.unreadCount > 0 { updatesBanner }
                    if let featured = store.featured {
                        VStack(alignment: .leading, spacing: 12) {
                            Text("Featured Drink").font(.title3.bold())
                            NavigationLink(value: featured.id) { FeaturedCard(recipe: featured) }
                                .buttonStyle(.plain)
                        }
                    }
                    VStack(alignment: .leading, spacing: 12) {
                        Text("Categories").font(.title3.bold())
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 10) {
                                Chip(title: "All", selected: category == nil) { category = nil }
                                ForEach(DrinkCategory.allCases) { c in
                                    Chip(title: c.title, selected: category == c) { category = category == c ? nil : c }
                                }
                            }
                            .padding(.vertical, 2)
                        }
                    }
                    quickActions
                    VStack(alignment: .leading, spacing: 12) {
                        Text("Popular Recipes").font(.title3.bold())
                        LazyVGrid(columns: [GridItem(.flexible(), spacing: 14), GridItem(.flexible(), spacing: 14)], spacing: 16) {
                            ForEach(popular) { r in
                                NavigationLink(value: r.id) { RecipeCard(recipe: r) }.buttonStyle(.plain)
                            }
                        }
                    }
                }
                .padding(.horizontal, 20)
                .padding(.bottom, 24)
            }
            .navigationDestination(for: UUID.self) { RecipeDetailView(recipeID: $0) }
            .refreshable { await store.sync() }
            .sheet(isPresented: $showProfile) { ProfileEditorView() }
            .sheet(isPresented: $showSearch) { SearchView() }
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button { showSearch = true } label: { Image(systemName: "magnifyingglass") }
                        .accessibilityLabel("Search and add specs")
                }
                ToolbarItem(placement: .topBarTrailing) { GameStatusBar() }
            }
        }
    }

    private var header: some View {
        HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: 4) {
                Text(Theme.greeting()).font(.subheadline).foregroundStyle(.secondary)
                Text("What are we drinking?").font(.title.bold())
            }
            Spacer()
            Button { showProfile = true } label: {
                AvatarView(emoji: store.state.profileEmoji, colorHex: store.state.profileColor, size: 44)
            }
            .accessibilityLabel("Profile")
        }
        .padding(.top, 8)
    }

    private var updatesBanner: some View {
        Button { tab = .team } label: {
            HStack(spacing: 12) {
                Image(systemName: "bell.badge.fill").font(.title3).foregroundStyle(.white)
                    .frame(width: 44, height: 44).background(Circle().fill(Theme.gradient))
                VStack(alignment: .leading, spacing: 2) {
                    Text("\(store.unreadCount) update\(store.unreadCount == 1 ? "" : "s") from your team").font(.headline)
                    if let latest = store.changes.first {
                        Text("\(store.member(latest.memberId)?.displayName ?? "Someone") \(latest.kind.verb) \(latest.recipeName)")
                            .font(.subheadline).foregroundStyle(.secondary).lineLimit(1)
                    }
                }
                Spacer()
                Image(systemName: "chevron.right").foregroundStyle(.tertiary)
            }
            .padding(14)
            .card()
        }
        .buttonStyle(.plain)
    }

    private var quickActions: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Train Tonight").font(.title3.bold())
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 12) {
                    QuickAction(title: "Shake School", subtitle: "Record & get AI feedback", symbol: "video.fill") { tab = .practice }
                    QuickAction(title: "Rush Hour", subtitle: "Run a slammed bar", symbol: "timer") { tab = .practice }
                    QuickAction(title: "Spec Drill", subtitle: "Quiz the house menu", symbol: "rectangle.stack.fill") { tab = .practice }
                }
                .padding(.vertical, 4)
            }
        }
    }
}

struct QuickAction: View {
    let title: String
    let subtitle: String
    let symbol: String
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 10) {
                Image(systemName: symbol).font(.title3).foregroundStyle(.white)
                    .frame(width: 44, height: 44).background(RoundedRectangle(cornerRadius: 12).fill(Theme.gradient))
                Text(title).font(.headline)
                Text(subtitle).font(.caption).foregroundStyle(.secondary).lineLimit(2)
            }
            .frame(width: 150, alignment: .leading)
            .padding(14)
            .card()
        }
        .buttonStyle(.plain)
    }
}

struct FeaturedCard: View {
    let recipe: Recipe
    var body: some View {
        ZStack(alignment: .bottomLeading) {
            DrinkArt(recipe: recipe)
                .frame(height: 360)
            LinearGradient(colors: [.clear, .black.opacity(0.75)], startPoint: .center, endPoint: .bottom)
            VStack(alignment: .leading, spacing: 6) {
                Text(recipe.category.title.uppercased()).font(.caption.weight(.semibold)).kerning(1.2).foregroundStyle(.white.opacity(0.85))
                Text(recipe.name).font(.title.bold()).foregroundStyle(.white)
                Text(recipe.difficulty.title)
                    .font(.caption.weight(.medium)).foregroundStyle(.white)
                    .padding(.horizontal, 10).padding(.vertical, 5)
                    .background(Capsule().fill(.white.opacity(0.22)))
            }
            .padding(20)
        }
        .frame(height: 360)
        .clipShape(RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous))
        .shadow(color: .black.opacity(0.18), radius: 14, y: 8)
        .accessibilityElement(children: .combine)
    }
}

struct RecipeCard: View {
    @EnvironmentObject private var store: AppStore
    let recipe: Recipe
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ZStack(alignment: .bottomLeading) {
                DrinkArt(recipe: recipe).frame(height: 170)
                LinearGradient(colors: [.clear, .black.opacity(0.6)], startPoint: .center, endPoint: .bottom)
                Text(recipe.category.title.uppercased()).font(.caption2.weight(.semibold)).kerning(1).foregroundStyle(.white.opacity(0.9))
                    .padding(10)
                if store.isFavorite(recipe.id) {
                    Image(systemName: "heart.fill").foregroundStyle(Theme.pink).padding(10)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
                }
            }
            .frame(height: 170)
            .clipped()
            VStack(alignment: .leading, spacing: 4) {
                Text(recipe.name).font(.headline).lineLimit(1)
                Text(recipe.ingredientLine).font(.caption).foregroundStyle(.secondary).lineLimit(1)
            }
            .padding(12)
        }
        .card()
        .clipShape(RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous))
        .accessibilityElement(children: .combine)
    }
}
