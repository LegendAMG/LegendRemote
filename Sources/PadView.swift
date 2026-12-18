import SwiftUI

/// Pavé tactile, molette, clics, texte et touches.
struct PadView: View {
    @EnvironmentObject var deck: Deck
    @State private var last: CGSize = .zero
    @State private var lastScroll: CGFloat = 0
    @State private var holding = false
    @State private var text = ""
    @FocusState private var typing: Bool

    private let keys: [(String, String, String)] = [
        ("esc", "escape", "Échap"), ("tab", "arrow.right.to.line", "Tab"), ("win", "square.grid.2x2", "Windows"), ("alttab", "rectangle.on.rectangle", "Alt+Tab"),
        ("left", "arrow.left", ""), ("up", "arrow.up", ""), ("down", "arrow.down", ""), ("right", "arrow.right", ""),
        ("back", "delete.left", "Effacer"), ("space", "space", "Espace"), ("enter", "return", "Entrée"), ("desktop", "menubar.dock.rectangle", "Bureau"),
        ("f5", "arrow.clockwise", "F5"), ("f11", "arrow.up.left.and.arrow.down.right", "F11"), ("f", "f.square", "F"), ("b", "b.square", "B")
    ]

    var body: some View {
        VStack(spacing: 12) {
            HStack(spacing: 10) {
                pad
                wheel
            }
            .frame(maxHeight: .infinity)
            HStack(spacing: 10) {
                PadButton(title: "Clic gauche", icon: "cursorarrow.click") { deck.click() }
                PadButton(title: holding ? "Lâcher" : "Maintenir", icon: holding ? "hand.raised.slash" : "hand.raised", on: holding) {
                    holding.toggle(); deck.hold(holding)
                }
                PadButton(title: "Clic droit", icon: "cursorarrow.click.2") { deck.click(right: true) }
            }
            keyboard
        }
        .padding(.horizontal, 14).padding(.vertical, 10)
        .background(Theme.bg.ignoresSafeArea())
    }

    private var pad: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 30, style: .continuous).fill(Theme.card)
            RoundedRectangle(cornerRadius: 30, style: .continuous).stroke(Theme.line, lineWidth: 1)
            VStack(spacing: 8) {
                Image(systemName: "hand.draw").font(.system(size: 34)).foregroundStyle(.tertiary)
                Text("Glisse pour bouger la souris\nTouche pour cliquer").font(.footnote).multilineTextAlignment(.center).foregroundStyle(.tertiary)
            }
        }
        .contentShape(Rectangle())
        .gesture(
            DragGesture(minimumDistance: 0)
                .onChanged { g in
                    let d = CGSize(width: g.translation.width - last.width, height: g.translation.height - last.height)
                    last = g.translation
                    deck.move(d.width, d.height)
                }
                .onEnded { g in
                    if abs(g.translation.width) < 5 && abs(g.translation.height) < 5 { deck.click() }
                    last = .zero
                    deck.endMove()
                }
        )
    }

    private var wheel: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 30, style: .continuous).fill(Theme.card)
            VStack(spacing: 14) {
                Image(systemName: "chevron.up")
                Image(systemName: "computermouse")
                Image(systemName: "chevron.down")
            }
            .foregroundStyle(.secondary)
        }
        .frame(width: 58)
        .contentShape(Rectangle())
        .gesture(
            DragGesture(minimumDistance: 0)
                .onChanged { g in
                    deck.scroll(Double(g.translation.height - lastScroll))
                    lastScroll = g.translation.height
                }
                .onEnded { _ in lastScroll = 0 }
        )
    }

    private var keyboard: some View {
        VStack(spacing: 10) {
            HStack(spacing: 8) {
                TextField("Écrire sur le PC…", text: $text)
                    .focused($typing)
                    .submitLabel(.send)
                    .onSubmit { send() }
                    .padding(.horizontal, 14).padding(.vertical, 12)
                    .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Theme.card))
                Button { send() } label: {
                    Image(systemName: "paperplane.fill").font(.headline).foregroundStyle(.black).frame(width: 46, height: 46).background(Circle().fill(Theme.accent))
                }
            }
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 4), spacing: 8) {
                ForEach(keys, id: \.0) { k in
                    Button { deck.key(k.0) } label: {
                        VStack(spacing: 3) {
                            Image(systemName: k.1).font(.system(size: 15, weight: .semibold))
                            if !k.2.isEmpty { Text(k.2).font(.system(size: 10)).foregroundStyle(.secondary).lineLimit(1) }
                        }
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Theme.card))
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private func send() {
        deck.type(text)
        text = ""
        deck.key("enter")
    }
}

struct PadButton: View {
    let title: String
    let icon: String
    var on = false
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            Label(title, systemImage: icon)
                .font(.subheadline.weight(.semibold))
                .labelStyle(.titleAndIcon)
                .lineLimit(1).minimumScaleFactor(0.7)
                .frame(maxWidth: .infinity, minHeight: 50)
                .foregroundStyle(on ? Color.black : Color.white)
                .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(on ? Theme.accent : Theme.card))
        }
        .buttonStyle(.plain)
    }
}
