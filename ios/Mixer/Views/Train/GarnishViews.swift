import PhotosUI
import SwiftUI

struct GarnishListView: View {
    @EnvironmentObject private var store: AppStore

    var body: some View {
        List {
            ForEach(GarnishGroup.allCases) { group in
                let items = GarnishLibrary.all.filter { $0.group == group }
                if !items.isEmpty {
                    Section(group.rawValue) {
                        ForEach(items) { g in
                            NavigationLink { GarnishDetailView(guide: g) } label: {
                                HStack(spacing: 14) {
                                    GarnishThumb(guide: g, url: store.garnishPhotoURL(g.key)).frame(width: 52, height: 52)
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(g.name).font(.headline)
                                        Text("\(g.tools.first ?? "") · keeps \(g.shelfLife.lowercased())").font(.caption).foregroundStyle(.secondary)
                                    }
                                }
                                .frame(minHeight: 56)
                            }
                        }
                    }
                }
            }
        }
        .navigationTitle("Garnish Academy")
    }
}

struct GarnishThumb: View {
    let guide: GarnishGuide
    let url: URL?
    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 12).fill(Color(hex: guide.colorHex).opacity(0.15))
            if let url {
                AsyncImage(url: url) { img in img.resizable().scaledToFill() } placeholder: { ProgressView() }
            } else {
                Canvas { gc, size in
                    IsoRenderer.garnish(gc, guide.name, at: CGPoint(x: size.width / 2, y: size.height * 0.58), size: min(size.width, size.height) * 0.75)
                }
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 12))
    }
}

struct GarnishDetailView: View {
    @EnvironmentObject private var store: AppStore
    let guide: GarnishGuide
    @State private var photoItem: PhotosPickerItem?
    @State private var uploading = false
    @State private var error: String?

    private var usedIn: [Recipe] { store.recipes.filter { $0.garnishKey == guide.key } }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                GarnishThumb(guide: guide, url: store.garnishPhotoURL(guide.key))
                    .frame(height: 260)
                    .clipShape(RoundedRectangle(cornerRadius: Theme.cardRadius))
                    .overlay(alignment: .bottomTrailing) {
                        PhotosPicker(selection: $photoItem, matching: .images) {
                            Label(uploading ? "Uploading…" : "Update prep photo", systemImage: "camera.fill")
                                .font(.subheadline.weight(.semibold)).foregroundStyle(.white)
                                .padding(.horizontal, 14).frame(minHeight: 44)
                                .background(Capsule().fill(.black.opacity(0.55)))
                        }
                        .disabled(uploading)
                        .padding(12)
                    }
                if let photo = store.state.garnishPhotos[guide.key], let m = store.member(photo.updatedBy) {
                    HStack(spacing: 8) {
                        AvatarView(member: m, size: 26)
                        Text("Photo by \(m.displayName) · \(TimeAgo.string(photo.updatedAt))").font(.footnote).foregroundStyle(.secondary)
                    }
                }
                if let error { Text(error).font(.footnote).foregroundStyle(.red) }

                Text(guide.name).font(.system(size: 32, weight: .bold, design: .serif))
                HStack(spacing: 10) {
                    infoPill("clock", "Keeps \(guide.shelfLife.lowercased())")
                    infoPill("refrigerator", guide.storage)
                }

                section("Tools") {
                    FlowLayout(spacing: 8) { ForEach(guide.tools, id: \.self) { IngredientPill(text: $0).font(.subheadline) } }
                }
                section("How to prep") {
                    ForEach(Array(guide.steps.enumerated()), id: \.offset) { i, step in
                        HStack(alignment: .top, spacing: 12) {
                            Text("\(i + 1)").font(.subheadline.bold()).foregroundStyle(.white)
                                .frame(width: 28, height: 28).background(Circle().fill(Theme.gradient))
                            Text(step).fixedSize(horizontal: false, vertical: true)
                        }
                    }
                }
                section("Pro tips") {
                    ForEach(guide.tips, id: \.self) { Label($0, systemImage: "lightbulb.fill").font(.subheadline) }
                }
                if !usedIn.isEmpty {
                    section("Used in") {
                        ForEach(usedIn) { r in
                            NavigationLink { RecipeDetailView(recipeID: r.id) } label: {
                                HStack { Text(r.name).font(.headline); Spacer(); Image(systemName: "chevron.right").foregroundStyle(.tertiary) }
                                    .frame(minHeight: 44)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }
            .padding(20)
        }
        .navigationBarTitleDisplayMode(.inline)
        .onChange(of: photoItem) { _, item in
            guard let item else { return }
            Task { await upload(item) }
        }
    }

    private func upload(_ item: PhotosPickerItem) async {
        uploading = true
        defer { uploading = false; photoItem = nil }
        guard let data = try? await item.loadTransferable(type: Data.self), let img = UIImage(data: data),
              let jpeg = img.resizedJPEG(maxDimension: 1400) else { error = "Couldn't read that photo."; return }
        do {
            try await store.setGarnishPhoto(jpeg, guide: guide)
            error = nil
        } catch {
            self.error = error.localizedDescription
        }
    }

    private func infoPill(_ symbol: String, _ text: String) -> some View {
        Label(text, systemImage: symbol).font(.caption).lineLimit(2)
            .padding(.horizontal, 10).padding(.vertical, 8)
            .background(Capsule().fill(Color(.secondarySystemBackground)))
    }

    private func section<C: View>(_ title: String, @ViewBuilder _ content: () -> C) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title).font(.title3.bold())
            content()
        }
    }
}

struct PrepListView: View {
    @EnvironmentObject private var store: AppStore

    private var lines: [PrepPlanner.Line] { PrepPlanner.plan(menu: store.recipes, expectedDrinks: store.state.expectedDrinks) }

    var body: some View {
        List {
            Section {
                Picker("Tonight", selection: Binding(get: { store.state.expectedDrinks }, set: { v in store.update { $0.expectedDrinks = v } })) {
                    Text("Slow").tag(60)
                    Text("Normal").tag(120)
                    Text("Busy").tag(250)
                    Text("Slammed").tag(400)
                }
                .pickerStyle(.segmented)
                Stepper("About \(store.state.expectedDrinks) drinks", value: Binding(get: { store.state.expectedDrinks }, set: { v in store.update { $0.expectedDrinks = v } }), in: 20...1000, step: 10)
            } footer: {
                Text("Counts are spread across your menu, plus a 20% buffer.")
            }
            Section("Prep list") {
                ForEach(lines) { line in
                    Button {
                        store.togglePrep(line.key)
                        if lines.allSatisfy({ store.prepChecked($0.key) }) { store.recordPrepDone() }
                    } label: {
                        HStack(spacing: 12) {
                            Image(systemName: store.prepChecked(line.key) ? "checkmark.circle.fill" : "circle")
                                .font(.title3).foregroundStyle(Theme.accent)
                            VStack(alignment: .leading, spacing: 2) {
                                Text("\(line.count) × \(line.name)").font(.headline).strikethrough(store.prepChecked(line.key))
                                Text("Pull about \(line.units) \(line.unitName)").font(.caption).foregroundStyle(.secondary)
                            }
                            Spacer()
                            if let g = GarnishLibrary.guide(for: line.key) {
                                NavigationLink { GarnishDetailView(guide: g) } label: { Image(systemName: "info.circle") }
                                    .frame(width: 44, height: 44)
                            }
                        }
                        .frame(minHeight: 52)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .navigationTitle("Shift Prep")
    }
}
