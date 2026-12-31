---
name: Nook
description: One inbox for your captures, tasks and the day plan.
direction: "01 · Alcove — Quiet Nordic Glass & Cobalt Ink"
colors:
  canvas: { light: "#F5F7FA", dark: "#14181F" }
  surface: { light: "#FFFFFF", dark: "#1C222C" }
  sidebar: { light: "#E9EEF5", dark: "#11151C" }
  inspector: { light: "#F8FAFC", dark: "#171C25" }
  subtle: { light: "#EDF1F7", dark: "#242B37" }
  line: { light: "#DDE3EC", dark: "#FFFFFF @ 8.5%" }
  strong-line: { light: "#CBD4E1", dark: "#FFFFFF @ 14%" }
  ink: { light: "#141923", dark: "#F1F4F8" }
  ink-2: { light: "#4B5566", dark: "#A6B0C0" }
  ink-3: { light: "#798599", dark: "#8A95A8" }
  cobalt: { light: "#1B56D6", dark: "#5E94FF" }
  cobalt-tint: { light: "#1B56D6 @ 10%", dark: "#5E94FF @ 16%" }
  live: { light: "#1D9666", dark: "#35C98E" }
  selection: { light: "#FFFFFF @ 85%", dark: "#FFFFFF @ 9%" }
  do: { light: "#D63C2F", dark: "#FF6659" }
  plan: { light: "#1B56D6", dark: "#5E94FF" }
  delegate: { light: "#B57912", dark: "#E5AA3E" }
  drop: { light: "#7C8799", dark: "#8A95A8" }
  quadrant-tint: "quadrant colour @ 9% light, 17% dark"
typography:
  ui: "SF Pro (system font)"
  mono: "SF Mono (.monospaced design): timestamps, counts, keycaps, eyebrows and note code lines only"
  mac-title: "15pt semibold"
  phone-title: "32pt bold"
  note-title: "26pt bold Mac, 24pt bold iPhone"
  row: "14pt medium title, 12.5pt ink-2 meta"
  eyebrow: "mono 11pt medium, tracked, uppercase"
motion:
  snappy: "spring(response 0.3, damping 1)"
  move: "spring(response 0.4, damping 1)"
  land: "spring(response 0.38, damping 0.8)"
  reduce-motion: "easeInOut 0.15s fade, no travel"
---

# Nook design: Alcove

Quiet Nordic glass with cobalt ink. Chalk (#F5F7FA) and slate (#14181F) grounds, one cobalt accent, system
materials for anything that floats. Light and Dark are both first-class: every token above has both values,
and screens are checked in both.

The source of truth is `apple/Shared/Theme.swift` (tokens, glyphs, shared views) and
`apple/Shared/NoteViews.swift` (mentions, note bodies, backlinks). This file describes what they build.

## Principles

- **Native first.** NavigationSplitView, `.inspector`, unified toolbar, TabView, inset grouped lists, system
  materials. Custom drawing only where the product needs a look the system lacks (glyphs, timeline, matrix).
- **One accent.** Cobalt marks selection, links, mentions, the primary button and "now". Quadrant colours
  appear only on glyphs, tints and time chips.
- **Mono is data.** SF Mono only for timestamps, counts, keycaps, eyebrows and code lines in notes. Everything else is SF Pro.
- **Quiet chrome.** Hairline rules (`line`), no drop shadows on rows, white cards on chalk; in Dark, raised
  surfaces get lighter, never shadowed.

## Colour

Tokens are dynamic colours (`Color(light:dark:)` over NSColor/UIColor providers), so they follow the system
appearance with no view code. `canvas` is the window ground, `surface` the content column and cards,
`sidebar` and `inspector` the side columns, `subtle` fills fields and chips. Text uses `ink`, `ink-2`
(secondary) and `ink-3` (meta, placeholders). `live` is the signed-in and "MCP on" dot.

Quadrants: Do vermilion, Plan cobalt, Delegate amber, Drop slate. Each has a tint at 9% (light) / 17% (dark)
for chips, drop targets and blocks.

## Type

| Use | Style |
| --- | --- |
| Mac toolbar title | 15pt semibold + 13pt ink-3 subtitle |
| iPhone screen title | mono 11pt cobalt eyebrow over 32pt bold |
| Section rule | mono 11pt tracked uppercase + count, hairline to the trailing edge |
| Row | 14pt medium title, 12.5pt ink-2 meta line |
| Time chip | mono 12pt semibold on the quadrant tint |
| Keycap | mono 11pt in a `subtle` rounded rect |
| Note title | 26pt bold (Mac), 24pt bold (iPhone) |

## Glyphs, not rings

`QuadrantGlyph` draws a 17pt mark per quadrant, used for task checks, sidebar rows and the Matrix:

- **Do**: a ring with a diamond dot.
- **Plan**: a ring, half filled.
- **Delegate**: a ring with an arrow pointing out.
- **Drop**: a dashed ring.

Done tasks fill the glyph with a check. During a Matrix drag the glyph morphs to the target quadrant.

## Components

- **TaskCheck / TaskRow**: glyph, title, meta (due, block, backlinks), trailing time chip and tag chip.
- **SavedRow**: kind thumbnail (link, image, whiteboard, video, text), title, `libraryMeta` (host or size,
  never the kind repeated), and a green dot for agent captures.
- **SectionRule**: eyebrow plus count, hairline rule.
- **Timeline**: hour rows in mono, block cards with a quadrant edge, a Do-red now-line with a mono time badge.
  It spans 08:00–18:00, widened to the day's earliest and latest blocks and the current time. Tapping a task's
  block opens the task; tapping a title-only block opens `BlockEditor` (rename, length, delete) in a popover.
  Block cards are `block.<title>` with Open and Clear schedule accessibility actions.
- **DayCell**: week strip day. Today is a filled cobalt pill.
- **WeekNav**: month and year over the week strip, ‹ › to page a week, and a cobalt Today reset when another day
  is selected (`week.prev`, `week.next`, `week.today`).
- **DurationPicker**: a block's length as a menu (15, 30, 45, 60, 90, 120 minutes). Shared so the iPhone task
  detail can use it as the Mac schedule row does.
- **TagChip**: `#tag` on a `subtle` plate. Made from a tag, it is a button (`tagchip.<t>`) that opens that tag's items
  through the `openTag` environment action: the Mac's tag screen, the iPhone's pushed tag list.
- **TagEditor**: `#tag` chips, then an "Add tag" field (`tags.add`). Where the app has `openTag`, the name opens the tag
  (`tagchip.<t>`) and the × removes it (`tag.<t>`); without it the whole chip removes. Typed captures turn `#word` into
  tags and drop them from the title.
- **SyncPill**: a small mono pill for sync trouble or work in flight: Signed out (amber), Sync failed (Do red),
  Offline · N, Syncing N, N pending. Nothing when synced or sync is off.
- **MediaThumb**: an image item's picture, downsampled with ImageIO and cached in memory, drawn over the
  whiteboard placeholder until it loads (rows' `KindThumb`, Mac Library cards).
- **MentionToken**: inline chip for an @mention. Task mentions use the quadrant colour, others cobalt with
  an icon per kind (link, note, day).
- **MentionSuggestions** (`apple/Shared/MentionPicker.swift`): typing `@` and a letter in any body editor (Mac
  notes, item and task detail, the day note; iPhone note edit, task note, the Edit sheet, the Today day note) lists
  up to 8 matching items of any kind under the editor, each a kind glyph on its tint, the title and the kind. Click
  or tap one, or ↑↓ then ↵ or Tab, to replace `@query` with `@[title](nook://item/<id>)`; esc, or a space when
  nothing matches, closes it. Editors show that token as raw markdown while editing. The Share Extension has no item
  store, so its note field has no picker.
- **NoteBody** (parsed by `NoteMarkdown` in NookKit): `#`–`###` headings (`###` and deeper in ink-2), paragraphs,
  `-`/`*` bullets and `1.` numbered lists, `- [ ]` / `- [x]` checklists (tappable; ticking rewrites that body line only),
  all nested by indent (2 spaces a level, 18pt a level on screen), and 4-space-indented or fenced code lines as SF Mono on
  a `subtle` plate. Inline, `[text](url)` links and bare URLs are cobalt and open in the browser (bare ones shortened to
  host and path), and mentions are `MentionToken`s. Raw markdown never shows.
- **InlineImage**: a mention of an image item in any body renders as its picture (150pt tall, width from the image's
  aspect, 90–280pt) instead of a token; tapping it opens the item (`image.<title>`).
- **BacklinkCard**: the note or task that mentions this one, with a snippet. Tapping it opens
  `nook://item/<id>` through `openURL`, routed like an @mention.
- **Toast**: surface-coloured text on an ink capsule, bottom centre (top on iPhone). After a delete or Clear it
  holds an Undo button (`toast.undo`) for 5 seconds that restores what was deleted.

## Mac

- **Window**: a 224pt sidebar beside the screen (an HStack, not a NavigationSplitView) with a unified title bar. The top bar, drawn in the
  title bar's band, holds the title, the screen's own controls (Inbox scope and quadrant readout, Library
  kinds), then the ⌘K field (search and capture) and the Today toggle at the trailing edge.
- **Sidebar**: Inbox, Matrix, Notes, Library, Scratchpad; then Library kinds with mono counts; then Tags (each tag with its count,
  `nav.tag.<t>`), which take the place of folders. The collapsed rail leaves Tags out. Its toggle (⌃⌘S) sits in the title band beside the traffic lights in both states, so it never moves; collapsed, the sidebar is a 56pt icon rail with names and counts in tooltips.
  Footer shows the account host, the `SyncPill` and a "MCP" chip when signed in, or the sign-in prompt.
- **Inbox**: scope bar (All, To do, Saved), quadrant load readout ("3 Do · 1 Plan · 1 Del"), To do and Saved
  sections, then Completed (done tasks, collapsed, Clear). The side panel shows Today (week nav, week strip, "Add a task", timeline, day note) or the selected item's detail,
  with Delete beside its title. Click an empty half hour on the timeline to add a title-only block.
- **Detail panel**: tags edit in place under the chips; a task's schedule row has a date picker and a length
  menu; a link has Edit URL and Refresh preview (rewrites the item without `previewAt`, so the server fetches it
  again).
- **Deleting**: Delete (detail panel, right-click) and Clear act at once, no dialog. The toast's Undo and
  Edit ▸ Undo Delete (⌘Z) restore it.
- **Matrix**: one continuous 2×2 plane with axis labels (urgent → , important ↑) and a crosshair. Drags track
  the pointer 1:1, lift the row (scale 1.02, tilt −1.8°), glow the target quadrant and land with momentum
  (`Motion.project`). Every row also has "Move to" accessibility actions. Click a task for its detail beside the
  plane (Schedule gives it a date and time); each quadrant ends in an "Add a task" field. Rows show when they're
  scheduled. Done tasks leave the quadrants for one Completed section under the plane, shared by all four.
- **Completed**: a section rule with a disclosure chevron and the count, collapsed by default, and a Clear
  button that deletes every done task in it (soft, then a toast with Undo). Un-ticking a
  task sends it back to its list.
- **Notes**: a 284pt list (search field filtering by title and body, then title, mono date, snippet, backlink count) beside the note: eyebrow
  ("EDITED … · N MENTIONS · N BACKLINKS", with Move to Library at its trailing edge), title, body, "Mentioned in" cards.
- **Library**: kind segments over a card grid.
- **Scratchpad**: one page, no list: a TextKit 2 editor (`LiveMarkdownEditor`, styled by `LiveMarkdown` in NookKit) on `surface`,
  820pt wide at most, focused on open. Markdown renders as you type (headings, bold, italic, strike, code, links, lists,
  checklists, quotes, fences) and its syntax shows, in ink-3, only on the lines the caret is on; clicking a `[ ]` ticks it.
  It saves 0.6s after typing stops, on leaving and on quit, with no Save button. The top bar reads "Edited …" and has
  Move to Notes (`scratchpad.move`), which files the text as a note (first line the title) and clears the pad.
- **Tag screen**: `#tag` as the title, then every item carrying it, newest edit first: tasks as task rows, the rest as saved
  rows (notes with their snippet). A row opens its detail beside the list; a note shows as on the Notes screen. Opened
  from the sidebar's Tags or any tag chip. Notes show their tags under the title (a `TagEditor`).
- **⌘K palette**: frosted panel, search plus capture. Typed text offers Inbox, Do, Plan, Today and Note rows (Note files it in Notes); ↑↓ and ↵
  pick one, ⌘↵ is Do. Capturing keeps the current screen. Opening a match (or clicking an @mention) shows a note on
  the Notes screen and anything else in the current screen's detail (the Inbox's side panel from Notes).
- **Editing**: clicking a row opens its detail, never the browser. Titles edit in place; a note, text or day note
  turns into an editor on click and saves when focus leaves. Every item row and card has a right-click menu: Open,
  Open in Browser and Copy Link (links), Copy Text, Mark as Done, Move to and Schedule (tasks), Move to Notes
  (text) or Move to Library (notes), Move out of Inbox, Delete; native menus, each item with an SF Symbol.
- **⌘⇧Space capture HUD**: a 680pt frosted (`.hudWindow`) panel from anywhere. Destination pill on the
  trailing edge, chips for ↵ Inbox, ⌘1 Do, ⌘2 Plan, ⌘T Today, ⌘N Note (Today adds a 30-minute block at the next free
  half hour; Note files a note in Notes, first line as its title). A clipboard URL or image is offered ("Clipboard URL
  ready"); ↵ on the empty field saves it to the chosen destination. Dropping images, videos or links on the HUD
  saves them there too, the typed text naming the task or note.
- **Drops and paste**: images, videos and web links dropped on the window (a dashed cobalt outline while hovering) or
  pasted (⌘V) on a focused list land in the Inbox through the Share Extension's capture path; other files are refused
  with a toast.
- **Row keys**: in the Inbox, Matrix, Notes and Library lists ↑↓ move the highlight (an open detail follows), Space
  ticks a task, ⌫ deletes as the row menu does, ↵ opens the detail. Keys typed in a field stay in the field.
- **Menus**: Go (⌘1–5: Inbox, Matrix, Notes, Library, Scratchpad) and Item (Mark as Done ⌘D, Move to, Schedule, Move to Notes,
  Move to Library, Delete), acting on the open detail, else the highlighted row, else the open note. Delete has no
  shortcut there: ⌘⌫ belongs to text fields.
- **Menu bar item**: a tray icon opening a 340pt window: capture field with the Inbox / Do / Plan / Today / Note pills,
  today's blocks (mono times), then a sync status line with Scratchpad and Open Nook.

## iPhone

- **TabView**: Inbox (badge: open Do count), Matrix, Notes, Library, Scratchpad. No Today tab, as on the Mac.
- **Inbox**: header with the `SyncPill`, Search and Settings, segmented All / To do / Saved, a Today section, inset grouped
  sections, and a capture bar in the bottom safe area that expands to the Inbox / Do / Plan / Today / Note pills, mic and
  send. The mic dictates into the field (`SFSpeechRecognizer`, on-device when the phone supports it); while it listens
  it turns into a Do-red stop button. Done tasks sit in a Completed section under To do, as on the Mac (collapsed,
  Clear then a toast with Undo).
- **Search**: the Inbox's magnifier opens a sheet that searches every kind; a result pushes it as a mention does.
- **Navigation**: one path per tab. A task row (Inbox, Matrix, Completed), a timeline block, an @mention chip, a
  backlink card and a search result all push the item on the tab on screen: a task its detail, a note its note
  screen, anything else its item screen.
- **Task detail**: the check beside a title edited in place, the note under it (both save when focus leaves), the
  quadrant as four glyph buttons, Scheduled (a date and time picker with clear, or Schedule for the next free half
  hour), "Mentioned in" cards, and Copy Text, Move out of Inbox and Delete (with Undo) in the ⋯ menu.
- **Today section** (All and To do scopes): a "TODAY · N blocks left" rule over one row naming the next block. Tap
  it to open the week nav and strip, the day's timeline trimmed to the hours in use, and the day note; the open state is
  remembered. Closed by default so To do stays on screen. Open, it ends in an "Add a task" row (a Do task blocked on
  the next free half hour, Plan from 09:00 on a later day), and the day note has Edit (or a tap on an empty one) to
  write it in place, Done to save.
- **Matrix**: a 2×2 switcher of quadrant cards (count, job) over the selected quadrant's list. Rows swipe,
  or use the row menu's Move to. The list ends in an "Add a task" row for that quadrant. Done tasks leave the lists for
  one Completed section below, for all quadrants.
- **Row menu**: long-press any row for a hand-drawn card (not the system menu) matching the Mac right-click
  menu: copy, done, Move to and Schedule (drill-in pages; Schedule's "Pick date & time…" opens the task detail),
  Move to Notes / Move to Library, Move out of Inbox, Delete (at once, with Undo in the toast). It drops below the row,
  trailing-aligned, over a dimmed backdrop that closes it.
- **Tags**: a # button in the Notes and Library headers (`notes.tags`, `library.tags`) pushes the list of tags with counts
  (`tags.<t>`); a tag pushes its items (`tagged.<title>`), tasks with their check. A tag chip (task detail, note screen,
  item detail) pushes the same list on the tab on screen.
- **Notes**: New Note in the header (opens the blank note in editing), search, recently edited list, note screen with
  body and "Mentioned in" backlinks; Edit turns the title and markdown body into fields, Done saves; Move to
  Library and Delete in its ⋯ menu.
- **Scratchpad**: the header ("SAVES AS YOU TYPE" over Scratchpad, Move to Notes as a round button) over the same live
  editor as the Mac on a `surface` card; the keyboard comes up when the tab opens.
- **Shortcuts**: "Capture to Nook" (text, destination) runs in the app's process without opening it and captures
  through the same model as the capture bar; Siri phrases come from an `AppShortcutsProvider`. No extension.
- **Library**: kind segments over rows. Library rows and Saved rows push an item screen: a link shows its
  site, Open (Safari view) and Share; an image fills the width and opens a full-screen pinch-zoom viewer; a
  video plays in AVKit; text shows in full, selectable. Each has the note, editable tags, "Mentioned in" (tap a card
  to open it), Move out of Inbox, and Edit (title, note, tags), Edit URL and Refresh Preview (links), Move to Notes
  (text) and Delete (with Undo) in the ⋯ menu.
- **Share Extension**: the capture bar as a compose card: title (prefilled with the page title or text), note,
  the same Inbox / Do / Plan / Today / Note pills (`DestinationPills`), then what is attached. Inbox saves each
  attachment; Do, Plan and Today make one task that @mentions each attachment, kept in the Library. Note makes one
  note filed in Notes: shared text becomes its body, links and media are kept in the Library and @mentioned
  ("Added to Notes").

## Motion

Springs only, so every animation can be interrupted and redirected:

- `snappy` (0.3s, no bounce) for state changes.
- `move` (0.4s, no bounce) when something changes place.
- `land` (0.38s, slight bounce) after a drag or flick that carried momentum.

Drags follow the finger 1:1, and the release projects momentum with Apple's deceleration rate (0.998).
With Reduce Motion, `Motion.pick` swaps every spring for a 0.15s cross-fade and nothing travels.
Capture, quadrant switches and moves give haptic feedback (`sensoryFeedback`); on Mac, hovering a drop target snaps with an alignment tick.

## Icon and launch

`apple/Design/AppIcon.svg`: a cobalt glass tile, a mineral-white niche, a cobalt shelf and a vermilion
diamond (the Do mark). `apple/Design/render.sh` renders the asset catalogs, the launch mark and
`AppIcon-256.png` (the OAuth logo). The iOS launch screen is the mark on `canvas`.

## Accessibility

- Identifiers are part of the test contract (`task.<title>`, `scope.<s>`, `quadrant.<q>`, `note.title`, `notes.new`,
  `notes.search`, `detail.schedule.clear`, `day.<yyyy-MM-dd>`, `menubar.*`, …); keep them stable. iPhone adds
  `open.<title>` (a task row's tap target), `taskDetail`, `detail.quadrant.<q>`, `detail.schedule[.date|.clear]`,
  `detail.share`, `matrix.swipe.<q>`, `matrix.add`, `today.add`, `today.note.edit`, `block.<title>`,
  `backlink.<title>`, `mention.suggestions`, `mention.<title>`, `note.edit[.title|.body]`, `note.done`, `search.open`, `search.field`, `search.<title>`,
  `capture.mic`.
- Quadrants differ by glyph shape as well as colour; task checks read "Done: <title>".
- Text contrast is checked in Light and Dark.
