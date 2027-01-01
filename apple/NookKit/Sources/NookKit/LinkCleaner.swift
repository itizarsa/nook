import Foundation

/// Strips tracking query parameters from a captured link. Every other parameter, its order and its encoding stay as
/// they were, as does the fragment; a `?` with nothing left after it goes. Only new captures pass through here;
/// stored links are never rewritten. `backend/src/links.ts` mirrors it for agent captures.
public enum LinkCleaner {
    /// Dropped on every site.
    static let always: Set<String> = [
        "fbclid", "gclid", "dclid", "gbraid", "wbraid", "msclkid", "mc_cid", "mc_eid", "igsh", "igshid",
        "ref", "ref_src", "_hsenc", "_hsmi", "mkt_tok", "yclid", "twclid", "li_fat_id", "vero_id", "__s", "_bhlid",
    ]
    static let prefixes = ["utm_", "oly_"]
    /// Share tracking only these sites add, where the same name may mean something elsewhere.
    static let bySite: [(hosts: [String], names: Set<String>)] = [
        (["youtube.com", "youtu.be"], ["si", "feature", "pp"]),
        (["spotify.com"], ["si", "nd", "context"]),
        (["x.com", "twitter.com"], ["s", "t"]),
    ]

    static func onSite(_ host: String, _ domains: [String]) -> Bool {
        domains.contains { host == $0 || host.hasSuffix(".\($0)") }
    }

    public static func clean(_ link: String) -> String {
        // A `?` inside the fragment isn't a query.
        guard let q = link.firstIndex(of: "?"), link.firstIndex(of: "#").map({ $0 > q }) ?? true else { return link }
        let hash = link[q...].firstIndex(of: "#") ?? link.endIndex
        let base = link[..<q]
        let query = link[link.index(after: q)..<hash]
        let fragment = link[hash...]
        let parts = URLComponents(string: link)
        let host = parts?.host?.lowercased() ?? ""
        // X adds random share tokens (`a=`, `2A=`, …) to posts; a post needs no query at all.
        if onSite(host, ["x.com", "twitter.com"]), parts?.path.contains("/status/") == true { return String(base + fragment) }
        let siteNames = bySite.filter { onSite(host, $0.hosts) }
            .reduce(into: Set<String>()) { $0.formUnion($1.names) }
        let kept = query.split(separator: "&", omittingEmptySubsequences: true).filter { pair in
            let raw = pair.split(separator: "=", maxSplits: 1, omittingEmptySubsequences: false).first.map(String.init) ?? ""
            let name = (raw.removingPercentEncoding ?? raw).lowercased()
            return !(always.contains(name) || siteNames.contains(name) || prefixes.contains { name.hasPrefix($0) })
        }
        return base + (kept.isEmpty ? "" : "?" + kept.joined(separator: "&")) + fragment
    }
}
