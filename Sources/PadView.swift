import SwiftUI
import UIKit

/// Pavé tactile comme sur un PC portable, et clavier en direct.
struct PadView: View {
    @EnvironmentObject var deck: Deck
    @State private var holding = false
    @State private var typing = false
    @State private var showHelp = false
    @AppStorage("padSpeed") private var speed = 1.0

    private let keys: [(String, String, String)] = [
        ("esc", "escape", "Échap"), ("tab", "arrow.right.to.line", "Tab"), ("win", "square.grid.2x2", "Windows"), ("alttab", "rectangle.on.rectangle", "Alt+Tab"),
        ("left", "arrow.left", ""), ("up", "arrow.up", ""), ("down", "arrow.down", ""), ("right", "arrow.right", ""),
        ("back", "delete.left", "Effacer"), ("space", "space", "Espace"), ("enter", "return", "Entrée"), ("desktop", "menubar.dock.rectangle", "Bureau"),
        ("f5", "arrow.clockwise", "F5"), ("f11", "arrow.up.left.and.arrow.down.right", "F11"), ("alt+f4", "xmark.square", "Alt+F4"), ("win+shift+s", "scissors", "Capture")
    ]

    /// Raccourcis au-dessus du clavier de l'iPhone.
    private let combos: [(String, String)] = [
        ("ctrl+c", "Copier"), ("ctrl+v", "Coller"), ("ctrl+x", "Couper"), ("ctrl+z", "Annuler"), ("ctrl+y", "Rétablir"), ("ctrl+a", "Tout"),
        ("ctrl+s", "Enreg."), ("ctrl+f", "Chercher"), ("esc", "Échap"), ("tab", "Tab"), ("left", "←"), ("right", "→"), ("up", "↑"), ("down", "↓"),
        ("ctrl+back", "Ctrl+⌫"), ("del", "Suppr"), ("home", "Début"), ("end", "Fin"), ("ctrl+t", "Onglet"), ("ctrl+w", "Fermer onglet"),
        ("ctrl+shift+t", "Rouvrir onglet"), ("win+v", "Presse-papiers"), ("ctrl+shift+esc", "Gestion. tâches")
    ]

    var body: some View {
        VStack(spacing: 12) {
            ZStack(alignment: .topTrailing) {
                pad
                Menu {
                    Section("Vitesse du curseur") {
                        Button("Lente") { speed = 0.6 }
                        Button("Normale") { speed = 1 }
                        Button("Rapide") { speed = 1.5 }
                        Button("Très rapide") { speed = 2.2 }
                    }
                    Button { showHelp = true } label: { Label("Les gestes", systemImage: "questionmark.circle") }
                } label: {
                    Image(systemName: "slider.horizontal.3").font(.headline).foregroundStyle(.secondary).padding(14)
                }
            }
            .frame(maxHeight: .infinity)

            HStack(spacing: 10) {
                PadButton(title: "Gauche", icon: "cursorarrow.click") { deck.click() }
                PadButton(title: holding ? "Lâcher" : "Maintenir", icon: holding ? "hand.raised.slash" : "hand.raised", on: holding) {
                    holding.toggle(); deck.hold(holding)
                }
                PadButton(title: "Droit", icon: "cursorarrow.click.2") { deck.click(right: true) }
            }

            if typing {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(combos, id: \.0) { c in
                            Button { deck.key(c.0) } label: {
                                Text(c.1).font(.subheadline.weight(.semibold)).padding(.horizontal, 14).frame(height: 40)
                                    .background(Capsule().fill(Theme.card))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            } else {
                keyGrid
            }

            Button { typing.toggle() } label: {
                Label(typing ? "Fermer le clavier" : "Taper sur le PC", systemImage: typing ? "keyboard.chevron.compact.down" : "keyboard")
                    .font(.headline).frame(maxWidth: .infinity, minHeight: 50)
                    .foregroundStyle(typing ? Color.white : Color.black)
                    .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(typing ? Theme.card : Theme.accent))
            }
            .buttonStyle(.plain)

            // champ invisible : chaque lettre part tout de suite vers le PC
            LiveKeys(active: $typing, onText: { deck.type($0) }, onKey: { deck.key($0) })
                .frame(width: 1, height: 1).opacity(0.01)
        }
        .padding(.horizontal, 14).padding(.vertical, 10)
        .background(Theme.bg.ignoresSafeArea())
        .alert("Les gestes", isPresented: $showHelp) {
            Button("OK") {}
        } message: {
            Text("1 doigt : bouger la souris\nToucher : clic gauche\nToucher à 2 doigts : clic droit\nGlisser à 2 doigts : défiler\nAppui long puis glisser : déplacer (glisser-déposer)")
        }
    }

    private var pad: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 30, style: .continuous).fill(Theme.card)
            RoundedRectangle(cornerRadius: 30, style: .continuous).stroke(holding ? Theme.accent : Theme.line, lineWidth: holding ? 2 : 1)
            VStack(spacing: 8) {
                Image(systemName: "hand.draw").font(.system(size: 34)).foregroundStyle(.tertiary)
                Text("1 doigt : souris · 2 doigts : défiler\nToucher à 2 doigts : clic droit\nAppui long : glisser-déposer").font(.footnote).multilineTextAlignment(.center).foregroundStyle(.tertiary)
            }
            .allowsHitTesting(false)
            TouchPad(deck: deck, holding: $holding)
                .clipShape(RoundedRectangle(cornerRadius: 30, style: .continuous))
        }
    }

    private var keyGrid: some View {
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

// MARK: - Pavé tactile (gestes UIKit)

struct TouchPad: UIViewRepresentable {
    let deck: Deck
    @Binding var holding: Bool

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeUIView(context: Context) -> UIView {
        let v = UIView()
        v.backgroundColor = .clear
        v.isMultipleTouchEnabled = true
        let c = context.coordinator

        let drag = UILongPressGestureRecognizer(target: c, action: #selector(Coordinator.drag(_:)))
        drag.minimumPressDuration = 0.35
        drag.allowableMovement = 8
        drag.delegate = c

        let move = UIPanGestureRecognizer(target: c, action: #selector(Coordinator.move(_:)))
        move.minimumNumberOfTouches = 1
        move.maximumNumberOfTouches = 1
        move.delegate = c

        let scroll = UIPanGestureRecognizer(target: c, action: #selector(Coordinator.scroll(_:)))
        scroll.minimumNumberOfTouches = 2
        scroll.maximumNumberOfTouches = 2

        let tap = UITapGestureRecognizer(target: c, action: #selector(Coordinator.tap(_:)))
        let right = UITapGestureRecognizer(target: c, action: #selector(Coordinator.right(_:)))
        right.numberOfTouchesRequired = 2
        tap.require(toFail: right)

        for g in [drag, move, scroll, tap, right] as [UIGestureRecognizer] { v.addGestureRecognizer(g) }
        return v
    }

    func updateUIView(_ uiView: UIView, context: Context) { context.coordinator.parent = self }

    @MainActor
    final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        var parent: TouchPad
        private var last: CGPoint = .zero
        private var lastScroll: CGPoint = .zero
        private var lastDrag: CGPoint = .zero
        private var dragging = false

        init(_ p: TouchPad) { parent = p }

        // l'appui long (glisser-déposer) et le déplacement simple ne se gênent pas
        nonisolated func gestureRecognizer(_ g: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool {
            (g is UILongPressGestureRecognizer && other is UIPanGestureRecognizer) || (other is UILongPressGestureRecognizer && g is UIPanGestureRecognizer)
        }

        @objc func move(_ g: UIPanGestureRecognizer) {
            guard !dragging else { return }
            let t = g.translation(in: g.view)
            switch g.state {
            case .began: last = t
            case .changed: parent.deck.move(t.x - last.x, t.y - last.y); last = t
            default: last = .zero; parent.deck.endMove()
            }
        }

        @objc func scroll(_ g: UIPanGestureRecognizer) {
            let t = g.translation(in: g.view)
            switch g.state {
            case .began: lastScroll = t
            case .changed:
                let dx = t.x - lastScroll.x, dy = t.y - lastScroll.y
                if abs(dy) >= abs(dx) { parent.deck.scroll(dy) } else { parent.deck.hscroll(dx) }
                lastScroll = t
            default: lastScroll = .zero
            }
        }

        @objc func drag(_ g: UILongPressGestureRecognizer) {
            let p = g.location(in: g.view)
            switch g.state {
            case .began:
                dragging = true; lastDrag = p
                haptic(.medium)
                if !parent.holding { parent.deck.hold(true) }
            case .changed:
                parent.deck.move(p.x - lastDrag.x, p.y - lastDrag.y); lastDrag = p
            default:
                if dragging && !parent.holding { parent.deck.hold(false) }
                dragging = false; parent.deck.endMove()
            }
        }

        @objc func tap(_ g: UITapGestureRecognizer) { if g.state == .ended { parent.deck.click() } }
        @objc func right(_ g: UITapGestureRecognizer) { if g.state == .ended { parent.deck.click(right: true) } }
    }
}

// MARK: - Clavier en direct

/// Un champ invisible : chaque lettre tapée part tout de suite, l'effacement aussi (même quand il n'y a plus rien à effacer).
struct LiveKeys: UIViewRepresentable {
    @Binding var active: Bool
    let onText: (String) -> Void
    let onKey: (String) -> Void

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeUIView(context: Context) -> KeyField {
        let f = KeyField()
        let c = context.coordinator
        f.delegate = c
        f.onBack = { [weak c] in c?.parent.onKey("back") }
        f.onPaste = { [weak c] s in c?.parent.onText(s) }
        f.autocorrectionType = .no
        f.autocapitalizationType = .none
        f.spellCheckingType = .no
        f.smartQuotesType = .no
        f.smartDashesType = .no
        f.smartInsertDeleteType = .no
        f.keyboardAppearance = .dark
        f.returnKeyType = .default
        f.tintColor = .clear
        f.textColor = .clear
        return f
    }

    func updateUIView(_ f: KeyField, context: Context) {
        context.coordinator.parent = self
        if active, !f.isFirstResponder { DispatchQueue.main.async { f.becomeFirstResponder() } }
        if !active, f.isFirstResponder { DispatchQueue.main.async { f.resignFirstResponder() } }
    }

    final class Coordinator: NSObject, UITextFieldDelegate {
        var parent: LiveKeys
        init(_ p: LiveKeys) { parent = p }

        func textField(_ textField: UITextField, shouldChangeCharactersIn range: NSRange, replacementString string: String) -> Bool {
            if string.isEmpty { return false } // l'effacement passe par deleteBackward
            let parts = string.components(separatedBy: "\n")
            for (i, p) in parts.enumerated() {
                if !p.isEmpty { parent.onText(p) }
                if i < parts.count - 1 { parent.onKey("enter") }
            }
            return false // le champ reste vide
        }

        func textFieldShouldReturn(_ textField: UITextField) -> Bool { parent.onKey("enter"); return false }

        func textFieldDidEndEditing(_ textField: UITextField) {
            DispatchQueue.main.async { if self.parent.active { self.parent.active = false } }
        }
    }
}

final class KeyField: UITextField {
    var onBack: (() -> Void)?
    var onPaste: ((String) -> Void)?
    override func deleteBackward() { onBack?(); super.deleteBackward() }
    // pas de menu sur ce champ invisible, sauf « Coller »
    override func canPerformAction(_ action: Selector, withSender sender: Any?) -> Bool { action == #selector(paste(_:)) }
    override func paste(_ sender: Any?) {
        if let s = UIPasteboard.general.string, !s.isEmpty { onPaste?(s) }
    }
}

struct PadButton: View {
    let title: String
    let icon: String
    var on = false
    let action: () -> Void
    var body: some View {
        Button { haptic(); action() } label: {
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
