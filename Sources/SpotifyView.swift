import SwiftUI

enum SpTab: Int, CaseIterable, Identifiable {
    case search, library, queue
    var id: Int { rawValue }
    var title: String { switch self { case .search: "Rechercher"; case .library: "Playlists"; case .queue: "File d'attente" } }
}

/// Spotify depuis l'iPhone : le PC fait les demandes à Spotify avec ton compte.
struct SpotifyView: View {
    @EnvironmentObject var deck: Deck
    @Environment(\.dismiss) private var dismiss
    @State var tab: SpTab
    @State private var query = ""
    @FocusState private var searching: Bool

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                if deck.sp.on {
                    Picker("", selection: $tab) {
                        ForEach(SpTab.allCases) { Text($0.title).tag($0) }
                    }
                    .pickerStyle(.segmented)
                    .padding(.horizontal).padding(.bottom, 8)
                    switch tab {
                    case .search: searchPage
                    case .library: libraryPage
                    case .queue: queuePage
                    }
                } else {
                    setup
                }
            }
            .background(Theme.bg.ignoresSafeArea())
            .navigationTitle("Spotify")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("OK") { dismiss() } } }
            .overlay(alignment: .bottom) { SpToast() }
        }
        .onChange(of: tab) { _, t in load(t) }
        .onAppear { load(tab) }
    }

    private func load(_ t: SpTab) {
        guard deck.sp.on else { return }
        switch t {
        case .search: if deck.spSearch == nil { searching = true }
        case .library: if deck.spLists == nil { deck.spLoadLists() }
        case .queue: deck.spLoadQueue()
        }
    }

    // MARK: pas encore connecté

    private var setup: some View {
        VStack(spacing: 18) {
            Spacer()
            Image(systemName: "music.note.house.fill").font(.system(size: 56)).foregroundStyle(.green)
            Text("Relier Spotify").font(.title2.bold())
            if deck.sp.hasId {
                Text("Clique ici, puis autorise LegendPixel dans la page Spotify qui s'ouvre sur ton PC.")
                    .multilineTextAlignment(.center).foregroundStyle(.secondary).padding(.horizontal, 30)
                Button { deck.spLogin() } label: {
                    Text("Connecter Spotify").font(.headline).frame(maxWidth: 260).padding(.vertical, 14)
                }
                .buttonStyle(.borderedProminent).tint(.green).foregroundStyle(.black).clipShape(Capsule())
            } else {
                Text("Sur le PC : Réglages LegendPixel > « Téléphone et web » > Spotify : Client ID, puis « Connecter ».")
                    .multilineTextAlignment(.center).foregroundStyle(.secondary).padding(.horizontal, 30)
            }
            Spacer()
        }
    }

    // MARK: recherche

    private var searchPage: some View {
        List {
            Section {
                HStack {
                    Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                    TextField("Titre, artiste, album…", text: $query)
                        .focused($searching)
                        .submitLabel(.search)
                        .autocorrectionDisabled()
                        .onSubmit { deck.spFind(query) }
                    if deck.spBusy { ProgressView() }
                }
            }
            if let r = deck.spSearch {
                if let t = r.tracks, !t.isEmpty {
                    Section("Titres") { ForEach(Array(t.enumerated()), id: \.offset) { _, track in TrackRow(track: track) { deck.spPlay(track) } } }
                }
                if let a = r.artists, !a.isEmpty {
                    Section("Artistes") {
                        ForEach(Array(a.enumerated()), id: \.offset) { _, artist in
                            Button { deck.spPlay(context: artist.u) } label: {
                                HStack(spacing: 12) {
                                    Cover(url: artist.img.flatMap(URL.init(string:)), size: 46, round: true)
                                    Text(artist.n ?? "?").font(.body.weight(.medium))
                                    Spacer()
                                    Image(systemName: "play.circle.fill").font(.title2).foregroundStyle(.green)
                                }
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
                if let l = r.albums, !l.isEmpty { Section("Albums") { ForEach(Array(l.enumerated()), id: \.offset) { _, x in ListRow(list: x) } } }
                if let l = r.lists, !l.isEmpty { Section("Playlists") { ForEach(Array(l.enumerated()), id: \.offset) { _, x in ListRow(list: x) } } }
            }
        }
        .scrollContentBackground(.hidden)
        .scrollDismissesKeyboard(.interactively)
    }

    // MARK: bibliothèque

    private var libraryPage: some View {
        List {
            if let l = deck.spLists {
                NavigationLink {
                    TracksView(id: "liked", kind: "liked", title: "Titres likés", context: nil)
                } label: {
                    HStack(spacing: 12) {
                        Image(systemName: "heart.fill").foregroundStyle(.white).frame(width: 50, height: 50)
                            .background(RoundedRectangle(cornerRadius: 8).fill(LinearGradient(colors: [.indigo, .purple], startPoint: .topLeading, endPoint: .bottomTrailing)))
                        VStack(alignment: .leading) {
                            Text("Titres likés").font(.body.weight(.semibold))
                            if let n = l.liked { Text("\(n) titres").font(.caption).foregroundStyle(.secondary) }
                        }
                    }
                }
                ForEach(Array((l.lists ?? []).enumerated()), id: \.offset) { _, x in ListRow(list: x) }
            } else if deck.spBusy {
                HStack { Spacer(); ProgressView(); Spacer() }.listRowBackground(Color.clear)
            }
        }
        .scrollContentBackground(.hidden)
        .refreshable { deck.spLoadLists() }
    }

    // MARK: file d'attente

    private var queuePage: some View {
        List {
            if let q = deck.spQueue {
                if let now = q.now { Section("En cours") { TrackRow(track: now, canQueue: false) {} } }
                Section("À suivre") {
                    let t = q.tracks ?? []
                    if t.isEmpty { Text("Rien à suivre.").foregroundStyle(.secondary) }
                    ForEach(Array(t.enumerated()), id: \.offset) { _, track in TrackRow(track: track, canQueue: false) {} }
                }
            } else if deck.spBusy {
                HStack { Spacer(); ProgressView(); Spacer() }.listRowBackground(Color.clear)
            }
        }
        .scrollContentBackground(.hidden)
        .refreshable { deck.spLoadQueue() }
    }
}

/// Les titres d'une playlist, d'un album ou des titres likés.
struct TracksView: View {
    @EnvironmentObject var deck: Deck
    let id: String
    let kind: String
    let title: String
    let context: String?

    var body: some View {
        let data = deck.spTracks[id]
        let tracks = data?.tracks ?? []
        List {
            if !tracks.isEmpty {
                Button {
                    if let context { deck.spPlay(context: context) } else { deck.spPlayAll(tracks, from: tracks[0]) }
                } label: {
                    Label("Tout lire", systemImage: "play.fill").font(.headline).frame(maxWidth: .infinity).padding(.vertical, 6)
                }
                .buttonStyle(.borderedProminent).tint(.green).foregroundStyle(.black)
                .listRowBackground(Color.clear)
            }
            ForEach(Array(tracks.enumerated()), id: \.offset) { _, track in
                TrackRow(track: track) {
                    if let context { deck.spPlay(track, in: context) } else { deck.spPlayAll(tracks, from: track) }
                }
            }
            if data == nil { HStack { Spacer(); ProgressView(); Spacer() }.listRowBackground(Color.clear) }
        }
        .scrollContentBackground(.hidden)
        .background(Theme.bg.ignoresSafeArea())
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { deck.spLoad(id, kind: kind) }
        .refreshable { deck.spLoad(id, kind: kind) }
        .overlay(alignment: .bottom) { SpToast() }
    }
}

struct ListRow: View {
    let list: SpList
    var body: some View {
        NavigationLink {
            TracksView(id: list.id ?? "", kind: list.kind, title: list.title, context: list.u)
        } label: {
            HStack(spacing: 12) {
                Cover(url: list.image, size: 50)
                VStack(alignment: .leading, spacing: 2) {
                    Text(list.title).font(.body.weight(.medium)).lineLimit(1)
                    Text([list.by, list.c.map { "\($0) titres" }].compactMap { $0 }.joined(separator: " · ")).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                }
            }
        }
    }
}

struct TrackRow: View {
    @EnvironmentObject var deck: Deck
    let track: SpTrack
    var canQueue = true
    let play: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            Button(action: play) {
                HStack(spacing: 12) {
                    Cover(url: track.image, size: 46)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(track.title).font(.body.weight(.medium)).lineLimit(1)
                            .foregroundStyle(track.u == deck.sp.uri ? Color.green : Color.white)
                        Text(track.artists).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                    }
                    Spacer(minLength: 0)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            if canQueue {
                Button { deck.spAdd(track) } label: {
                    Image(systemName: "text.badge.plus").font(.title3).foregroundStyle(.secondary).frame(width: 40, height: 40)
                }
                .buttonStyle(.plain)
            }
        }
        .swipeActions(edge: .trailing) {
            if canQueue { Button { deck.spAdd(track) } label: { Label("À la suite", systemImage: "text.badge.plus") }.tint(.green) }
        }
    }
}

struct Cover: View {
    let url: URL?
    var size: CGFloat = 46
    var round = false
    var body: some View {
        AsyncImage(url: url) { phase in
            if let img = phase.image { img.resizable().scaledToFill() } else { ZStack { Color.white.opacity(0.08); Image(systemName: "music.note").foregroundStyle(.tertiary) } }
        }
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: round ? size / 2 : 8, style: .continuous))
    }
}

/// Le petit message du PC (« Ajouté à la file d'attente », une erreur Spotify...).
struct SpToast: View {
    @EnvironmentObject var deck: Deck
    var body: some View {
        if let m = deck.spMessage {
            Text(m)
                .font(.subheadline.weight(.medium))
                .padding(.horizontal, 16).padding(.vertical, 12)
                .background(Capsule().fill(.ultraThinMaterial))
                .padding(.bottom, 18).padding(.horizontal)
                .transition(.move(edge: .bottom).combined(with: .opacity))
                .task(id: m) {
                    try? await Task.sleep(nanoseconds: 3_000_000_000)
                    if deck.spMessage == m { withAnimation { deck.spClearMessage() } }
                }
        }
    }
}
