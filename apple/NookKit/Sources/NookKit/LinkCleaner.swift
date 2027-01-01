import Foundation

/// Strips tracking query parameters from a captured link. Every other parameter, its order and its encoding stay as
/// they were, as does the fragment; a `?` with nothing left after it goes. Only new captures pass through here;
/// stored links are never rewritten. `backend/src/links.ts` mirrors it for agent captures.
public enum LinkCleaner {
    /// Dropped on every site.
    static let always: Set<String> = [
        "fbclid", "gclid", "dclid", "gbraid", "wbraid", "msclkid", "mc_cid", "mc_eid", "igsh", "igshid",
        "ref", "ref_src", "_hsenc", "_hsmi", "mkt_tok", "yclid", "twclid", "li_fat_id", "vero_id", "__s",
    ]
    static let prefixes = ["utm_", "oly_"]
    /// Share tracking only these sites add, where the same name may mean something elsewhere.
    static let bySite: [(hosts: [String], names: Set<String>)] = [
        (["youtube.com", "youtu.be"], ["si", "feature", "pp"]),
        (["spotify.com"], ["si", "nd", "context"]),
        (["x.com", "twitter.com"], ["s", "t"]),
    ]

    public static func clean(_ link: String) -> String {
        // A `?` inside the fragment isn't a query.
        guard let q = link.firstIndex(of: "?"), link.firstIndex(of: "#").map({ $0 > q }) ?? true else { return link }
        let hash = link[q...].firstIndex(of: "#") ?? link.endIndex
        let base = link[..<q]
        let query = link[link.index(after: q)..<hash]
        let fragment = link[hash...]
        let host = URLComponents(string: link)?.host?.lowercased() ?? ""
        let siteNames = bySite.filter { site in site.hosts.contains { host == $0 || host.hasSuffix(".\($0)") } }
            .reduce(into: Set<String>()) { $0.formUnion($1.names) }
        let kept = query.split(separator: "&", omittingEmptySubsequences: true).filter { pair in
            let raw = pair.split(separator: "=", maxSplits: 1, omittingEmptySubsequences: false).first.map(String.init) ?? ""
            let name = (raw.removingPercentEncoding ?? raw).lowercased()
            return !(always.contains(name) || siteNames.contains(name) || prefixes.contains { name.hasPrefix($0) })
        }
        return base + (kept.isEmpty ? "" : "?" + kept.joined(separator: "&")) + fragment
    }
}
