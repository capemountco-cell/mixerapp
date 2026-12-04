import SwiftUI

struct RecipeDetailView: View {
    @EnvironmentObject private var store: AppStore
    let recipeID: UUID
    @State private var checked: Set<UUID> = []
    @State private var showEditor = false
    @State private var showBuild = false
    @State private var showQuiz = false

    var body: some View {
        if let recipe = store.recipe(recipeID) {
            content(recipe)
        } else {
            ContentUnavailableView("Drink not found", systemImage: "wineglass", description: Text("It may have been removed from the menu."))
        }
    }

    private func content(_ recipe: Recipe) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                DrinkArt(recipe: recipe)
                    .frame(height: 380)
                    .overlay(alignment: .bottomLeading) {
                        Text(recipe.category.title)
                            .font(.caption.weight(.semibold)).foregroundStyle(.white)
                            .padding(.horizontal, 10).padding(.vertical, 5)
                            .background(Capsule().fill(.black.opacity(0.35)))
                            .padding(16)
                    }

                VStack(alignment: .leading, spacing: 22) {
                    VStack(alignment: .leading, spacing: 8) {
                        Text(recipe.name).font(.system(size: 36, weight: .bold, design: .serif))
                        Text(recipe.tagline).font(.body).foregroundStyle(.secondary)
                    }
                    editedBy(recipe)
                    metaRow(recipe)
                    Button { showBuild = true } label: {
                        Label("Watch it built step by step", systemImage: "cube.transparent")
                    }
                    .buttonStyle(PrimaryButtonStyle())
                    Divider()
                    ingredients(recipe)
                    instructions(recipe)
                    if !recipe.notes.isEmpty {
                        VStack(alignment: .leading, spacing: 8) {
                            Text("House Notes").font(.title3.bold())
                            Text(recipe.notes).font(.body)
                                .padding(14).frame(maxWidth: .infinity, alignment: .leading)
                                .background(RoundedRectangle(cornerRadius: 16).fill(Theme.accent.opacity(0.08)))
                        }
                    }
                    if let g = GarnishLibrary.guide(for: recipe.garnishKey) {
                        NavigationLink { GarnishDetailView(guide: g) } label: {
                            HStack {
                                Image(systemName: g.symbol).foregroundStyle(Color(hex: g.colorHex)).frame(width: 44, height: 44)
                                    .background(Circle().fill(Color(hex: g.colorHex).opacity(0.15)))
                                VStack(alignment: .leading) {
                                    Text("Garnish prep: \(g.name)").font(.headline)
                                    Text("Tools, cuts and storage").font(.caption).foregroundStyle(.secondary)
                                }
                                Spacer()
                                Image(systemName: "chevron.right").foregroundStyle(.tertiary)
                            }
                            .padding(12).card()
                        }
                        .buttonStyle(.plain)
                    }
                    MasteryRow(box: store.progress.cards[recipe.id]?.box ?? 0,
                               stars: store.game.stars("lesson-\(recipe.id.uuidString)"))
                    Button { showQuiz = true } label: { Label("Quiz me on this spec", systemImage: "rectangle.stack") }
                        .buttonStyle(SecondaryButtonStyle())
                    history(recipe)
                }
                .padding(20)
            }
        }
        .ignoresSafeArea(edges: .top)
        .toolbar {
            ToolbarItemGroup(placement: .topBarTrailing) {
                Button { store.toggleFavorite(recipe.id) } label: {
                    Image(systemName: store.isFavorite(recipe.id) ? "heart.fill" : "heart")
                }
                .accessibilityLabel(store.isFavorite(recipe.id) ? "Remove favorite" : "Favorite")
                ShareLink(item: shareText(recipe)) { Image(systemName: "square.and.arrow.up") }
                Button { showEditor = true } label: { Image(systemName: "pencil") }
                    .accessibilityLabel("Edit recipe")
            }
        }
        .sheet(isPresented: $showEditor) { RecipeEditorView(original: recipe) }
        .fullScreenCover(isPresented: $showBuild) { BuildGuideView(recipe: recipe) }
        .sheet(isPresented: $showQuiz) { NavigationStack { StudyView(focus: recipe) } }
    }

    @ViewBuilder
    private func editedBy(_ recipe: Recipe) -> some View {
        if let by = recipe.updatedBy, let member = store.member(by) {
            HStack(spacing: 10) {
                AvatarView(member: member, size: 32)
                Text("Spec set by **\(member.displayName)** · \(TimeAgo.string(recipe.updatedAt)) · v\(recipe.version)")
                    .font(.footnote).foregroundStyle(.secondary)
            }
        } else if recipe.version > 1 {
            Text("Version \(recipe.version)").font(.footnote).foregroundStyle(.secondary)
        }
    }

    private func metaRow(_ r: Recipe) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                meta(r.method.symbol, r.method.title)
                meta("wineglass", r.glass.title)
                meta("cube", r.ice.title)
                meta("chart.bar", r.difficulty.title)
            }
        }
    }

    private func meta(_ symbol: String, _ text: String) -> some View {
        Label(text, systemImage: symbol).font(.subheadline)
            .padding(.horizontal, 12).frame(minHeight: 36)
            .background(Capsule().stroke(Theme.chipBorder))
    }

    private func ingredients(_ r: Recipe) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Ingredients").font(.title3.bold())
            VStack(alignment: .leading, spacing: 0) {
                ForEach(r.ingredients) { ing in
                    Button {
                        if checked.contains(ing.id) { checked.remove(ing.id) } else { checked.insert(ing.id) }
                    } label: {
                        HStack(spacing: 12) {
                            Image(systemName: checked.contains(ing.id) ? "checkmark.circle.fill" : "circle")
                                .font(.title3).foregroundStyle(Theme.accent)
                            (Text(ing.amountText).bold() + Text("  ") + Text(ing.name))
                                .strikethrough(checked.contains(ing.id))
                                .foregroundStyle(checked.contains(ing.id) ? .secondary : .primary)
                            Spacer()
                        }
                        .frame(minHeight: 44)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
                if !r.garnish.isEmpty {
                    HStack(spacing: 12) {
                        Image(systemName: "leaf").font(.title3).foregroundStyle(Theme.accent)
                        Text("Garnish").bold() + Text("  ") + Text(r.garnish)
                        Spacer()
                    }
                    .frame(minHeight: 44)
                }
            }
            .padding(.horizontal, 16).padding(.vertical, 6)
            .background(RoundedRectangle(cornerRadius: 18).fill(Color(.secondarySystemBackground)))
        }
    }

    private func instructions(_ r: Recipe) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Instructions").font(.title3.bold())
            ForEach(Array(r.steps.enumerated()), id: \.offset) { i, step in
                HStack(alignment: .top, spacing: 12) {
                    Text("\(i + 1)").font(.subheadline.bold()).foregroundStyle(.white)
                        .frame(width: 28, height: 28).background(Circle().fill(Theme.gradient))
                    Text(step).font(.body).fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }

    @ViewBuilder
    private func history(_ r: Recipe) -> some View {
        let items = store.changes(for: r.id)
        if !items.isEmpty {
            VStack(alignment: .leading, spacing: 12) {
                Text("Change History").font(.title3.bold())
                ForEach(items.prefix(8)) { c in ChangeRow(change: c, showRecipe: false) }
            }
        }
    }

    private func shareText(_ r: Recipe) -> String {
        var s = "\(r.name)\n\(r.ingredients.map { "• \($0.amountText) \($0.name)" }.joined(separator: "\n"))"
        s += "\n\(r.method.title) · \(r.glass.title) · Garnish: \(r.garnish)\n— from Mixer"
        return s
    }
}

/// How well this spec is learned: lesson stars on the path plus spaced-repetition level.
struct MasteryRow: View {
    let box: Int
    let stars: Int

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: box >= 4 ? "crown.fill" : "crown").font(.title2).foregroundStyle(box >= 4 ? GameColor.tips : .secondary)
            VStack(alignment: .leading, spacing: 6) {
                Text(box >= 4 ? "Mastered" : box == 0 ? "Not learned yet" : "Learning").font(.headline)
                HStack(spacing: 4) {
                    ForEach(1...Leitner.maxBox, id: \.self) { i in
                        Capsule().fill(i <= box ? AnyShapeStyle(Theme.gradient) : AnyShapeStyle(Color(.tertiarySystemFill))).frame(height: 8)
                    }
                }
            }
            if stars > 0 {
                HStack(spacing: 2) {
                    ForEach(0..<3, id: \.self) { i in
                        Image(systemName: "star.fill").font(.caption).foregroundStyle(i < stars ? GameColor.tips : GameColor.locked)
                    }
                }
                .accessibilityLabel("\(stars) of 3 lesson stars")
            }
        }
        .padding(14)
        .card()
    }
}
