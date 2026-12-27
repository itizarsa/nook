<p align="center"><img src="docs/screenshots/icon.png" width="128" alt="Nook icon"></p>

# Nook

One inbox for captures, Eisenhower tasks and the day plan, that your coding agents can capture into over MCP.

![Mac Inbox](docs/screenshots/mac-inbox.png)

| Matrix | ⌘⇧Space capture | Dark |
| --- | --- | --- |
| ![Mac Matrix](docs/screenshots/mac-matrix.png) | ![Mac capture HUD](docs/screenshots/mac-capture.png) | ![Mac Inbox in Dark](docs/screenshots/mac-inbox-dark.png) |

| Inbox | Today | Notes |
| --- | --- | --- |
| ![iPhone Inbox](docs/screenshots/ios-inbox.png) | ![iPhone Today](docs/screenshots/ios-today.png) | ![iPhone Notes](docs/screenshots/ios-notes.png) |

## Install

The apps need a server of their own. See [Set up your server](#set-up-your-server).

**Mac** (macOS 15+):

```sh
brew trust --cask itizarsa/tap/nook && brew install --cask itizarsa/tap/nook
```

After `brew upgrade --cask nook`, a running Nook quits and reopens as the new version. Upgrades don't ask for
your login keychain password: the Mac app keeps its sign-in under `app.nook.sync.v2` through `/usr/bin/security`.
The update that moved it there starts signed out once, so sign in again after it. The old `app.nook.sync` items
are no longer used; delete them in Keychain Access if you like.

**iPhone** (iOS 18+), sideloaded with [SideStore](https://sidestore.io) and a free Apple ID:

1. Install [iloader](https://iloader.app) on the Mac (`brew install --cask iloader`).
2. Connect the iPhone by cable, trust the Mac, sign in to iloader with your Apple ID and install SideStore.
3. On the iPhone, turn on Settings › Privacy & Security › Developer Mode and restart, then install
   LocalDevVPN from the App Store.
4. Open SideStore and sign in with the same Apple ID.
5. In SideStore, open Sources, tap +, and add
   `https://github.com/itizarsa/nook/releases/latest/download/source.json`. Then install Nook from it.

After setup SideStore needs no Mac: turn on LocalDevVPN and tap My Apps › Refresh All within 7 days. New
releases appear under My Apps › Updates. Without the source, download `Nook.ipa` from the
[latest release](https://github.com/itizarsa/nook/releases/latest) and tap My Apps › + to pick it.

To save from other apps, tap Share and pick Nook: links, text, photos and videos go to the Inbox, with an
optional note. Nook takes them in the next time it opens. Nook uses 2 of the 3 app slots a free Apple ID
allows (the app and its Share Extension), so SideStore itself fills the third.

## Set up your server

Nook is single-user. Every install talks to a server its owner deploys on their own Cloudflare account, and
the apps sign in to it with that owner's Google account. The builds above point at mine
(`nook.arshath.me`) by default, and only my account gets past its sign-in. To use Nook, deploy your
own server:

1. You need:
   - A Cloudflare account with a domain on it.
   - Zero Trust set up with Google as a login method.
   - [Bun](https://bun.sh).
2. In Zero Trust:
   - Copy the Google login method's ID from Settings › Authentication.
   - Create a reusable Access policy (Access › Policies) that allows your Google email, and copy its ID.
3. In `backend/alchemy.run.ts`, set:
   - `DOMAIN`: the hostname to serve on, e.g. `nook.example.com`.
   - `TEAM_DOMAIN`: `https://<team>.cloudflareaccess.com`.
   - `OWNER_EMAIL`: your Google email.
   - `GOOGLE_IDP`: the login method ID from step 2.
   - `ALLOW_OWNER_POLICY`: the policy ID from step 2.
4. Deploy. This creates the Worker, D1, R2, the Access app and its service token:

   ```sh
   cd backend && bun install
   bun alchemy profile edit --add Cloudflare   # browser login, once
   bun alchemy deploy --stage prod
   ```

5. In each app, open Settings, set Server URL to `https://<DOMAIN>`, then choose Sign in with Google. Sign-in goes through your Access app, so only `OWNER_EMAIL` gets in.

If you build the apps yourself, you can change the default server instead. It is `defaultServer` in
`apple/NookKit/Sources/NookKit/SyncSettings.swift`.

## Connect an agent

```sh
claude mcp add --scope user --transport http nook https://<DOMAIN>/mcp
```

Then in Claude Code run `/mcp`, pick nook › Authenticate and sign in with Google.
Tools: `capture` (note, task, link or text into the Inbox), `search`, `get_item`, `list_inbox`.

## Develop

Backend (Bun, local Cloudflare emulation):

```sh
cd backend && bun install
bun run dev    # Worker on http://localhost:1337
bun run test
```

Apple apps (Xcode 16+):

```sh
brew install xcodegen
cd apple && xcodegen
open Nook.xcodeproj
cd NookKit && swift test
```

The iOS e2e suite lives in `apple/e2e` (`npm ci && npx e2e run --target ios` against a booted simulator
with the app installed). Releases: push a `v*` tag; `release.yml` publishes the Mac zip and `Nook.ipa`.

## Architecture

- `backend/`: an Effect (TypeScript) Cloudflare Worker with D1 for items and R2 for media, deployed with Alchemy.
- Cloudflare Access guards everything; its managed OAuth signs in both the apps and MCP clients through Google.
- The Worker serves a REST API for the apps (contract in `docs/api.md`) and a remote MCP server at `/mcp`.
- `apple/NookKit`: a Swift package with the models, a GRDB (SQLite) cache, sync and the API client, shared by
  both apps. The apps read and write locally first and sync in the background.
- `apple/Mac` and `apple/iOS`: SwiftUI apps for macOS 15+ and iOS 18+, and `apple/Share` the iPhone Share
  Extension, generated by XcodeGen from
  `apple/project.yml`. Design in [DESIGN.md](DESIGN.md), product in [PRODUCT.md](PRODUCT.md).

## License

Copyright © 2026 Arshath. All rights reserved.
