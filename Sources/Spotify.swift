import Foundation

// Ce que le PC renvoie pour Spotify (il parle à Spotify à la place du téléphone).

struct SpTrack: Decodable, Hashable { let u: String; let n: String?; let a: String?; let img: String?; let d: Int? }
struct SpList: Decodable, Hashable { let u: String?; let id: String?; let n: String?; let img: String?; let by: String?; let c: Int? }
struct SpArtist: Decodable, Hashable { let u: String; let n: String?; let img: String? }

struct SpSearch: Decodable { var q: String?; var tracks: [SpTrack]?; var artists: [SpArtist]?; var albums: [SpList]?; var lists: [SpList]?; var error: String? }
struct SpLists: Decodable { var liked: Int?; var lists: [SpList]?; var error: String? }
struct SpTracks: Decodable { var id: String?; var tracks: [SpTrack]?; var error: String? }
struct SpQueue: Decodable { var now: SpTrack?; var tracks: [SpTrack]?; var error: String? }

struct SpReply: Decodable {
    var info: String?
    var error: String?
    var done: String?
    var search: SpSearch?
    var lists: SpLists?
    var tracks: SpTracks?
    var queue: SpQueue?
}

/// L'état Spotify envoyé chaque seconde : connecté ? titre en cours liké ?
struct SpState: Equatable { var on = false; var hasId = false; var uri: String?; var liked = false }

extension SpTrack {
    var title: String { n ?? "?" }
    var artists: String { a ?? "" }
    var image: URL? { img.flatMap(URL.init(string:)) }
}

extension SpList {
    var title: String { n ?? "?" }
    var image: URL? { img.flatMap(URL.init(string:)) }
    var kind: String { (u ?? "").hasPrefix("spotify:album:") ? "album" : "playlist" }
}
