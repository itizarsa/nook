import type { Item } from "./domain.ts"

// Mirrors apple/NookKit/Sources/NookKit/LinkCleaner.swift; keep the two lists the same.
const always = new Set([
  "fbclid", "gclid", "dclid", "gbraid", "wbraid", "msclkid", "mc_cid", "mc_eid", "igsh", "igshid",
  "ref", "ref_src", "_hsenc", "_hsmi", "mkt_tok", "yclid", "twclid", "li_fat_id", "vero_id", "__s", "_bhlid"
])
const prefixes = ["utm_", "oly_"]
/** Share tracking only these sites add, where the same name may mean something elsewhere. */
const bySite: ReadonlyArray<{ hosts: ReadonlyArray<string>; names: ReadonlyArray<string> }> = [
  { hosts: ["youtube.com", "youtu.be"], names: ["si", "feature", "pp"] },
  { hosts: ["spotify.com"], names: ["si", "nd", "context"] },
  { hosts: ["x.com", "twitter.com"], names: ["s", "t"] }
]

const parse = (link: string) => {
  try {
    const u = new URL(link)
    return { host: u.hostname.toLowerCase(), path: u.pathname }
  } catch {
    return { host: "", path: "" }
  }
}

const onSite = (host: string, domains: ReadonlyArray<string>) => domains.some((d) => host === d || host.endsWith(`.${d}`))

const decode = (s: string) => {
  try {
    return decodeURIComponent(s)
  } catch {
    return s
  }
}

/**
 * Strips tracking query parameters from a captured link. Every other parameter, its order and its encoding stay,
 * as does the fragment; a `?` with nothing left after it goes.
 */
export const cleanLink = (link: string): string => {
  const q = link.indexOf("?")
  const h = link.indexOf("#")
  // No query, or the `?` is inside the fragment.
  if (q === -1 || (h !== -1 && h < q)) return link
  const hash = h === -1 ? link.length : h
  const { host, path } = parse(link)
  // X adds random share tokens (`a=`, `2A=`, …) to posts; a post needs no query at all.
  if (onSite(host, ["x.com", "twitter.com"]) && path.includes("/status/")) return link.slice(0, q) + link.slice(hash)
  const siteNames = new Set(bySite.filter((s) => onSite(host, s.hosts)).flatMap((s) => s.names))
  const kept = link.slice(q + 1, hash).split("&").filter((pair) => {
    if (pair === "") return false
    const name = decode(pair.split("=", 1)[0]!).toLowerCase()
    return !(always.has(name) || siteNames.has(name) || prefixes.some((p) => name.startsWith(p)))
  })
  return link.slice(0, q) + (kept.length === 0 ? "" : `?${kept.join("&")}`) + link.slice(hash)
}

/** A new link item with its URL cleaned, and its title too when the title is the bare URL. */
export const cleanLinkItem = <T extends Pick<Item, "kind" | "title" | "meta">>(item: T): T => {
  const url = item.meta.url
  if (item.kind !== "link" || typeof url !== "string") return item
  const clean = cleanLink(url)
  if (clean === url) return item
  return { ...item, title: item.title.trim() === url ? clean : item.title, meta: { ...item.meta, url: clean } }
}
