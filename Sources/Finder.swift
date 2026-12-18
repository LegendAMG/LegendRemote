import Foundation
import Darwin

/// Retrouve un PC déjà associé quand son adresse a changé sur le Wi-Fi :
/// d'abord par son nom (NOM.local), puis en demandant à chaque adresse du réseau qui elle est (/deck/id).
enum Finder {
    struct Identity: Decodable { let id: String; let name: String? }

    private static let session: URLSession = {
        let c = URLSessionConfiguration.ephemeral
        c.timeoutIntervalForRequest = 1.2
        c.timeoutIntervalForResource = 2
        c.httpMaximumConnectionsPerHost = 2
        c.waitsForConnectivity = false
        return URLSession(configuration: c)
    }()

    static func identity(host: String, port: Int) async -> Identity? {
        guard let url = URL(string: "http://\(host):\(port)/deck/id") else { return nil }
        guard let (data, response) = try? await session.data(from: url), (response as? HTTPURLResponse)?.statusCode == 200 else { return nil }
        return try? JSONDecoder().decode(Identity.self, from: data)
    }

    /// L'adresse où répond le PC qui a cet identifiant, ou nil.
    static func find(id: String, hostname: String?, port: Int) async -> String? {
        if let h = hostname, !h.isEmpty {
            let local = h.lowercased() + ".local"
            if let me = await identity(host: local, port: port), me.id == id { return local }
        }
        let hosts = subnet()
        guard !hosts.isEmpty else { return nil }
        return await withTaskGroup(of: String?.self) { group in
            var next = 0
            func add() {
                guard next < hosts.count else { return }
                let h = hosts[next]; next += 1
                group.addTask { await identity(host: h, port: port)?.id == id ? h : nil }
            }
            for _ in 0..<min(48, hosts.count) { add() }
            while let r = await group.next() {
                if let r { group.cancelAll(); return r }
                add()
            }
            return nil
        }
    }

    /// Les adresses du réseau Wi-Fi (au plus 1024), la nôtre exceptée, les plus proches d'abord.
    static func subnet() -> [String] {
        var list: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&list) == 0, let first = list else { return [] }
        defer { freeifaddrs(list) }
        var mine: UInt32 = 0, mask: UInt32 = 0
        var p: UnsafeMutablePointer<ifaddrs>? = first
        while let a = p {
            defer { p = a.pointee.ifa_next }
            guard let sa = a.pointee.ifa_addr, sa.pointee.sa_family == UInt8(AF_INET), let nm = a.pointee.ifa_netmask else { continue }
            let name = String(cString: a.pointee.ifa_name)
            guard name == "en0" || (mine == 0 && name.hasPrefix("en")) else { continue }
            mine = sa.withMemoryRebound(to: sockaddr_in.self, capacity: 1) { UInt32(bigEndian: $0.pointee.sin_addr.s_addr) }
            mask = nm.withMemoryRebound(to: sockaddr_in.self, capacity: 1) { UInt32(bigEndian: $0.pointee.sin_addr.s_addr) }
            if name == "en0" { break }
        }
        guard mine != 0 else { return [] }
        if mask == 0 || ~mask > 1023 { mask = 0xFFFF_FC00 } // grands réseaux : seulement les 1024 adresses autour de nous
        let net = mine & mask, size = ~mask
        guard size >= 2 else { return [] }
        var out: [UInt32] = []
        for i in 1..<size where net + i != mine { out.append(net + i) }
        out.sort { abs(Int64($0) - Int64(mine)) < abs(Int64($1) - Int64(mine)) }
        return out.map { "\($0 >> 24).\(($0 >> 16) & 255).\(($0 >> 8) & 255).\($0 & 255)" }
    }
}
