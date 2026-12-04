import SwiftUI

enum AppTab: Hashable { case home, search, train, play, team }

struct RootView: View {
    @EnvironmentObject private var store: AppStore
    @State private var tab: AppTab = .home

    var body: some View {
        Group {
            if store.state.onboarded {
                TabView(selection: $tab) {
                    HomeView(tab: $tab)
                        .tabItem { Label("Home", systemImage: "house.fill") }
                        .tag(AppTab.home)
                    SearchView()
                        .tabItem { Label("Search", systemImage: "magnifyingglass") }
                        .tag(AppTab.search)
                    TrainView()
                        .tabItem { Label("Train", systemImage: "figure.strengthtraining.functional") }
                        .tag(AppTab.train)
                    PlayView()
                        .tabItem { Label("Play", systemImage: "gamecontroller.fill") }
                        .tag(AppTab.play)
                    TeamView()
                        .tabItem { Label("Team", systemImage: "person.3.fill") }
                        .badge(store.unreadCount)
                        .tag(AppTab.team)
                }
            } else {
                OnboardingView()
            }
        }
        .sheet(item: Binding(get: { store.openRecipeID.map(IdentifiedUUID.init) }, set: { store.openRecipeID = $0?.id })) { item in
            NavigationStack {
                RecipeDetailView(recipeID: item.id)
                    .toolbar {
                        ToolbarItem(placement: .cancellationAction) {
                            Button("Done") { store.openRecipeID = nil }
                        }
                    }
            }
        }
    }
}

struct IdentifiedUUID: Identifiable, Hashable {
    let id: UUID
}
