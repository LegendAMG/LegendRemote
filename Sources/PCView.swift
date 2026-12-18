import SwiftUI

/// L'état du PC, le son, Discord, les lumières, les applis et l'alimentation.
struct PCView: View {
    @EnvironmentObject var deck: Deck
    @Binding var pairing: Bool
    @State private var confirm: PowerAction?
    @State private var renaming = false
    @State private var newName = ""

    var body: some View {
        ScrollView {
            VStack(spacing: 14) {
                header
                gauges
                sound
                if let d = deck.discord { discordCard(d) }
                if let sync = deck.lightsSync { lightsCard(sync) }
                captures
                if !deck.apps.isEmpty { appsCard }
                powerCard
            }
            .padding(.horizontal, 16).padding(.vertical, 12)
        }
        .scrollIndicators(.hidden)
        .background(Theme.bg.ignoresSafeArea())
        .confirmationDialog(confirm?.question ?? "", isPresented: Binding(get: { confirm != nil }, set: { if !$0 { confirm = nil } }), titleVisibility: .visible) {
            if let c = confirm {
                Button(c.title, role: c == .lock ? nil : .destructive) { deck.power(c.rawValue); confirm = nil }
                Button("Annuler", role: .cancel) { confirm = nil }
            }
        }
        .alert("Nom du PC", isPresented: $renaming) {
            TextField("Mon PC", text: $newName)
            Button("OK") { if let pc = deck.current { deck.rename(pc, to: newName) } }
            Button("Annuler", role: .cancel) {}
        }
    }

    private var header: some View {
        HStack {
            Menu {
                ForEach(deck.pcs) { pc in
                    Button { deck.select(pc) } label: {
                        if pc.id == deck.currentID { Label(pc.name, systemImage: "checkmark") } else { Text(pc.name) }
                    }
                }
                Divider()
                Button { newName = deck.current?.name ?? ""; renaming = true } label: { Label("Renommer ce PC", systemImage: "pencil") }
                Button { pairing = true } label: { Label("Associer un autre PC", systemImage: "plus") }
                if let pc = deck.current {
                    Button(role: .destructive) { deck.forget(pc) } label: { Label("Oublier ce PC", systemImage: "trash") }
                }
            } label: {
                HStack(spacing: 8) {
                    Text(deck.current?.name ?? "PC").font(.largeTitle.bold())
                    Image(systemName: "chevron.down").font(.headline).foregroundStyle(.secondary)
                }
                .foregroundStyle(.white)
            }
            Spacer()
            Circle().fill(deck.link == .online ? Color.green : Color.orange).frame(width: 10, height: 10)
        }
    }

    private var gauges: some View {
        let s = deck.stats
        return VStack(spacing: 10) {
            HStack(spacing: 10) {
                Ring(value: s.cpu, label: "Processeur", detail: s.cpuTemp > 0 ? "\(Int(s.cpuTemp)) °C" : "—", hot: s.cpuTemp)
                Ring(value: s.gpu, label: "Carte graphique", detail: s.gpuTemp > 0 ? "\(Int(s.gpuTemp)) °C" : "—", hot: s.gpuTemp)
            }
            HStack(spacing: 10) {
                Ring(value: s.ram, label: "Mémoire", detail: s.ramTotal > 0 ? String(format: "%.1f / %.0f Go", s.ramUsed, s.ramTotal) : "—", hot: 0)
                VStack(alignment: .leading, spacing: 12) {
                    Label(speed(s.down), systemImage: "arrow.down.circle.fill").foregroundStyle(.white)
                    Label(speed(s.up), systemImage: "arrow.up.circle.fill").foregroundStyle(.white)
                    if let b = s.battery {
                        Label("\(b) %", systemImage: s.plugged ? "battery.100.bolt" : battery(b)).foregroundStyle(b <= 20 && !s.plugged ? .red : .white)
                    }
                }
                .font(.subheadline.monospacedDigit().weight(.medium))
                .frame(maxWidth: .infinity, minHeight: 150)
                .background(RoundedRectangle(cornerRadius: 24, style: .continuous).fill(Theme.card))
            }
        }
    }

    private var sound: some View {
        Card {
            VStack(alignment: .leading, spacing: 14) {
                Text("Son du PC").font(.headline)
                HStack(spacing: 12) {
                    Button { deck.act("mute") } label: {
                        Image(systemName: deck.muted ? "speaker.slash.fill" : "speaker.wave.2.fill").font(.title3).frame(width: 30)
                            .foregroundStyle(deck.muted ? .red : .white)
                    }
                    .buttonStyle(.plain)
                    Slider(value: Binding(get: { deck.volume }, set: { deck.setVolume($0) }), in: 0...100, onEditingChanged: { editing in
                        if !editing { deck.setVolume(deck.volume, final: true) }
                    })
                    Text("\(Int(deck.volume))").font(.subheadline.monospacedDigit()).frame(width: 34, alignment: .trailing)
                }
                HStack {
                    RoundButton(icon: deck.micMuted ? "mic.slash.fill" : "mic.fill", label: deck.micMuted ? "Micro coupé" : "Micro", on: deck.micMuted, danger: true) { deck.act("mic") }
                    RoundButton(icon: deck.muted ? "speaker.slash.fill" : "speaker.wave.2.fill", label: deck.muted ? "Son coupé" : "Son", on: deck.muted, danger: true) { deck.act("mute") }
                }
            }
        }
    }

    private func discordCard(_ d: DiscordState) -> some View {
        Card {
            VStack(alignment: .leading, spacing: 14) {
                Label("Appel Discord", systemImage: "headphones").font(.headline)
                HStack {
                    RoundButton(icon: d.mute ? "mic.slash.fill" : "mic.fill", label: "Micro", on: d.mute, danger: true) { deck.act("dmute") }
                    RoundButton(icon: d.deaf ? "speaker.slash.fill" : "headphones", label: "Casque", on: d.deaf, danger: true) { deck.act("ddeaf") }
                    if d.stream { RoundButton(icon: "dot.radiowaves.left.and.right", label: "En stream", on: true) {} }
                }
            }
        }
    }

    private func lightsCard(_ sync: Bool) -> some View {
        Card {
            HStack {
                Label("Lumières synchronisées à l'écran", systemImage: "lightbulb.led.fill").font(.headline)
                Spacer()
                Toggle("", isOn: Binding(get: { sync }, set: { _ in deck.act("lights") })).labelsHidden().tint(Theme.accent)
            }
        }
    }

    private var captures: some View {
        Card {
            HStack {
                RoundButton(icon: "camera.viewfinder", label: "Capture") { deck.act("shot") }
                RoundButton(icon: "record.circle", label: "Enregistrer", danger: true) { deck.act("rec") }
                RoundButton(icon: "menubar.dock.rectangle", label: "Bureau") { deck.key("desktop") }
                RoundButton(icon: "rectangle.on.rectangle", label: "Alt+Tab") { deck.key("alttab") }
            }
        }
    }

    private var appsCard: some View {
        Card {
            VStack(alignment: .leading, spacing: 12) {
                Text("Applis").font(.headline)
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: 4), spacing: 14) {
                    ForEach(deck.apps) { app in
                        Button { deck.launch(app) } label: {
                            VStack(spacing: 6) {
                                Group {
                                    if let i = app.icon { Image(uiImage: i).resizable().interpolation(.high).scaledToFit() } else { Image(systemName: "app.fill").resizable().scaledToFit().foregroundStyle(.secondary) }
                                }
                                .frame(width: 44, height: 44)
                                Text(app.name).font(.caption2).foregroundStyle(.secondary).lineLimit(1)
                            }
                            .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
    }

    private var powerCard: some View {
        Card {
            VStack(alignment: .leading, spacing: 14) {
                Text("Alimentation").font(.headline)
                HStack {
                    RoundButton(icon: "lock.fill", label: "Verrouiller") { confirm = .lock }
                    RoundButton(icon: "moon.fill", label: "Veille") { confirm = .sleep }
                    RoundButton(icon: "arrow.clockwise", label: "Redémarrer", danger: true) { confirm = .restart }
                    RoundButton(icon: "power", label: "Éteindre", danger: true) { confirm = .shutdown }
                }
            }
        }
    }

    private func speed(_ bytes: Double) -> String {
        bytes < 1_000_000 ? String(format: "%.0f Ko/s", bytes / 1000) : String(format: "%.1f Mo/s", bytes / 1_000_000)
    }

    private func battery(_ b: Int) -> String { b > 75 ? "battery.100" : b > 50 ? "battery.75" : b > 25 ? "battery.50" : b > 10 ? "battery.25" : "battery.0" }
}

enum PowerAction: String, Identifiable {
    case lock, sleep, restart, shutdown
    var id: String { rawValue }
    var title: String {
        switch self { case .lock: "Verrouiller"; case .sleep: "Mettre en veille"; case .restart: "Redémarrer"; case .shutdown: "Éteindre" }
    }
    var question: String {
        switch self {
        case .lock: "Verrouiller le PC ?"
        case .sleep: "Mettre le PC en veille ? Il faudra le réveiller au clavier ou à la souris."
        case .restart: "Redémarrer le PC ? Les fichiers non enregistrés peuvent être perdus."
        case .shutdown: "Éteindre le PC ? Tu ne pourras pas le rallumer depuis l'iPhone."
        }
    }
}

/// Un anneau de pourcentage, rouge quand c'est chaud.
struct Ring: View {
    let value: Double
    let label: String
    let detail: String
    let hot: Double

    private var color: Color { hot >= 85 ? .red : hot >= 72 ? .orange : Theme.accent }

    var body: some View {
        VStack(spacing: 8) {
            ZStack {
                Circle().stroke(Color.white.opacity(0.08), lineWidth: 10)
                Circle()
                    .trim(from: 0, to: max(0.002, min(value / 100, 1)))
                    .stroke(color, style: StrokeStyle(lineWidth: 10, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                    .animation(.easeOut(duration: 0.6), value: value)
                Text("\(Int(value)) %").font(.system(.title3, design: .rounded).weight(.bold)).monospacedDigit()
            }
            .frame(width: 88, height: 88)
            Text(label).font(.subheadline.weight(.semibold))
            Text(detail).font(.caption.monospacedDigit()).foregroundStyle(hot >= 72 ? color : .secondary)
        }
        .frame(maxWidth: .infinity, minHeight: 150)
        .padding(.vertical, 12)
        .background(RoundedRectangle(cornerRadius: 24, style: .continuous).fill(Theme.card))
    }
}
