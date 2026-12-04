import Combine
import SwiftUI

struct RushSetupView: View {
    @EnvironmentObject private var store: AppStore
    var boss: PathNode? = nil
    @State private var level = 1
    @State private var referee = true
    @State private var playing = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                if let lvl = bossLevel {
                    VStack(alignment: .leading, spacing: 6) {
                        Label("Unit test", systemImage: "flame.fill").font(.caption.weight(.heavy)).textCase(.uppercase).foregroundStyle(GameColor.flame)
                        Text("Serve \(Boss.target(level: lvl)) drinks to pass").font(.title3.weight(.heavy))
                        Text("Tonight's menu: \(bossMenu). Two extra drinks with no walkouts earns 3 stars.")
                            .font(.subheadline).foregroundStyle(.secondary)
                    }
                    .padding(14)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(RoundedRectangle(cornerRadius: 16).fill(GameColor.flame.opacity(0.1)))
                }
                Text("Friday, 10 pm. The bar is filling up.").font(.title2.bold())
                Text("Guests order from your house menu. Tap a ticket, grab the right bottles, then pick the method, glass and garnish, and serve. Perfect drinks served fast earn the biggest tips. Three walkouts and your shift is over.")
                    .foregroundStyle(.secondary)
                if boss == nil {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Difficulty").font(.headline)
                    Picker("Level", selection: $level) {
                        ForEach(1...5, id: \.self) { Text(["Chill", "Steady", "Busy", "Slammed", "Chaos"][$0 - 1]).tag($0) }
                    }
                    .pickerStyle(.segmented)
                }
                }
                Toggle(isOn: $referee) {
                    VStack(alignment: .leading) {
                        Text("AI referee voice").font(.headline)
                        Text("Mixer Coach calls tickets and mistakes out loud").font(.caption).foregroundStyle(.secondary)
                    }
                }
                .tint(Theme.accent)
                Button { playing = true } label: { Label("Open the bar", systemImage: "door.left.hand.open") }
                    .buttonStyle(PrimaryButtonStyle())
            }
            .padding(20)
        }
        .navigationTitle("Rush Hour")
        .fullScreenCover(isPresented: $playing) {
            RushGameView(level: bossLevel ?? level, referee: referee, boss: boss)
        }
    }

    private var bossLevel: Int? {
        if let boss, case .boss(let lvl, _) = boss.kind { return lvl }
        return nil
    }

    private var bossMenu: String {
        guard let boss, case .boss(_, let ids) = boss.kind else { return "" }
        return ids.compactMap { store.recipe($0)?.name }.joined(separator: ", ")
    }
}

@MainActor
final class RushViewModel: ObservableObject {
    let engine: RushEngine
    @Published var tick = 0
    @Published var selectedSeat: Int?
    @Published var build = DrinkBuild()
    @Published var toast: (text: String, good: Bool)?
    @Published var over = false
    private var timer: AnyCancellable?
    var onEvent: ((RushEvent) -> Void)?

    init(menu: [Recipe], level: Int) {
        let usable = menu.filter { !$0.ingredients.isEmpty }
        engine = RushEngine(menu: Array(usable.shuffled().prefix(8)), config: .level(level))
    }

    func start() {
        timer = Timer.publish(every: 0.1, on: .main, in: .common).autoconnect().sink { [weak self] _ in self?.step() }
    }

    func stop() { timer?.cancel() }

    private func step() {
        for e in engine.tick(0.1) { handle(e) }
        tick += 1
        if engine.isOver { over = true; stop() }
    }

    func serve() {
        guard let seat = selectedSeat, let e = engine.serve(seat: seat, build: build) else { return }
        handle(e)
        if case .served = e { selectedSeat = nil; build = DrinkBuild() }
    }

    private func handle(_ e: RushEvent) {
        switch e {
        case .arrived(let o):
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
            if selectedSeat == nil { selectedSeat = o.seat }
        case .walkedOut(let o):
            UINotificationFeedbackGenerator().notificationOccurred(.error)
            show("\(o.guest) walked out!", good: false)
            if selectedSeat == o.seat { selectedSeat = nil; build = DrinkBuild() }
        case .served(_, let out):
            UINotificationFeedbackGenerator().notificationOccurred(.success)
            show(out.issues.isEmpty ? "Perfect! +$\(out.tip)" : "+$\(out.tip). \(out.issues.first ?? "")", good: true)
        case .sentBack(_, let out):
            UINotificationFeedbackGenerator().notificationOccurred(.warning)
            show("Sent back: \(out.issues.prefix(2).joined(separator: ", "))", good: false)
        case .shiftOver:
            break
        }
        onEvent?(e)
    }

    private func show(_ text: String, good: Bool) {
        toast = (text, good)
        let current = text
        DispatchQueue.main.asyncAfter(deadline: .now() + 2.2) { [weak self] in
            if self?.toast?.text == current { self?.toast = nil }
        }
    }
}

struct RushGameView: View {
    @EnvironmentObject private var store: AppStore
    @Environment(\.dismiss) private var dismiss
    @StateObject private var vm: RushViewModel
    @StateObject private var coach = CoachVoice()
    let referee: Bool
    let boss: PathNode?
    @State private var recorded = false
    @State private var bossStars = 0

    private var bossLevel: Int? {
        if let boss, case .boss(let lvl, _) = boss.kind { return lvl }
        return nil
    }

    init(level: Int, referee: Bool, boss: PathNode? = nil) {
        var menu = AppStore.shared.recipes
        if let boss, case .boss(_, let ids) = boss.kind {
            let picked = menu.filter { ids.contains($0.id) }
            if !picked.isEmpty { menu = picked }
        }
        _vm = StateObject(wrappedValue: RushViewModel(menu: menu, level: level))
        self.referee = referee
        self.boss = boss
    }

    var body: some View {
        let engine = vm.engine
        VStack(spacing: 12) {
            hud(engine)
            seats(engine)
            if let toast = vm.toast {
                Text(toast.text).font(.subheadline.bold()).foregroundStyle(.white)
                    .padding(.horizontal, 14).padding(.vertical, 8)
                    .background(Capsule().fill(toast.good ? Color.green : Color.red))
                    .transition(.scale.combined(with: .opacity))
            }
            station(engine)
        }
        .padding(.horizontal, 16)
        .padding(.top, 8)
        .animation(.spring(duration: 0.3), value: vm.toast?.text)
        .onAppear {
            vm.onEvent = { e in refereeCall(e) }
            vm.start()
            if referee {
                coach.start(mode: .referee, userName: store.state.profileName, houseSpecs: store.houseSpecsText,
                            context: "Rush Hour shift starting. Menu tonight: \(engine.menu.map(\.name).joined(separator: ", ")).",
                            firstMessage: "Doors are open! I'm calling tickets tonight. Let's get it.")
            }
        }
        .onDisappear { vm.stop(); coach.stop() }
        .sheet(isPresented: $vm.over) { summary(engine).interactiveDismissDisabled() }
    }

    private func refereeCall(_ e: RushEvent) {
        guard referee else { return }
        let engine = vm.engine
        switch e {
        case .arrived(let o):
            coach.contextualUpdate("New ticket: \(o.guest) at seat \(o.seat + 1) ordered a \(engine.recipe(for: o)?.name ?? "drink").")
        case .walkedOut(let o):
            coach.contextualUpdate("\(o.guest) got tired of waiting and walked out. Walkouts: \(engine.walkouts) of 3.")
        case .served(let o, let out):
            coach.contextualUpdate("Served \(engine.recipe(for: o)?.name ?? "a drink") to \(o.guest). Accuracy \(Int(out.accuracy * 100))%, tip $\(out.tip). \(out.issues.isEmpty ? "Perfect spec." : "Mistakes: " + out.issues.joined(separator: "; "))")
        case .sentBack(let o, let out):
            coach.contextualUpdate("\(o.guest) sent back the \(engine.recipe(for: o)?.name ?? "drink"): \(out.issues.joined(separator: "; ")).")
        case .shiftOver(let score):
            coach.contextualUpdate("Shift over. Final tips $\(score), \(engine.served) served, \(engine.perfect) perfect, \(engine.walkouts) walkouts. Give a quick wrap-up.")
        }
    }

    private func hud(_ e: RushEngine) -> some View {
        HStack {
            Button { vm.stop(); coach.stop(); dismiss() } label: {
                Image(systemName: "xmark").font(.headline).frame(width: 44, height: 44).background(Circle().fill(Color(.secondarySystemBackground)))
            }
            .accessibilityLabel("Quit shift")
            Spacer()
            Label("\(Int(max(0, e.config.shiftLength - e.time)))s", systemImage: "clock").font(.headline.monospacedDigit())
            Spacer()
            Text("$\(e.score)").font(.title2.bold()).foregroundStyle(Theme.accent)
            Spacer()
            HStack(spacing: 2) {
                ForEach(0..<e.config.maxWalkouts, id: \.self) { i in
                    Image(systemName: i < e.config.maxWalkouts - e.walkouts ? "heart.fill" : "heart").foregroundStyle(Theme.pink)
                }
            }
            if referee {
                Image(systemName: coach.status == .speaking ? "speaker.wave.3.fill" : "speaker.fill").foregroundStyle(.secondary).frame(width: 30)
            }
        }
    }

    private func seats(_ e: RushEngine) -> some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: min(3, e.config.seats)), spacing: 8) {
            ForEach(0..<e.config.seats, id: \.self) { seat in
                let order = e.orders[seat]
                Button {
                    if order != nil { vm.selectedSeat = seat; vm.build = DrinkBuild() }
                } label: {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Seat \(seat + 1)").font(.caption2.weight(.semibold)).foregroundStyle(.secondary)
                        if let order, let r = e.recipe(for: order) {
                            Text(order.guest).font(.caption.bold())
                            Text(r.name).font(.subheadline.bold()).lineLimit(1).minimumScaleFactor(0.7)
                            ProgressView(value: order.patienceFraction(at: e.time))
                                .tint(order.patienceFraction(at: e.time) > 0.5 ? .green : order.patienceFraction(at: e.time) > 0.25 ? .orange : .red)
                        } else {
                            Text("Empty").font(.subheadline).foregroundStyle(.tertiary)
                            Spacer(minLength: 0)
                        }
                    }
                    .padding(10)
                    .frame(maxWidth: .infinity, minHeight: 84, alignment: .topLeading)
                    .background(RoundedRectangle(cornerRadius: 14).fill(vm.selectedSeat == seat ? Theme.accent.opacity(0.12) : Color(.secondarySystemBackground)))
                    .overlay(RoundedRectangle(cornerRadius: 14).stroke(vm.selectedSeat == seat ? Theme.accent : .clear, lineWidth: 2))
                }
                .buttonStyle(.plain)
            }
        }
    }

    private func station(_ e: RushEngine) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            if let seat = vm.selectedSeat, let order = e.orders[seat], let r = e.recipe(for: order) {
                Text("Building: \(r.name) for \(order.guest)").font(.headline)
            } else {
                Text("Tap a ticket to start a drink").font(.headline).foregroundStyle(.secondary)
            }
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    Text("Bottles").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                    FlowLayout(spacing: 6) {
                        ForEach(e.rail, id: \.self) { name in
                            let key = name.normalizedKey
                            let on = vm.build.ingredients.contains(key)
                            Button {
                                if on { vm.build.ingredients.remove(key) } else { vm.build.ingredients.insert(key) }
                            } label: {
                                Text(name).font(.footnote.weight(.medium))
                                    .padding(.horizontal, 10).frame(minHeight: 36)
                                    .foregroundStyle(on ? .white : .primary)
                                    .background(Capsule().fill(on ? AnyShapeStyle(Theme.gradient) : AnyShapeStyle(Color(.secondarySystemBackground))))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    Text("Method").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                    FlowLayout(spacing: 6) {
                        ForEach(MixMethod.allCases) { m in
                            Chip(title: m.title, selected: vm.build.method == m) { vm.build.method = m }
                        }
                    }
                    Text("Glass").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                    FlowLayout(spacing: 6) {
                        ForEach(Glass.allCases) { g in
                            Chip(title: g.title, selected: vm.build.glass == g) { vm.build.glass = g }
                        }
                    }
                    Toggle("Garnished", isOn: $vm.build.garnished).tint(Theme.accent).font(.headline)
                }
            }
            HStack(spacing: 12) {
                Button("Dump it") { vm.build = DrinkBuild() }.buttonStyle(SecondaryButtonStyle()).frame(width: 120)
                Button { vm.serve() } label: { Label("Serve", systemImage: "hand.raised.fill") }
                    .buttonStyle(PrimaryButtonStyle(enabled: vm.selectedSeat != nil && !vm.build.isEmpty))
                    .disabled(vm.selectedSeat == nil || vm.build.isEmpty)
            }
            .padding(.bottom, 8)
        }
    }

    private func summary(_ e: RushEngine) -> some View {
        VStack(spacing: 16) {
            Text("Last call!").font(.largeTitle.bold())
            Text("$\(e.score) in tips").font(.title).foregroundStyle(Theme.accent)
            HStack(spacing: 28) {
                VStack { Text("\(e.served)").font(.title2.bold()); Text("served").font(.caption) }
                VStack { Text("\(e.perfect)").font(.title2.bold()); Text("perfect").font(.caption) }
                VStack { Text("\(e.walkouts)").font(.title2.bold()); Text("walkouts").font(.caption) }
            }
            if let lvl = bossLevel {
                if bossStars > 0 {
                    HStack(spacing: 4) {
                        ForEach(0..<3, id: \.self) { i in
                            Image(systemName: "star.fill").font(.title2).foregroundStyle(i < bossStars ? GameColor.tips : GameColor.locked)
                        }
                    }
                    Text("Unit passed!").font(.headline).foregroundStyle(GameColor.correct)
                } else {
                    Text("You needed \(Boss.target(level: lvl)) drinks served. Try again.").font(.subheadline).foregroundStyle(.secondary)
                }
            }
            if e.score >= store.progress.bestRushScore && e.score > 0 {
                Label("New personal best!", systemImage: "trophy.fill").foregroundStyle(.orange).font(.headline)
            }
            Button("Close out") { coach.stop(); dismiss() }.buttonStyle(PrimaryButtonStyle())
        }
        .padding(24)
        .presentationDetents([.medium])
        .onAppear {
            guard !recorded else { return }
            recorded = true
            bossStars = store.recordRush(score: e.score, served: e.served, walkouts: e.walkouts, boss: boss)
        }
    }
}
