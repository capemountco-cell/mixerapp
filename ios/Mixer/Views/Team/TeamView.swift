import SwiftUI
import UserNotifications

struct TeamView: View {
    @EnvironmentObject private var store: AppStore
    @State private var showProfile = false
    @State private var notificationsAllowed = true

    var body: some View {
        NavigationStack {
            Group {
                if let session = store.session {
                    feed(session)
                } else {
                    ScrollView { JoinOrCreateView().padding(20) }
                }
            }
            .navigationTitle(store.session?.team.name ?? "Your Team")
            .navigationDestination(for: UUID.self) { RecipeDetailView(recipeID: $0) }
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button { showProfile = true } label: {
                        AvatarView(emoji: store.state.profileEmoji, colorHex: store.state.profileColor, size: 34)
                    }
                    .accessibilityLabel("Profile")
                }
            }
            .sheet(isPresented: $showProfile) { ProfileEditorView() }
            .task {
                let settings = await UNUserNotificationCenter.current().notificationSettings()
                notificationsAllowed = settings.authorizationStatus == .authorized || settings.authorizationStatus == .provisional
            }
        }
    }

    private func feed(_ session: TeamSession) -> some View {
        List {
            Section {
                VStack(alignment: .leading, spacing: 14) {
                    HStack {
                        VStack(alignment: .leading, spacing: 4) {
                            Text("Invite code").font(.caption).foregroundStyle(.secondary)
                            Text(session.team.joinCode).font(.system(.title, design: .monospaced).bold()).kerning(4)
                        }
                        Spacer()
                        ShareLink(item: "Join our bar team on Mixer. Code: \(session.team.joinCode)") {
                            Label("Invite", systemImage: "person.badge.plus").font(.subheadline.weight(.semibold))
                                .padding(.horizontal, 14).frame(minHeight: 44)
                                .background(Capsule().fill(Theme.accent.opacity(0.12)))
                        }
                    }
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 14) {
                            ForEach(store.members) { m in
                                VStack(spacing: 4) {
                                    AvatarView(member: m, size: 48)
                                    Text(m.displayName).font(.caption2).lineLimit(1)
                                    if m.isManager { Text("Manager").font(.system(size: 9, weight: .semibold)).foregroundStyle(Theme.accent) }
                                }
                                .frame(width: 64)
                            }
                        }
                    }
                }
                .padding(.vertical, 6)
            }
            if !notificationsAllowed {
                Section {
                    Button {
                        Task {
                            notificationsAllowed = await Notifier.requestAuthorization()
                            if !notificationsAllowed, let url = URL(string: UIApplication.openSettingsURLString) { await UIApplication.shared.open(url) }
                        }
                    } label: {
                        Label("Turn on notifications so you hear about spec changes", systemImage: "bell.badge")
                    }
                }
            }
            Section("Updates") {
                if store.changes.isEmpty {
                    Text("No changes yet. When anyone edits or adds a drink, it shows up here and everyone gets a notification.")
                        .font(.subheadline).foregroundStyle(.secondary)
                }
                ForEach(store.changes) { c in
                    if c.kind != .deleted && c.kind != .photo && store.recipe(c.recipeId) != nil {
                        NavigationLink(value: c.recipeId) { ChangeRow(change: c, showRecipe: true) }
                    } else {
                        ChangeRow(change: c, showRecipe: true)
                    }
                }
            }
        }
        .refreshable { await store.sync() }
        .onAppear { store.markFeedRead() }
        .onChange(of: store.changes.count) { _, _ in store.markFeedRead() }
        .overlay(alignment: .bottom) {
            if let err = store.lastError {
                Text(err).font(.caption).padding(8).background(Capsule().fill(.ultraThinMaterial)).padding()
            }
        }
    }
}

struct ChangeRow: View {
    @EnvironmentObject private var store: AppStore
    let change: RecipeChange
    var showRecipe = true

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            AvatarView(member: store.member(change.memberId), size: 40)
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 4) {
                    Text(store.member(change.memberId)?.displayName ?? "Someone").font(.subheadline.bold())
                    Text(change.kind.verb).font(.subheadline)
                    if showRecipe { Text(change.recipeName).font(.subheadline.bold()).lineLimit(1) }
                }
                if change.kind == .edited || change.kind == .photo {
                    if change.details.isEmpty {
                        Text(change.summary).font(.subheadline).foregroundStyle(.secondary)
                    } else {
                        ForEach(change.details.prefix(4), id: \.self) { d in
                            Text("• \(d.text)").font(.subheadline).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                        }
                    }
                } else if change.kind == .added {
                    Text("New on the menu").font(.subheadline).foregroundStyle(.secondary)
                }
                Text(TimeAgo.string(change.createdAt)).font(.caption).foregroundStyle(.tertiary)
            }
            Spacer(minLength: 0)
            Image(systemName: change.kind.symbol).foregroundStyle(Theme.accent)
        }
        .padding(.vertical, 4)
        .accessibilityElement(children: .combine)
    }
}

struct JoinOrCreateView: View {
    @EnvironmentObject private var store: AppStore
    @State private var teamName = ""
    @State private var code = ""
    @State private var busy = false
    @State private var error: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            Text("Train together").font(.title2.bold())
            Text("Your team shares one set of house specs. When anyone changes a drink (\"½ oz less syrup\") or adds one, everyone gets notified and sees who made the change.")
                .font(.subheadline).foregroundStyle(.secondary)
            VStack(alignment: .leading, spacing: 10) {
                Text("Start a bar").font(.headline)
                TextField("Bar name (e.g. The Velvet Room)", text: $teamName)
                    .textFieldStyle(.roundedBorder)
                Button {
                    Task { await run { try await store.createTeam(name: teamName.trimmingCharacters(in: .whitespaces)) } }
                } label: { Text("Create team") }
                    .buttonStyle(PrimaryButtonStyle(enabled: !teamName.trimmingCharacters(in: .whitespaces).isEmpty))
                    .disabled(teamName.trimmingCharacters(in: .whitespaces).isEmpty || busy)
            }
            .padding(16).card()
            VStack(alignment: .leading, spacing: 10) {
                Text("Join with a code").font(.headline)
                TextField("6-letter code", text: $code)
                    .textInputAutocapitalization(.characters)
                    .autocorrectionDisabled()
                    .font(.system(.title3, design: .monospaced))
                    .textFieldStyle(.roundedBorder)
                Button {
                    Task { await run { try await store.joinTeam(code: code.trimmingCharacters(in: .whitespaces)) } }
                } label: { Text("Join team") }
                    .buttonStyle(SecondaryButtonStyle())
                    .disabled(code.trimmingCharacters(in: .whitespaces).count < 6 || busy)
            }
            .padding(16).card()
            if busy { ProgressView().frame(maxWidth: .infinity) }
            if let error { Text(error).font(.footnote).foregroundStyle(.red) }
        }
    }

    private func run(_ work: () async throws -> Void) async {
        busy = true
        defer { busy = false }
        do {
            try await work()
            error = nil
            _ = await Notifier.requestAuthorization()
        } catch {
            self.error = error.localizedDescription
        }
    }
}

struct ProfileEditorView: View {
    @EnvironmentObject private var store: AppStore
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var emoji = "🍸"
    @State private var color = "#D9468F"
    @State private var confirmLeave = false

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    HStack {
                        Spacer()
                        AvatarView(emoji: emoji, colorHex: color, size: 96)
                        Spacer()
                    }
                    .listRowBackground(Color.clear)
                }
                Section("Name") { TextField("Your name", text: $name) }
                Section("Avatar") {
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 8), spacing: 10) {
                        ForEach(Theme.avatarEmojis, id: \.self) { e in
                            Button { emoji = e } label: {
                                Text(e).font(.title2).frame(width: 40, height: 44)
                                    .background(RoundedRectangle(cornerRadius: 10).fill(emoji == e ? Theme.accent.opacity(0.18) : .clear))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    HStack(spacing: 10) {
                        ForEach(Theme.avatarColors, id: \.self) { c in
                            Button { color = c } label: {
                                Circle().fill(Color(hex: c)).frame(width: 32, height: 32)
                                    .overlay(Circle().stroke(Color.primary, lineWidth: color == c ? 3 : 0))
                                    .frame(width: 44, height: 44)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
                if let session = store.session {
                    Section("Team") {
                        LabeledContent("Team", value: session.team.name)
                        LabeledContent("Role", value: session.member.isManager ? "Manager" : "Bartender")
                        Button("Leave team", role: .destructive) { confirmLeave = true }
                    }
                }
            }
            .navigationTitle("Profile")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        Task {
                            await store.updateProfile(name: name.trimmingCharacters(in: .whitespaces), emoji: emoji, color: color)
                            dismiss()
                        }
                    }
                    .bold()
                    .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
            .onAppear {
                name = store.state.profileName
                emoji = store.state.profileEmoji
                color = store.state.profileColor
            }
            .confirmationDialog("Leave your team? You'll stop getting spec updates.", isPresented: $confirmLeave, titleVisibility: .visible) {
                Button("Leave team", role: .destructive) { Task { await store.leaveTeam(); dismiss() } }
            }
        }
    }
}
