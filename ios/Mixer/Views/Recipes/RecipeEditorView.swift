import PhotosUI
import SwiftUI

/// Create or edit a house spec. With a team, saving notifies everyone with exactly what changed.
struct RecipeEditorView: View {
    @EnvironmentObject private var store: AppStore
    @Environment(\.dismiss) private var dismiss
    let original: Recipe?
    @State private var draft: Recipe
    @State private var amountTexts: [UUID: String] = [:]
    @State private var saving = false
    @State private var error: String?
    @State private var photoItem: PhotosPickerItem?
    @State private var uploadingPhoto = false
    @State private var confirmDelete = false
    @State private var color: Color

    init(original: Recipe?) {
        self.original = original
        let r = original ?? Recipe(name: "", ingredients: [Ingredient(amount: 2, unit: .oz, name: "")], steps: [""])
        _draft = State(initialValue: r)
        _color = State(initialValue: Color(hex: r.colorHex))
        var texts: [UUID: String] = [:]
        for i in r.ingredients { texts[i.id] = Fraction.format(i.amount) }
        _amountTexts = State(initialValue: texts)
    }

    private var cleaned: Recipe {
        var r = draft
        r.name = r.name.trimmingCharacters(in: .whitespaces)
        r.ingredients = r.ingredients.compactMap { ing in
            var i = ing
            i.name = i.name.trimmingCharacters(in: .whitespaces)
            if let t = amountTexts[i.id], let v = Fraction.parse(t) { i.amount = v }
            return i.name.isEmpty ? nil : i
        }
        r.steps = r.steps.map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
        r.colorHex = color.hexString
        return r
    }

    private var changeDetails: [ChangeDetail] {
        guard let original else { return [] }
        return RecipeDiff.details(old: original, new: cleaned)
    }

    private var canSave: Bool { !cleaned.name.isEmpty && !cleaned.ingredients.isEmpty && !saving && (original == nil || !changeDetails.isEmpty) }

    var body: some View {
        NavigationStack {
            Form {
                Section("Drink") {
                    TextField("Name (e.g. House Margarita)", text: $draft.name)
                        .font(.headline)
                    TextField("Short description", text: $draft.tagline, axis: .vertical)
                    Picker("Category", selection: $draft.category) { ForEach(DrinkCategory.allCases) { Text($0.title).tag($0) } }
                    Picker("Method", selection: $draft.method) { ForEach(MixMethod.allCases) { Text($0.title).tag($0) } }
                    Picker("Glass", selection: $draft.glass) { ForEach(Glass.allCases) { Text($0.title).tag($0) } }
                    Picker("Ice", selection: $draft.ice) { ForEach(IceType.allCases) { Text($0.title).tag($0) } }
                    Picker("Difficulty", selection: $draft.difficulty) { ForEach(Difficulty.allCases) { Text($0.title).tag($0) } }
                    ColorPicker("Drink color", selection: $color, supportsOpacity: false)
                    Toggle("Feature on Home", isOn: $draft.isFeatured)
                }

                Section {
                    ForEach($draft.ingredients) { $ing in
                        HStack(spacing: 8) {
                            TextField("Amt", text: Binding(get: { amountTexts[ing.id] ?? "" }, set: { amountTexts[ing.id] = $0 }))
                                .keyboardType(.decimalPad)
                                .frame(width: 52)
                                .multilineTextAlignment(.trailing)
                            Picker("", selection: $ing.unit) { ForEach(MeasureUnit.allCases) { Text($0.title).tag($0) } }
                                .labelsHidden()
                                .frame(width: 84)
                            TextField("Ingredient", text: $ing.name)
                        }
                        .frame(minHeight: 44)
                    }
                    .onDelete { draft.ingredients.remove(atOffsets: $0) }
                    .onMove { draft.ingredients.move(fromOffsets: $0, toOffset: $1) }
                    Button {
                        let i = Ingredient(amount: 1, unit: .oz, name: "")
                        amountTexts[i.id] = "1"
                        draft.ingredients.append(i)
                    } label: { Label("Add ingredient", systemImage: "plus.circle.fill") }
                } header: {
                    Text("Ingredients")
                } footer: {
                    Text("Amounts accept ¾, 3/4, 0.75 or 1 1/2.")
                }

                Section("Method steps") {
                    ForEach(draft.steps.indices, id: \.self) { i in
                        TextField("Step \(i + 1)", text: Binding(get: { i < draft.steps.count ? draft.steps[i] : "" },
                                                               set: { if i < draft.steps.count { draft.steps[i] = $0 } }), axis: .vertical)
                    }
                    .onDelete { draft.steps.remove(atOffsets: $0) }
                    Button { draft.steps.append("") } label: { Label("Add step", systemImage: "plus.circle.fill") }
                }

                Section("Garnish") {
                    TextField("Garnish (e.g. Salt rim, lime wheel)", text: $draft.garnish)
                    Picker("Prep guide", selection: Binding(get: { draft.garnishKey ?? "" }, set: { draft.garnishKey = $0.isEmpty ? nil : $0 })) {
                        Text("None").tag("")
                        ForEach(GarnishLibrary.all) { Text($0.name).tag($0.key) }
                    }
                }

                Section("House notes") {
                    TextField("Notes for the team", text: $draft.notes, axis: .vertical)
                }

                Section("Photo") {
                    PhotosPicker(selection: $photoItem, matching: .images) {
                        Label(draft.photoURL == nil ? "Add a photo" : "Replace photo", systemImage: "photo.on.rectangle.angled")
                    }
                    if uploadingPhoto { ProgressView("Uploading…") }
                    if draft.photoURL != nil {
                        Button("Remove photo", role: .destructive) { draft.photoURL = nil }
                    }
                }

                if original != nil {
                    Section {
                        if changeDetails.isEmpty {
                            Text("No changes yet").foregroundStyle(.secondary)
                        } else {
                            ForEach(changeDetails, id: \.self) { d in
                                Label(d.text, systemImage: "arrow.triangle.2.circlepath").font(.subheadline)
                            }
                        }
                    } header: {
                        Text("What will change")
                    } footer: {
                        Text(store.session == nil ? "Saved on this device." : "Everyone on \(store.session!.team.name) gets a notification with these changes.")
                    }
                    Section {
                        Button("Delete drink", role: .destructive) { confirmDelete = true }
                    }
                }
                if let error {
                    Section { Text(error).foregroundStyle(.red) }
                }
            }
            .navigationTitle(original == nil ? "New Drink" : "Edit Spec")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    if saving { ProgressView() } else { Button("Save") { Task { await save() } }.bold().disabled(!canSave) }
                }
                ToolbarItem(placement: .topBarLeading) { EditButton() }
            }
            .onChange(of: photoItem) { _, item in
                guard let item else { return }
                Task { await loadPhoto(item) }
            }
            .confirmationDialog("Delete \(draft.name)?", isPresented: $confirmDelete, titleVisibility: .visible) {
                Button("Delete", role: .destructive) {
                    Task {
                        if let original { try? await store.delete(recipe: original) }
                        dismiss()
                    }
                }
            }
        }
    }

    private func save() async {
        saving = true
        defer { saving = false }
        do {
            try await store.save(recipe: cleaned)
            dismiss()
        } catch {
            self.error = error.localizedDescription
        }
    }

    private func loadPhoto(_ item: PhotosPickerItem) async {
        uploadingPhoto = true
        defer { uploadingPhoto = false }
        guard let data = try? await item.loadTransferable(type: Data.self), let image = UIImage(data: data),
              let jpeg = image.resizedJPEG(maxDimension: 1400) else {
            error = "Couldn't read that photo."
            return
        }
        if store.session != nil {
            do { draft.photoURL = try await store.uploadPhoto(jpeg).absoluteString } catch { self.error = error.localizedDescription }
        } else {
            let url = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0].appendingPathComponent("\(draft.id.uuidString)-\(Int(Date().timeIntervalSince1970)).jpg")
            do { try jpeg.write(to: url); draft.photoURL = url.absoluteString } catch { self.error = error.localizedDescription }
        }
    }
}

extension UIImage {
    func resizedJPEG(maxDimension: CGFloat, quality: CGFloat = 0.8) -> Data? {
        let scale = min(1, maxDimension / max(size.width, size.height))
        let target = CGSize(width: size.width * scale, height: size.height * scale)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let img = UIGraphicsImageRenderer(size: target, format: format).image { _ in draw(in: CGRect(origin: .zero, size: target)) }
        return img.jpegData(compressionQuality: quality)
    }
}

extension Color {
    var hexString: String {
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        UIColor(self).getRed(&r, green: &g, blue: &b, alpha: &a)
        return String(format: "#%02X%02X%02X", Int(max(0, min(1, r)) * 255), Int(max(0, min(1, g)) * 255), Int(max(0, min(1, b)) * 255))
    }
}
