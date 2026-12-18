import SwiftUI
import UIKit

@main
struct LegendRemoteApp: App {
    @StateObject private var deck = Deck()
    @Environment(\.scenePhase) private var phase

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(deck)
                .preferredColorScheme(.dark)
                .tint(Theme.accent)
        }
        .onChange(of: phase) { _, now in
            if now == .active { deck.wake() } else if now == .background { deck.sleep() }
        }
    }
}

enum Theme {
    static let accent = Color(red: 1, green: 0.71, blue: 0.23)
    static let bg = Color(red: 0.043, green: 0.043, blue: 0.055)
    static let card = Color.white.opacity(0.07)
    static let line = Color.white.opacity(0.08)
}

extension Color {
    init?(hex: String) {
        var s = hex.trimmingCharacters(in: .whitespaces)
        if s.hasPrefix("#") { s.removeFirst() }
        guard s.count == 6, let v = UInt32(s, radix: 16) else { return nil }
        self.init(red: Double((v >> 16) & 255) / 255, green: Double((v >> 8) & 255) / 255, blue: Double(v & 255) / 255)
    }
}

func haptic(_ style: UIImpactFeedbackGenerator.FeedbackStyle = .light) {
    UIImpactFeedbackGenerator(style: style).impactOccurred()
}

/// Une carte arrondie, le bloc de base de l'interface.
struct Card<Content: View>: View {
    let content: Content
    init(@ViewBuilder _ content: () -> Content) { self.content = content() }
    var body: some View {
        content
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 24, style: .continuous).fill(Theme.card))
    }
}

/// Un bouton rond avec une icône et un petit nom dessous.
struct RoundButton: View {
    let icon: String
    let label: String
    var on = false
    var danger = false
    let action: () -> Void
    var body: some View {
        Button { haptic(); action() } label: {
            VStack(spacing: 7) {
                Image(systemName: icon)
                    .font(.system(size: 20, weight: .semibold))
                    .frame(width: 54, height: 54)
                    .foregroundStyle(on ? Color.black : (danger ? Color.red : Color.white))
                    .background(Circle().fill(on ? (danger ? Color.red : Theme.accent) : Color.white.opacity(0.1)))
                Text(label).font(.caption).foregroundStyle(.secondary).lineLimit(1).minimumScaleFactor(0.7)
            }
            .frame(maxWidth: .infinity)
        }
        .buttonStyle(.plain)
    }
}

struct SectionTitle: View {
    let text: String
    init(_ text: String) { self.text = text }
    var body: some View {
        Text(text).font(.headline).frame(maxWidth: .infinity, alignment: .leading).padding(.top, 6)
    }
}
