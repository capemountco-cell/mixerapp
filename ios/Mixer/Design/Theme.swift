import SwiftUI

enum Theme {
    static let accent = Color(hex: "#D9468F")
    static let purple = Color(hex: "#8E3FE0")
    static let pink = Color(hex: "#F04880")
    static let gradient = LinearGradient(colors: [pink, Color(hex: "#7C3AED")], startPoint: .topLeading, endPoint: .bottomTrailing)
    static let cardRadius: CGFloat = 22
    static let chipBorder = Color(.separator)
    static let avatarColors = ["#D9468F", "#8E3FE0", "#F57C00", "#2E7D32", "#1565C0", "#C62828", "#00897B", "#6D4C41"]
    static let avatarEmojis = ["🍸", "🍹", "🥃", "🍋", "🍒", "🌿", "🧊", "🍊", "🥂", "🍾", "😎", "🦊", "🐙", "🌶️", "⭐️", "🔥"]

    static func greeting(for date: Date = Date()) -> String {
        let h = Calendar.current.component(.hour, from: date)
        switch h {
        case 5..<12: return "Good Morning ☀️"
        case 12..<17: return "Good Afternoon 🌤️"
        default: return "Good Evening 🌙"
        }
    }
}

/// Capsule filter chip like the reference ("Cocktail", "Mocktail", "Shake").
struct Chip: View {
    let title: String
    var selected = false
    var action: () -> Void = {}

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.subheadline.weight(.medium))
                .padding(.horizontal, 20)
                .frame(minHeight: 44)
                .foregroundStyle(selected ? Color.white : Color.primary)
                .background(Capsule().fill(selected ? AnyShapeStyle(Theme.gradient) : AnyShapeStyle(Color(.systemBackground))))
                .overlay(Capsule().stroke(selected ? Color.clear : Theme.chipBorder, lineWidth: 1))
        }
        .buttonStyle(.plain)
        .sensoryFeedback(.selection, trigger: selected)
    }
}

/// Small gray ingredient pill like "1/2 oz. Cynar".
struct IngredientPill: View {
    let text: String
    var body: some View {
        Text(text)
            .font(.caption2)
            .foregroundStyle(.secondary)
            .lineLimit(1)
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(Capsule().fill(Color(.secondarySystemBackground)))
    }
}

struct SectionHeader: View {
    let title: String
    var trailing: String?
    var action: (() -> Void)?

    var body: some View {
        HStack {
            Text(title).font(.title3.bold())
            Spacer()
            if let trailing, let action {
                Button(trailing, action: action).font(.subheadline.weight(.semibold)).tint(Theme.accent)
                    .frame(minHeight: 44)
            }
        }
    }
}

struct AvatarView: View {
    let emoji: String
    let colorHex: String
    var size: CGFloat = 36

    var body: some View {
        Text(emoji)
            .font(.system(size: size * 0.52))
            .frame(width: size, height: size)
            .background(Circle().fill(Color(hex: colorHex).opacity(0.2)))
            .overlay(Circle().stroke(Color(hex: colorHex), lineWidth: max(1.5, size / 22)))
            .accessibilityHidden(true)
    }
}

extension AvatarView {
    init(member: Member?, size: CGFloat = 36) {
        self.init(emoji: member?.avatarEmoji ?? "🍸", colorHex: member?.avatarColor ?? "#9E9E9E", size: size)
    }
}

struct PrimaryButtonStyle: ButtonStyle {
    var enabled = true
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.headline)
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity, minHeight: 52)
            .background(Capsule().fill(enabled ? AnyShapeStyle(Theme.gradient) : AnyShapeStyle(Color.gray.opacity(0.4))))
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .animation(.spring(duration: 0.2), value: configuration.isPressed)
    }
}

struct SecondaryButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.headline)
            .foregroundStyle(Theme.accent)
            .frame(maxWidth: .infinity, minHeight: 52)
            .background(Capsule().fill(Theme.accent.opacity(0.1)))
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
    }
}

struct CardBackground: ViewModifier {
    func body(content: Content) -> some View {
        content
            .background(RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous).fill(Color(.systemBackground)))
            .overlay(RoundedRectangle(cornerRadius: Theme.cardRadius, style: .continuous).stroke(Color(.separator).opacity(0.5), lineWidth: 0.5))
            .shadow(color: .black.opacity(0.06), radius: 10, y: 4)
    }
}

extension View {
    func card() -> some View { modifier(CardBackground()) }
}

/// Drink artwork: the team photo if one exists, otherwise an illustrated glass in the drink's color.
struct DrinkArt: View {
    let recipe: Recipe
    var showsGlass = true

    var body: some View {
        ZStack {
            LinearGradient(colors: [Color(hex: recipe.colorHex).blend(with: .black, amount: 0.55), Color(hex: "#1B1424")],
                           startPoint: .top, endPoint: .bottom)
            if let urlString = recipe.photoURL, let url = URL(string: urlString) {
                AsyncImage(url: url) { phase in
                    switch phase {
                    case .success(let image): image.resizable().scaledToFill()
                    default: glassArt
                    }
                }
            } else {
                glassArt
            }
        }
        .clipped()
    }

    private var glassArt: some View {
        Canvas { gc, size in
            guard showsGlass else { return }
            let prof = IsoRenderer.profile(for: recipe.glass)
            let s = min(size.width * 0.45, size.height * 0.62 / max(0.7, prof.height))
            let base = CGPoint(x: size.width / 2, y: size.height * 0.86)
            // Bar-light glow.
            gc.fill(Path(ellipseIn: CGRect(x: size.width * 0.15, y: size.height * 0.1, width: size.width * 0.7, height: size.height * 0.7)),
                    with: .radialGradient(Gradient(colors: [Color(hex: recipe.colorHex).opacity(0.45), .clear]),
                                          center: CGPoint(x: size.width / 2, y: size.height * 0.45), startRadius: 0, endRadius: size.width * 0.4))
            IsoRenderer.shadow(gc, base: base, r: prof.pts[0].x * s)
            IsoRenderer.drawVessel(gc, prof, base: base, s: s, material: recipe.glass == .mule ? .copper : .glass, fill: 0.85,
                                   liquid: Color(hex: recipe.colorHex), ice: recipe.ice != .none, lineWidth: 1.5)
            if let g = GarnishLibrary.guide(for: recipe.garnishKey) {
                IsoRenderer.garnish(gc, g.name, at: CGPoint(x: base.x + prof.topRadius * s * 0.55, y: base.y - prof.height * s - 2), size: s * 0.4)
            }
        }
    }
}

/// Time-ago text like "2h ago".
enum TimeAgo {
    static func string(_ date: Date?, now: Date = Date()) -> String {
        guard let date else { return "" }
        let f = RelativeDateTimeFormatter()
        f.unitsStyle = .abbreviated
        return f.localizedString(for: date, relativeTo: now)
    }
}
