import SwiftUI

enum AppTab: Hashable { case learn, menu, practice, league, team }

struct RootView: View {
    @EnvironmentObject private var store: AppStore
    @State private var tab: AppTab = .learn

    var body: some View {
        Group {
            if store.state.onboarded {
                TabView(selection: $tab) {
                    LearnView()
                        .tabItem { Label("Learn", systemImage: "point.topleft.down.to.point.bottomright.curvepath.fill") }
                        .tag(AppTab.learn)
                    HomeView(tab: $tab)
                        .tabItem { Label("Menu", systemImage: "menucard.fill") }
                        .tag(AppTab.menu)
                    TrainView(tab: $tab)
                        .tabItem { Label("Practice", systemImage: "dumbbell.fill") }
                        .badge(store.unclaimedQuests)
                        .tag(AppTab.practice)
                    LeagueView(tab: $tab)
                        .tabItem { Label("League", systemImage: "trophy.fill") }
                        .tag(AppTab.league)
                    TeamView()
                        .tabItem { Label("Team", systemImage: "person.3.fill") }
                        .badge(store.unreadCount)
                        .tag(AppTab.team)
                }
                .gameToasts()
                .onChange(of: store.openTab) { _, t in
                    if let t { tab = t; store.openTab = nil }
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
