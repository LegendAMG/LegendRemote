import SwiftUI

struct MusicView: View {
    @EnvironmentObject var deck: Deck
    @State private var scrub: Double?
    @State private var showLyrics = false
    @State private var spTab: SpTab?

    var body: some View {
        ZStack {
            backdrop
            if deck.hasMusic { player } else { nothing }
        }
        .sheet(item: $spTab) { t in
            SpotifyView(tab: t).environmentObject(deck).presentationDetents([.large])
        }
        .sheet(isPresented: $showLyrics) {
            LyricsView()
                .environmentObject(deck)
                .presentationDetents([.medium, .large])
                .presentationBackground(.ultraThinMaterial)
        }
    }

    private var tint: Color { deck.accent ?? Theme.accent }

    private var backdrop: some View {
        ZStack {
            Theme.bg
            if let c = deck.cover {
                Image(uiImage: c).resizable().scaledToFill().blur(radius: 70).opacity(0.55)
            }
            LinearGradient(colors: [tint.opacity(0.35), Theme.bg.opacity(0.92)], startPoint: .top, endPoint: .bottom)
        }
        .ignoresSafeArea()
        .animation(.easeInOut(duration: 0.6), value: deck.trackKey)
    }

    private var nothing: some View {
        VStack(spacing: 18) {
            Image(systemName: "music.note.list").font(.system(size: 54)).foregroundStyle(.secondary)
            Text("Rien ne joue sur le PC").font(.title3.bold())
            if !deck.players.isEmpty {
                Text("Ouvrir").foregroundStyle(.secondary)
                ForEach(Array(deck.players.enumerated()), id: \.offset) { i, name in
                    Button { deck.openPlayer(i) } label: {
                        Label(name, systemImage: "play.circle.fill").frame(maxWidth: 260).padding(.vertical, 12)
                    }
                    .buttonStyle(.bordered).tint(Theme.accent)
                }
            }
            Button { deck.togglePlay() } label: { Label("Lecture / pause", systemImage: "playpause.fill") }.buttonStyle(.bordered).padding(.top, 6)
            spotifyBar.padding(.top, 10)
        }
        .padding()
    }

    private var player: some View {
        ScrollView {
            VStack(spacing: 22) {
                artwork
                info
                progress
                controls
                spotifyBar
                if deck.musicVolume >= 0 { volume }
                if deck.sources.count > 1 { sourcePicker }
            }
            .padding(.horizontal, 22).padding(.vertical, 18)
        }
        .scrollIndicators(.hidden)
    }

    private var artwork: some View {
        Group {
            if let c = deck.cover {
                Image(uiImage: c).resizable().scaledToFill()
            } else {
                ZStack { tint.opacity(0.25); Image(systemName: "music.note").font(.system(size: 80)).foregroundStyle(.white.opacity(0.6)) }
            }
        }
        .aspectRatio(1, contentMode: .fit)
        .frame(maxWidth: 360)
        .clipShape(RoundedRectangle(cornerRadius: 28, style: .continuous))
        .shadow(color: tint.opacity(0.45), radius: 30, y: 14)
        .scaleEffect(deck.playing ? 1 : 0.92)
        .animation(.spring(response: 0.45, dampingFraction: 0.7), value: deck.playing)
    }

    private var info: some View {
        HStack(alignment: .center) {
            VStack(alignment: .leading, spacing: 4) {
                Text(deck.title).font(.title2.bold()).lineLimit(2)
                Text(deck.artist).font(.title3).foregroundStyle(.secondary).lineLimit(1)
                if !deck.album.isEmpty && deck.album != deck.title { Text(deck.album).font(.subheadline).foregroundStyle(.tertiary).lineLimit(1) }
            }
            Spacer()
            if deck.sp.on && deck.sp.uri != nil {
                Button { deck.spToggleLike() } label: {
                    Image(systemName: deck.sp.liked ? "heart.fill" : "heart").font(.title3)
                        .foregroundStyle(deck.sp.liked ? Color.green : Color.white)
                        .contentTransition(.symbolEffect(.replace))
                        .frame(width: 46, height: 46).background(Circle().fill(Color.white.opacity(0.12)))
                }
                .buttonStyle(.plain)
            }
            Button { showLyrics = true } label: {
                Image(systemName: "quote.bubble.fill").font(.title3).frame(width: 46, height: 46).background(Circle().fill(Color.white.opacity(0.12)))
            }
            .buttonStyle(.plain)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var progress: some View {
        TimelineView(.periodic(from: .now, by: 0.5)) { context in
            let p = scrub ?? deck.livePosition(context.date)
            VStack(spacing: 4) {
                Slider(value: Binding(get: { p }, set: { scrub = $0 }), in: 0...max(deck.length, 1), onEditingChanged: { editing in
                    deck.seeking = editing
                    if !editing, let s = scrub { deck.seek(s); scrub = nil; haptic() }
                })
                .disabled(!deck.canSeek || deck.length <= 0)
                .tint(.white)
                HStack {
                    Text(time(p))
                    Spacer()
                    Text(deck.length > 0 ? "-" + time(max(deck.length - p, 0)) : "")
                }
                .font(.caption.monospacedDigit()).foregroundStyle(.secondary)
            }
        }
    }

    private var controls: some View {
        HStack {
            Button { deck.toggleShuffle() } label: {
                Image(systemName: "shuffle").font(.title3).foregroundStyle(deck.shuffle ? tint : .secondary)
            }
            Spacer()
            Button { deck.previous() } label: { Image(systemName: "backward.fill").font(.system(size: 30)) }
            Spacer()
            Button { deck.togglePlay() } label: {
                Image(systemName: deck.playing ? "pause.fill" : "play.fill")
                    .font(.system(size: 34)).foregroundStyle(.black)
                    .frame(width: 82, height: 82).background(Circle().fill(.white))
                    .contentTransition(.symbolEffect(.replace))
            }
            Spacer()
            Button { deck.next() } label: { Image(systemName: "forward.fill").font(.system(size: 30)) }
            Spacer()
            Menu {
                ForEach(Array(deck.players.enumerated()), id: \.offset) { i, name in
                    Button { deck.openPlayer(i) } label: { Label("Ouvrir \(name)", systemImage: "arrow.up.forward.app") }
                }
            } label: {
                Image(systemName: "ellipsis.circle").font(.title3).foregroundStyle(.secondary)
            }
        }
        .buttonStyle(.plain)
        .foregroundStyle(.white)
    }

    /// Rechercher, playlists, file d'attente (Spotify, via le PC).
    private var spotifyBar: some View {
        HStack(spacing: 10) {
            ForEach(SpTab.allCases) { t in
                Button { spTab = t; haptic() } label: {
                    VStack(spacing: 5) {
                        Image(systemName: t == .search ? "magnifyingglass" : t == .library ? "square.stack.fill" : "list.bullet")
                            .font(.system(size: 17, weight: .semibold))
                        Text(t.title).font(.caption2).lineLimit(1)
                    }
                    .frame(maxWidth: .infinity, minHeight: 54)
                    .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Color.white.opacity(0.1)))
                }
                .buttonStyle(.plain)
                .foregroundStyle(.white)
            }
        }
    }

    private var volume: some View {
        HStack(spacing: 12) {
            Image(systemName: "speaker.fill").foregroundStyle(.secondary)
            Slider(value: Binding(get: { deck.musicVolume }, set: { deck.setMusicVolume($0) }), in: 0...100, onEditingChanged: { editing in
                if !editing { deck.setMusicVolume(deck.musicVolume, final: true) }
            })
            .tint(.white)
            Image(systemName: "speaker.wave.3.fill").foregroundStyle(.secondary)
        }
        .padding(.horizontal, 4)
    }

    private var sourcePicker: some View {
        Menu {
            ForEach(deck.sources) { s in
                Button { deck.choose(s) } label: {
                    if s.id == deck.source { Label(s.name, systemImage: "checkmark") } else { Text(s.name) }
                }
            }
        } label: {
            HStack {
                Image(systemName: "hifispeaker.2.fill")
                Text(deck.musicApp.isEmpty ? "Source" : deck.musicApp)
                Image(systemName: "chevron.up.chevron.down").font(.caption)
            }
            .font(.subheadline.weight(.medium))
            .padding(.horizontal, 16).padding(.vertical, 10)
            .background(Capsule().fill(Color.white.opacity(0.1)))
        }
        .foregroundStyle(.white)
    }

    private func time(_ s: Double) -> String {
        let t = Int(s.rounded(.down))
        return t >= 3600 ? String(format: "%d:%02d:%02d", t / 3600, t / 60 % 60, t % 60) : String(format: "%d:%02d", t / 60, t % 60)
    }
}

struct LyricsView: View {
    @EnvironmentObject var deck: Deck

    var body: some View {
        NavigationStack {
            Group {
                if deck.lyricsKey != deck.trackKey {
                    ProgressView("Recherche des paroles…").frame(maxWidth: .infinity, maxHeight: .infinity)
                } else if deck.lyrics.isEmpty {
                    Text("Pas de paroles trouvées pour ce titre.").foregroundStyle(.secondary).frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    TimelineView(.periodic(from: .now, by: 0.4)) { context in
                        let now = deck.livePosition(context.date)
                        let current = deck.lyricsSynced ? (deck.lyrics.last { $0.time <= now + 0.3 }?.id ?? -1) : -1
                        ScrollViewReader { reader in
                            ScrollView {
                                VStack(alignment: .leading, spacing: 14) {
                                    ForEach(deck.lyrics) { line in
                                        Text(line.text.isEmpty ? "♪" : line.text)
                                            .font(.title3.bold())
                                            .foregroundStyle(!deck.lyricsSynced || line.id == current ? Color.white : Color.white.opacity(0.35))
                                            .id(line.id)
                                            .onTapGesture { if deck.lyricsSynced && deck.canSeek { deck.seek(line.time); haptic() } }
                                    }
                                }
                                .padding()
                                .frame(maxWidth: .infinity, alignment: .leading)
                            }
                            .onChange(of: current) { _, id in
                                withAnimation(.easeInOut(duration: 0.4)) { reader.scrollTo(id, anchor: .center) }
                            }
                        }
                    }
                }
            }
            .navigationTitle(deck.title)
            .navigationBarTitleDisplayMode(.inline)
        }
        .onAppear { deck.lyricsShown(true) }
        .onDisappear { deck.lyricsShown(false) }
    }
}
