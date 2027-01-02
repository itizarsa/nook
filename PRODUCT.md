# Product

## Platform

ios

Native Apple app: macOS 27+ (primary, SwiftUI + AppKit) and iOS 27+ (SwiftUI + UIKit), sharing one Swift package. HTML prototypes are review artifacts kept outside the repo.

## Stack

- Clients: SwiftUI for Mac and iPhone. The iPhone app ships through TestFlight (internal testing). No CloudKit, no APNs. Exactly one extension: the Share Extension. No widget.
- Backend: Effect (TypeScript) on a Cloudflare Worker, D1 for data, R2 for full media copies, deployed with Alchemy. Durable Objects only if needed.
- Agent access: agents can capture into and read from the inbox over MCP.
- No push alerts.
- Swift builds and simulators need the Mac; the backend builds on the Linux devbox.

## Users

One person (the owner), using it daily on a Mac at a desk and an iPhone on the move. Jobs: capture anything fast into one inbox, sort tasks by urgency and importance, and plan the day in time blocks.

## Product Purpose

A fast, light personal home for notes, saved media, tasks and the day plan. Success: capture takes seconds from anywhere and nothing gets lost.

## Positioning

Everything the owner and their agents capture lands in ONE inbox. Notes, tasks, links, media and the day plan are one Item model linked by @mentions.

## Operating Context

- Mac: one capture card with destination chips, opened by ⌘N over any page (the Inbox also shows a small Capture pill) and by the global ⌘⇧Space over any app like a launcher (also in the File menu); ⌘K to find anything or create what the page holds. Both start from the page you are on: a task on Tasks, a note on Notes. No menu bar item. Images, videos and links dropped or pasted onto the window or the capture panel take the Share Extension's path (kept as full copies, sent to the panel's destination). On-device titles for untitled notes and tag suggestions on Inbox items come from Apple's Foundation Models where the Mac has them; nothing goes over the network.
- iPhone: Share Extension (images, videos, links, text kept as full copies, with an optional note and tags; sent to the Inbox, a Do, Plan or Today task, or a Note filed in Notes), Shortcuts ("Capture to Nook" with a
  destination, an App Intent in the app itself, so no second extension), dictation from the capture bar's mic. The extension works offline: it leaves each share in the App Group and the app files it into the Inbox and uploads the media.
- Agents (local and on a remote EC2 devbox) connect over MCP to capture, search and read items.

## Capabilities and Constraints

- Item kinds: note, task, link, image, video, text. Fields: title, body, meta JSON. Link table for mentions and backlinks. Typing `@` in any body editor picks an item to mention; the clients index a body's mentions on save (as the server does on push), so "Mentioned in" shows offline. A Day is a note for a date with time blocks pointing at items.
- Tasks live in four Eisenhower quadrants: Do, Plan, Delegate, Drop.
- Scratchpad: one always-there page for quick typing (a `note` with `meta.scratchpad`, out of the Inbox and Notes); markdown renders inline as you type, it saves itself, and Move to Notes files its text as a note and clears it.
- Sidebar: Inbox, Scratchpad, Tasks, Notes, Library (no Today screen on the Mac: the day plan is the Today card at the top of the Inbox, and tasks get a date and time in their detail); group Library (Links, Images, Videos). No Agents or Quadrants section: Tasks shows the quadrants.
- Inbox groups: To do, Saved. Done tasks leave To do and the Tasks quadrants for one Completed section (collapsed, with Clear).
- The Library holds links, images and videos only. A `text` item (an MCP or shared text capture) keeps its stored kind but reads as a note: it lists in Notes and opens as one. Move to Notes turns it into a `note`; nothing moves to the Library.
- Tags: `#word` in a typed capture becomes a tag (`meta.tags`); items' tags edit in their detail.
- Deletes are soft, so every delete and Clear can be undone from its toast (⌘Z on the Mac).
- The day plan holds task blocks and title-only blocks, 15 minutes to 2 hours long; the week strip pages by week.
- Undecided: offline behaviour on the clients, editor details beyond TextKit 2.

## Brand Commitments

- Name: Nook.
- Look pinned by the owner: Moonframe Daybook's design language (dark chrome, floating white panels, ⌘K search/capture bar, a summary sentence with pill chips, quadrant-coloured ring checkboxes, tag chips, date strip), with Nook's own structure. "MCP on" status in the title bar. Right-hand Today panel only in the Inbox view. iPhone: native tab bar Inbox/Tasks/Notes/Library/Scratchpad (no Today tab: the day plan is a Today section at the top of the Inbox), a capture bar with a mic and Inbox / Do / Plan / Today / Note pills.

## Evidence on Hand

No real data yet. Demo and seed content is synthetic.

## Product Principles

1. Capture first: any input reaches the inbox in one gesture.
2. One inbox: agents and the owner share it; nothing has a second queue.
3. Free-flowing but structured: everything is an Item and can be linked.
4. Fast and light: native, no waiting on the network to read.
