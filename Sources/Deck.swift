import SwiftUI
import UIKit

struct PC: Codable, Identifiable, Hashable {
    var id = UUID()
    var name: String
    var host: String
    var port: Int
    var pcid: String? = nil      // identité du PC, pour le retrouver si son adresse change
    var hostname: String? = nil  // nom Windows du PC (NOM.local)
}

struct PCStats {
    var cpu = 0.0, gpu = 0.0, ram = 0.0, cpuTemp = 0.0, gpuTemp = 0.0, ramUsed = 0.0, ramTotal = 0.0, down = 0.0, up = 0.0
    var battery: Int? = nil
    var plugged = true
}

struct AppItem: Identifiable { let id: Int; let name: String; let icon: UIImage? }
struct Source: Identifiable, Hashable { let id: String; let name: String }
struct Lyric: Identifiable { let id: Int; let time: Double; let text: String }
struct DiscordState: Equatable { var mute = false, deaf = false, stream = false }

enum LinkState: Equatable { case idle, connecting, approving, online, denied, offline }

/// La liaison avec LegendPixel (« PC Deck ») : une connexion WebSocket sur le Wi-Fi, autorisée une fois sur le PC.
@MainActor
final class Deck: ObservableObject {
    @Published private(set) var pcs: [PC] = []
    @Published private(set) var currentID: UUID?
    @Published private(set) var link: LinkState = .idle

    @Published private(set) var volume = 0.0
    @Published private(set) var muted = false
    @Published private(set) var micMuted = false

    @Published private(set) var hasMusic = false
    @Published private(set) var musicApp = ""
    @Published private(set) var title = ""
    @Published private(set) var artist = ""
    @Published private(set) var album = ""
    @Published private(set) var playing = false
    @Published private(set) var position = 0.0
    @Published private(set) var positionAt = Date()
    @Published private(set) var length = 0.0
    @Published private(set) var musicVolume = -1.0
    @Published private(set) var shuffle = false
    @Published private(set) var canSeek = false
    @Published private(set) var accent: Color?
    @Published private(set) var cover: UIImage?
    @Published private(set) var source = ""
    @Published private(set) var sources: [Source] = []
    @Published private(set) var players: [String] = []
    @Published private(set) var lyrics: [Lyric] = []
    @Published private(set) var lyricsSynced = false
    @Published private(set) var lyricsKey = ""

    @Published private(set) var apps: [AppItem] = []
    @Published private(set) var stats = PCStats()
    @Published private(set) var discord: DiscordState?
    @Published private(set) var lightsSync: Bool?
    @Published var seeking = false
    @Published private(set) var finding = false

    // Spotify (via le PC)
    @Published private(set) var sp = SpState()
    @Published private(set) var spSearch: SpSearch?
    @Published private(set) var spLists: SpLists?
    @Published private(set) var spTracks: [String: SpTracks] = [:]
    @Published private(set) var spQueue: SpQueue?
    @Published private(set) var spMessage: String?
    @Published private(set) var spBusy = false

    var current: PC? { pcs.first { $0.id == currentID } }
    var trackKey: String { artist + "|" + title }

    private var task: URLSessionWebSocketTask?
    private let session = URLSession(configuration: .default)
    private var generation = 0
    private var pendingPair: String?
    private var deviceName = "iPhone"
    private var retry: Task<Void, Never>?
    private var active = true
    private var lyricsWanted = false
    private var askedLyrics = ""
    private var lastSent: [String: Date] = [:]
    private var mx = 0.0, my = 0.0, lastMove = Date.distantPast, scrollRest = 0.0, hscrollRest = 0.0
    private var failures = 0
    private var finder: Task<Void, Never>?
    var padSpeed: Double { let v = UserDefaults.standard.double(forKey: "padSpeed"); return v > 0 ? v : 1 }

    init() {
        let d = UserDefaults.standard
        if let data = d.data(forKey: "pcs"), let list = try? JSONDecoder().decode([PC].self, from: data) { pcs = list }
        if let s = d.string(forKey: "current"), let u = UUID(uuidString: s), pcs.contains(where: { $0.id == u }) { currentID = u } else { currentID = pcs.first?.id }
        deviceName = d.string(forKey: "deviceName") ?? "iPhone"
    }

    // MARK: - PC enregistrés

    private func save() {
        if let data = try? JSONEncoder().encode(pcs) { UserDefaults.standard.set(data, forKey: "pcs") }
        UserDefaults.standard.set(currentID?.uuidString, forKey: "current")
    }

    /// Le code QR du PC contient http://ADRESSE:PORT/deck#CODE
    func pair(link text: String, name: String) -> Bool {
        guard let url = URL(string: text.trimmingCharacters(in: .whitespacesAndNewlines)),
              url.scheme == "http", let host = url.host, url.path.hasSuffix("/deck"),
              let code = url.fragment, !code.isEmpty else { return false }
        let port = url.port ?? 80
        let clean = name.trimmingCharacters(in: .whitespaces)
        deviceName = clean.isEmpty ? "iPhone" : String(clean.prefix(30))
        UserDefaults.standard.set(deviceName, forKey: "deviceName")
        let pc = pcs.first { $0.host == host && $0.port == port } ?? PC(name: "Mon PC", host: host, port: port)
        if !pcs.contains(where: { $0.id == pc.id }) { pcs.append(pc) }
        Keychain.delete(pc.id.uuidString)
        currentID = pc.id
        save()
        reset()
        pendingPair = code
        connect()
        return true
    }

    func rename(_ pc: PC, to name: String) {
        guard let i = pcs.firstIndex(where: { $0.id == pc.id }) else { return }
        let n = name.trimmingCharacters(in: .whitespaces)
        pcs[i].name = n.isEmpty ? "Mon PC" : n
        save()
    }

    func forget(_ pc: PC) {
        Keychain.delete(pc.id.uuidString)
        pcs.removeAll { $0.id == pc.id }
        if currentID == pc.id { currentID = pcs.first?.id; disconnect(); reset(); connect() }
        save()
    }

    func select(_ pc: PC) {
        guard currentID != pc.id else { return }
        currentID = pc.id
        save()
        disconnect(); reset(); connect()
    }

    private func reset() {
        hasMusic = false; title = ""; artist = ""; album = ""; cover = nil; accent = nil; apps = []; players = []; sources = []
        discord = nil; lightsSync = nil; stats = PCStats(); lyrics = []; lyricsKey = ""; askedLyrics = ""
        sp = SpState(); spSearch = nil; spLists = nil; spTracks = [:]; spQueue = nil; spMessage = nil
    }

    // MARK: - Connexion

    func wake() { active = true; if link != .online && link != .approving { connect() } }

    func sleep() { active = false; disconnect(); link = .idle }

    private func disconnect() {
        retry?.cancel()
        generation += 1
        task?.cancel(with: .goingAway, reason: nil)
        task = nil
    }

    func reconnect() { connect() }

    func connect() {
        retry?.cancel()
        guard active, let pc = current, let url = URL(string: "ws://\(pc.host):\(pc.port)/deck/ws") else { return }
        disconnect()
        let gen = generation
        var request = URLRequest(url: url)
        request.timeoutInterval = 8
        request.setValue("http://\(pc.host):\(pc.port)", forHTTPHeaderField: "Origin")
        let t = session.webSocketTask(with: request)
        t.maximumMessageSize = 16 << 20
        task = t
        let token = Keychain.get(pc.id.uuidString)
        link = token == nil && pendingPair != nil ? .approving : .connecting
        askedLyrics = ""
        t.resume()
        var hello: [String: Any] = ["name": deviceName]
        if let token { hello["token"] = token }
        if let pendingPair { hello["pair"] = pendingPair }
        send(hello)
        listen(t, gen)
    }

    private func listen(_ t: URLSessionWebSocketTask, _ gen: Int) {
        t.receive { [weak self] result in
            Task { @MainActor [weak self] in
                guard let self, gen == self.generation else { return }
                switch result {
                case .success(let message):
                    switch message {
                    case .string(let s): self.handle(Data(s.utf8))
                    case .data(let d): self.handle(d)
                    @unknown default: break
                    }
                    self.listen(t, gen)
                case .failure:
                    self.lost(gen)
                }
            }
        }
    }

    private func lost(_ gen: Int) {
        guard gen == generation else { return }
        task = nil
        if link == .denied { return }
        link = .offline
        guard active else { return }
        failures += 1
        if failures >= 2 { find() }
        retry = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 2_500_000_000)
            guard !Task.isCancelled else { return }
            self?.connect()
        }
    }

    private func num(_ v: Any?, _ fallback: Double = 0) -> Double { (v as? NSNumber)?.doubleValue ?? fallback }

    static func image(_ s: String?) -> UIImage? {
        guard let s, let comma = s.firstIndex(of: ",") else { return nil }
        guard let data = Data(base64Encoded: String(s[s.index(after: comma)...])) else { return nil }
        return UIImage(data: data)
    }

    private func handle(_ data: Data) {
        guard let o = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] else { return }
        if o["denied"] != nil {
            if let pc = current, pendingPair == nil { Keychain.delete(pc.id.uuidString) } // le PC a oublié ce téléphone
            pendingPair = nil
            link = .denied
            disconnect()
            return
        }
        if let token = o["token"] as? String, let pc = current {
            Keychain.set(token, for: pc.id.uuidString)
            pendingPair = nil
            online()
            haptic(.medium)
            return
        }
        if let list = o["apps"] as? [[String: Any]] {
            apps = list.enumerated().map { AppItem(id: $0.offset, name: $0.element["n"] as? String ?? "", icon: Self.image($0.element["i"] as? String)) }
            online()
            return
        }
        if let p = o["players"] as? [String] { players = p; return }
        if let l = o["lyr"] as? [String: Any] {
            lyricsKey = l["key"] as? String ?? ""
            lyricsSynced = l["synced"] as? Bool ?? false
            let lines = (l["lines"] as? [[String: Any]]) ?? []
            lyrics = lines.enumerated().map { Lyric(id: $0.offset, time: num($0.element["t"]), text: $0.element["s"] as? String ?? "") }
            return
        }
        if let r = o["sp"], let d = try? JSONSerialization.data(withJSONObject: r), let reply = try? JSONDecoder().decode(SpReply.self, from: d) { spHandle(reply); return }
        guard o["vol"] != nil else { return }
        if link != .online { online() }

        volume = num(o["vol"]); muted = o["mute"] as? Bool ?? false; micMuted = o["mic"] as? Bool ?? false
        hasMusic = o["has"] as? Bool ?? false
        musicApp = o["app"] as? String ?? ""
        title = o["title"] as? String ?? ""
        artist = o["artist"] as? String ?? ""
        album = o["album"] as? String ?? ""
        playing = o["play"] as? Bool ?? false
        length = num(o["len"])
        if !seeking { position = num(o["pos"]); positionAt = Date() }
        musicVolume = num(o["mvol"], -1)
        shuffle = o["shuf"] as? Bool ?? false
        canSeek = o["seek"] as? Bool ?? false
        accent = (o["color"] as? String).flatMap { Color(hex: $0) }
        source = o["src"] as? String ?? ""
        if let list = o["srcs"] as? [[String: Any]] {
            sources = list.compactMap { d in (d["id"] as? String).map { Source(id: $0, name: d["n"] as? String ?? $0) } }
        }
        if let c = o["cover"] as? String { cover = c.isEmpty ? nil : Self.image(c) }
        if let p = o["pc"] as? [String: Any] {
            stats = PCStats(cpu: num(p["cpu"]), gpu: num(p["gpu"]), ram: num(p["ram"]), cpuTemp: num(p["ct"]), gpuTemp: num(p["gt"]),
                            ramUsed: num(p["ru"]), ramTotal: num(p["rt"]), down: num(p["dn"]), up: num(p["up"]),
                            battery: (p["bat"] as? NSNumber)?.intValue, plugged: p["ac"] as? Bool ?? true)
        }
        if let d = o["dc"] as? [String: Any] {
            discord = DiscordState(mute: d["mute"] as? Bool ?? false, deaf: d["deaf"] as? Bool ?? false, stream: d["stream"] as? Bool ?? false)
        } else { discord = nil }
        if let a = o["amb"] as? [String: Any] { lightsSync = a["sync"] as? Bool ?? false } else { lightsSync = nil }
        if let p = o["sp"] as? [String: Any] {
            var n = SpState(on: p["on"] as? Bool ?? false, hasId: p["id"] as? Bool ?? false, uri: p["u"] as? String, liked: p["like"] as? Bool ?? false)
            if let until = likeUntil, Date() < until, n.uri == sp.uri { n.liked = sp.liked } // le PC n'a pas encore relu
            sp = n
        } else { sp = SpState() }
        askLyrics()
    }

    // MARK: - Commandes

    func send(_ o: [String: Any]) {
        guard let t = task, let data = try? JSONSerialization.data(withJSONObject: o), let s = String(data: data, encoding: .utf8) else { return }
        t.send(.string(s)) { _ in }
    }

    func cmd(_ type: String, _ extra: [String: Any] = [:]) {
        var o = extra
        o["t"] = type
        send(o)
    }

    func act(_ v: String) { cmd("do", ["v": v]); haptic() }

    /// Pour les curseurs : pas plus de 20 envois par seconde, mais toujours la dernière valeur.
    func slide(_ type: String, _ value: Double, final: Bool = false) {
        let now = Date()
        if !final, let last = lastSent[type], now.timeIntervalSince(last) < 0.05 { return }
        lastSent[type] = now
        cmd(type, ["v": Int(value.rounded())])
    }

    func setVolume(_ v: Double, final: Bool = false) { volume = v; slide("v", v, final: final) }
    func setMusicVolume(_ v: Double, final: Bool = false) { musicVolume = v; slide("mv", v, final: final) }

    func togglePlay() {
        position = livePosition(); positionAt = Date()
        playing.toggle()
        act("play")
    }
    func next() { act("next") }
    func previous() { act("prev") }
    func toggleShuffle() { shuffle.toggle(); cmd("shuf"); haptic() }
    func choose(_ s: Source) { source = s.id; cmd("src", ["v": s.id]); haptic() }
    func openPlayer(_ i: Int) { cmd("open", ["i": i]); haptic() }
    func launch(_ app: AppItem) { cmd("a", ["i": app.id]); haptic(.medium) }

    func seek(_ seconds: Double) {
        position = seconds; positionAt = Date()
        cmd("q", ["v": seconds])
    }

    func livePosition(_ at: Date = Date()) -> Double {
        let p = position + (playing ? at.timeIntervalSince(positionAt) : 0)
        return length > 0 ? min(max(p, 0), length) : max(p, 0)
    }

    func lyricsShown(_ on: Bool) { lyricsWanted = on; askLyrics() }

    private func askLyrics() {
        guard lyricsWanted, hasMusic, !title.isEmpty, trackKey != askedLyrics else { return }
        askedLyrics = trackKey
        cmd("lyr")
    }

    func power(_ what: String) { cmd("pw", ["v": what]); haptic(.heavy) }

    // MARK: - Retrouver le PC

    private func online() {
        link = .online; pendingPair = nil; failures = 0
        finder?.cancel(); finder = nil; finding = false
        guard let pc = current else { return }
        Task { [weak self] in
            guard let me = await Finder.identity(host: pc.host, port: pc.port) else { return }
            await MainActor.run {
                guard let self, let i = self.pcs.firstIndex(where: { $0.id == pc.id }) else { return }
                if self.pcs[i].pcid == me.id && self.pcs[i].hostname == me.name { return }
                self.pcs[i].pcid = me.id; self.pcs[i].hostname = me.name
                if self.pcs[i].name == "Mon PC", let n = me.name, !n.isEmpty { self.pcs[i].name = n }
                self.save()
            }
        }
    }

    /// L'adresse du PC a peut-être changé (box redémarrée...) : on le cherche sur le Wi-Fi.
    func find() {
        guard finder == nil, let pc = current, let id = pc.pcid else { return }
        finding = true
        finder = Task { [weak self] in
            let host = await Finder.find(id: id, hostname: pc.hostname, port: pc.port)
            await MainActor.run {
                guard let self else { return }
                self.finder = nil; self.finding = false
                guard let host, !Task.isCancelled, let i = self.pcs.firstIndex(where: { $0.id == pc.id }) else { return }
                if self.pcs[i].host != host { self.pcs[i].host = host; self.save() }
                self.failures = 0
                self.connect()
            }
        }
    }

    // MARK: - Spotify

    private var likeUntil: Date?

    private func spHandle(_ r: SpReply) {
        spBusy = false
        if let s = r.search { spSearch = s; if let e = s.error { spMessage = e } }
        if let l = r.lists { spLists = l; if let e = l.error { spMessage = e } }
        if let t = r.tracks, let id = t.id { spTracks[id] = t; if let e = t.error { spMessage = e } }
        if let q = r.queue { spQueue = q; if let e = q.error { spMessage = e } }
        if let e = r.error { spMessage = e } else if let i = r.info { spMessage = i }
        else if r.done == "add" { spMessage = "Ajouté à la file d'attente"; haptic(.medium); spAsk("queue") }
        else if r.done == "play" { haptic(.medium) }
    }

    func spAsk(_ a: String, _ extra: [String: Any] = [:]) {
        var o = extra; o["t"] = "sp"; o["a"] = a
        if a != "like" && a != "add" && a != "play" { spBusy = true }
        send(o)
    }
    func spClearMessage() { spMessage = nil }
    func spLogin() { spAsk("login") }
    func spFind(_ q: String) { let t = q.trimmingCharacters(in: .whitespaces); guard !t.isEmpty else { return }; spAsk("search", ["q": t]) }
    func spLoadLists() { spAsk("lists") }
    func spLoad(_ id: String, kind: String) { spAsk("tracks", ["id": id, "kind": kind]) }
    func spLoadQueue() { spAsk("queue") }
    func spPlay(_ track: SpTrack?, in context: String? = nil) {
        var o: [String: Any] = [:]
        if let context { o["ctx"] = context }
        if let track { o["u"] = track.u }
        spAsk("play", o)
    }
    func spPlay(context: String) { spAsk("play", ["ctx": context]) }
    /// Une liste sans adresse Spotify à elle (titres likés) : on envoie jusqu'à 50 titres autour de celui choisi.
    func spPlayAll(_ list: [SpTrack], from t: SpTrack) {
        let i = list.firstIndex(of: t) ?? 0
        let start = max(0, min(i - 10, list.count - 50))
        let window = list[start..<min(list.count, start + 50)].map(\.u)
        spAsk("play", ["us": Array(window), "u": t.u])
    }
    func spAdd(_ t: SpTrack) { spAsk("add", ["u": t.u]) }
    func spToggleLike() {
        guard let u = sp.uri else { return }
        sp.liked.toggle(); likeUntil = Date().addingTimeInterval(4)
        spAsk("like", ["u": u, "on": sp.liked])
        haptic(.medium)
    }

    // MARK: - Souris et clavier

    func move(_ dx: Double, _ dy: Double) {
        let speed = (dx * dx + dy * dy).squareRoot()
        let gain = (1.5 + min(speed, 40) * 0.07) * padSpeed // accélère quand le doigt va vite
        mx += dx * gain; my += dy * gain
        let now = Date()
        guard now.timeIntervalSince(lastMove) > 1.0 / 90 else { return }
        let ix = Int(mx), iy = Int(my)
        guard ix != 0 || iy != 0 else { return }
        mx -= Double(ix); my -= Double(iy); lastMove = now
        cmd("m", ["x": ix, "y": iy])
    }

    func endMove() { mx = 0; my = 0 }

    func scroll(_ dy: Double) {
        scrollRest += dy * 5
        let i = Int(scrollRest)
        guard abs(i) >= 20 else { return }
        scrollRest -= Double(i)
        cmd("s", ["y": i])
    }

    /// Défilement horizontal, à deux doigts (sens naturel, comme sur l'iPhone).
    func hscroll(_ dx: Double) {
        hscrollRest -= dx * 5
        let i = Int(hscrollRest)
        guard abs(i) >= 20 else { return }
        hscrollRest -= Double(i)
        cmd("h", ["x": i])
    }

    func click(right: Bool = false) { cmd("c", ["b": right ? 1 : 0]); haptic(.rigid) }
    func hold(_ down: Bool) { cmd("d", ["v": down ? 1 : 0]); haptic(.medium) }
    func type(_ text: String) { guard !text.isEmpty else { return }; cmd("x", ["v": text]); haptic() }
    func key(_ k: String) { cmd("k", ["v": k]); haptic() }
}
