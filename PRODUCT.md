# Product

<!-- impeccable:product-schema 1 -->

## Platform

ios

Native Apple app: macOS 15+ (primary, SwiftUI + AppKit) and iOS 18+ (SwiftUI + UIKit), sharing one Swift package. HTML prototypes are review artifacts only.

## Stack

- Clients: SwiftUI for Mac and iPhone. The iPhone app is sideloaded through SideStore with a free Apple ID (no paid Developer Program), so: no CloudKit, no APNs; widget + Share Extension + app fit the 3-app limit.
- Backend: Effect (TypeScript) on a Cloudflare Worker, D1 for data, R2 for full media copies, deployed with Alchemy. Durable Objects only if needed.
- Agent access: remote MCP server on the Worker. Agent questions wait via D1 + a long-poll `wait_for_answer` tool.
- No push alerts: agent questions show when the app is open; the waiting card and tab badge surface them.
- Swift builds and simulators need the Mac; the backend and prototypes build on the Linux devbox.

## Users

One person (the owner), using it daily on a Mac at a desk and an iPhone on the move. Jobs: capture anything fast into one inbox, sort tasks by urgency and importance, plan the day in time blocks, and answer questions from their coding agents without switching tools.

## Product Purpose

A fast, light personal home for notes, saved media, tasks and the day plan, which also acts as the single place agents ask the owner things. Success: capture takes seconds from anywhere, nothing gets lost, and an agent waiting on a decision gets an answer with one tap. It replaces Bodo for personal agent Q&A.

## Positioning

The agent's question and the owner's own captures land in the SAME inbox and get answered with one tap; answers flow back to the waiting agent. Notes, tasks, links, media and the day plan are one Item model linked by @mentions.

## Operating Context

- Mac: global ⌘⇧Space capture panel, menu bar, ⌘K "Search, or capture anything".
- iPhone: Share Extension (images, videos, links, text kept as full copies), widget, Shortcuts.
- Agents (local and on a remote EC2 devbox) connect over MCP and wait for answers.

## Capabilities and Constraints

- Item kinds: note, task, link, image, video, text, question. Fields: title, body, meta JSON. Link table for mentions and backlinks. A Day is a note for a date with time blocks pointing at items.
- Tasks live in four Eisenhower quadrants: Do, Plan, Delegate, Drop.
- Agent question: question text, choices, one recommended choice, optional free-text reply.
- Sidebar: Inbox, Today, Matrix, Notes, Library; groups Quadrants (counts), Library (Links, Images, Videos, Text). No separate Agents section: agents appear only through their questions in the Inbox.
- Inbox groups: Needs you, To do, Saved, Answered.
- Undecided: offline behaviour on the clients, editor details beyond TextKit 2.

## Brand Commitments

- Name: Nook.
- Look pinned by the owner: Moonframe Daybook's design language (dark chrome, floating white panels, ⌘K search/capture bar, a summary sentence with pill chips, quadrant-coloured ring checkboxes, tag chips, date strip), with Nook's own structure. "MCP on" status in the title bar. Right-hand Today panel only in the Inbox view. iPhone: native tab bar Inbox/Today/Matrix/Library, a waiting agent question as a dark card above the capture bar with a mic.

## Evidence on Hand

No real data yet. Prototype content is synthetic; an earlier variant-D HTML prototype exists only on the owner's Mac (~/repos/personal/prototypes/kept-ui/index.html).

## Product Principles

1. Capture first: any input reaches the inbox in one gesture.
2. One inbox: agents and the owner share it; nothing has a second queue.
3. One tap to answer: the recommended choice is always one click away.
4. Free-flowing but structured: everything is an Item and can be linked.
5. Fast and light: native, no waiting on the network to read.
