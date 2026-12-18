import SwiftUI

struct RootView: View {
    @EnvironmentObject var deck: Deck
    @State private var pairing = false

    var body: some View {
        Group {
            if deck.pcs.isEmpty {
                WelcomeView(pairing: $pairing)
            } else {
                TabView {
                    MusicView()
                        .tabItem { Label("Musique", systemImage: "music.note") }
                    PadView()
                        .tabItem { Label("Souris", systemImage: "hand.point.up.left.fill") }
                    PCView(pairing: $pairing)
                        .tabItem { Label("PC", systemImage: "desktopcomputer") }
                }
                .safeAreaInset(edge: .top, spacing: 0) { StatusBanner(pairing: $pairing) }
            }
        }
        .background(Theme.bg.ignoresSafeArea())
        .sheet(isPresented: $pairing) { PairView().environmentObject(deck) }
    }
}

/// Un bandeau seulement quand quelque chose ne va pas.
struct StatusBanner: View {
    @EnvironmentObject var deck: Deck
    @Binding var pairing: Bool

    var body: some View {
        if let m = message {
            HStack(spacing: 10) {
                if deck.link == .connecting || deck.link == .approving || deck.finding { ProgressView().tint(.white) } else { Image(systemName: m.icon) }
                Text(m.text).font(.subheadline.weight(.medium)).lineLimit(2)
                Spacer(minLength: 0)
                if let label = m.button, let run = m.run {
                    Button(label) { run() }.font(.subheadline.weight(.semibold)).buttonStyle(.borderedProminent).controlSize(.small).tint(Theme.accent).foregroundStyle(.black)
                }
            }
            .padding(.horizontal, 14).padding(.vertical, 10)
            .background(Capsule().fill(.ultraThinMaterial))
            .padding(.horizontal, 12).padding(.top, 4)
            .transition(.move(edge: .top).combined(with: .opacity))
        }
    }

    private struct Message { let icon: String; let text: String; var button: String? = nil; var run: (() -> Void)? = nil }

    private var message: Message? {
        switch deck.link {
        case .online, .idle: return nil
        case .connecting: return Message(icon: "wifi", text: "Connexion à \(deck.current?.name ?? "ton PC")…")
        case .approving: return Message(icon: "checkmark.shield", text: "Clique sur « Autoriser » sur ton PC.")
        case .offline:
            if deck.finding { return Message(icon: "magnifyingglass", text: "Je cherche ton PC sur le Wi-Fi…") }
            return Message(icon: "wifi.exclamationmark", text: "PC injoignable. Il est allumé, sur le même Wi-Fi ?", button: "Chercher", run: { deck.reconnect(); deck.find() })
        case .denied: return Message(icon: "xmark.shield", text: "Ce PC n'autorise plus ce téléphone.", button: "Associer", run: { pairing = true })
        }
    }
}

struct WelcomeView: View {
    @Binding var pairing: Bool

    var body: some View {
        VStack(spacing: 22) {
            Spacer()
            Image(systemName: "crown.fill").font(.system(size: 64)).foregroundStyle(Theme.accent)
            Text("LegendPixel").font(.largeTitle.bold())
            Text("Ton PC dans ta poche : musique, souris, clavier, son, Discord, lumières, températures, et l'alimentation.")
                .multilineTextAlignment(.center).foregroundStyle(.secondary).padding(.horizontal, 30)
            Spacer()
            VStack(alignment: .leading, spacing: 10) {
                Label("Sur ton PC, ouvre l'île LegendPixel, onglet « Téléphone », puis « Activer ».", systemImage: "1.circle.fill")
                Label("Scanne le code qui s'affiche.", systemImage: "2.circle.fill")
                Label("Clique sur « Autoriser » sur le PC.", systemImage: "3.circle.fill")
            }
            .font(.subheadline).padding(18)
            .background(RoundedRectangle(cornerRadius: 24, style: .continuous).fill(Theme.card))
            .padding(.horizontal)
            Button { pairing = true } label: {
                Text("Associer mon PC").font(.headline).frame(maxWidth: .infinity).padding(.vertical, 16)
            }
            .buttonStyle(.borderedProminent).tint(Theme.accent).foregroundStyle(.black)
            .clipShape(Capsule()).padding(.horizontal).padding(.bottom, 24)
        }
    }
}
