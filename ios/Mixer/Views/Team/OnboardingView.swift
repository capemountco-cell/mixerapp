import SwiftUI

struct OnboardingView: View {
    @EnvironmentObject private var store: AppStore
    @State private var page = 0
    @State private var name = ""
    @State private var emoji = "🍸"
    @State private var color = "#D9468F"

    var body: some View {
        TabView(selection: $page) {
            welcome.tag(0)
            profile.tag(1)
            team.tag(2)
        }
        .tabViewStyle(.page(indexDisplayMode: .never))
        .animation(.easeInOut, value: page)
        .background(Color(.systemBackground))
    }

    private var welcome: some View {
        VStack(spacing: 24) {
            Spacer()
            ZStack {
                RoundedRectangle(cornerRadius: 40, style: .continuous).fill(Theme.gradient).frame(width: 150, height: 150)
                    .shadow(color: Theme.accent.opacity(0.4), radius: 24, y: 10)
                ShakerFigure(strokesPerSecond: 2.5).frame(width: 130, height: 130).colorInvert().opacity(0.9)
            }
            Text("Mixer").font(.system(size: 52, weight: .heavy, design: .rounded))
            Text("Train like the best bar in town. Learn the shake, nail every spec, run the rush, and keep the whole team on one standard.")
                .font(.body).foregroundStyle(.secondary).multilineTextAlignment(.center).padding(.horizontal, 32)
            Spacer()
            Button("Get started") { page = 1 }.buttonStyle(PrimaryButtonStyle()).padding(.horizontal, 24)
            Spacer().frame(height: 24)
        }
    }

    private var profile: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                Text("Who's behind the bar?").font(.largeTitle.bold()).padding(.top, 40)
                Text("Your teammates see this avatar next to every change you make to a spec.").foregroundStyle(.secondary)
                HStack { Spacer(); AvatarView(emoji: emoji, colorHex: color, size: 110); Spacer() }
                TextField("Your name", text: $name)
                    .font(.title3)
                    .padding(.horizontal, 16).frame(minHeight: 52)
                    .background(RoundedRectangle(cornerRadius: 14).fill(Color(.secondarySystemBackground)))
                    .textContentType(.givenName)
                LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 8), spacing: 10) {
                    ForEach(Theme.avatarEmojis, id: \.self) { e in
                        Button { emoji = e } label: {
                            Text(e).font(.title2).frame(width: 40, height: 44)
                                .background(RoundedRectangle(cornerRadius: 10).fill(emoji == e ? Theme.accent.opacity(0.18) : .clear))
                        }
                        .buttonStyle(.plain)
                    }
                }
                HStack(spacing: 8) {
                    ForEach(Theme.avatarColors, id: \.self) { c in
                        Button { color = c } label: {
                            Circle().fill(Color(hex: c)).frame(width: 32, height: 32)
                                .overlay(Circle().stroke(Color.primary, lineWidth: color == c ? 3 : 0))
                                .frame(width: 44, height: 44)
                        }
                        .buttonStyle(.plain)
                    }
                }
                Button("Continue") {
                    store.update { s in
                        s.profileName = name.trimmingCharacters(in: .whitespaces)
                        s.profileEmoji = emoji
                        s.profileColor = color
                    }
                    page = 2
                }
                .buttonStyle(PrimaryButtonStyle(enabled: !name.trimmingCharacters(in: .whitespaces).isEmpty))
                .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty)
            }
            .padding(24)
        }
    }

    private var team: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                JoinOrCreateView().padding(.top, 40)
                Button("Skip for now, practise solo") {
                    store.update { $0.onboarded = true }
                    Task { _ = await Notifier.requestAuthorization() }
                }
                .frame(maxWidth: .infinity, minHeight: 44)
                .foregroundStyle(.secondary)
            }
            .padding(24)
        }
    }
}
