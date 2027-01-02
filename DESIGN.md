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
  ink-3: { light: "#667287", dark: "#8A95A8" }
  cobalt: { light: "#1B56D6", dark: "#5E94FF" }
  cobalt-tint: { light: "#1B56D6 @ 10%", dark: "#5E94FF @ 16%" }
  cobalt-fill: { light: "#1B56D6", dark: "#2F68DE" }
  do-fill: "#D63C2F"
  chip: { light: "#EDF1F7", dark: "#2B3341" }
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
  materials. Custom drawing only where the product needs a look the system lacks (glyphs, timeline, quadrants).
- **One accent.** Cobalt marks selection, links, mentions, the primary button and "now". Quadrant colours
  appear only on glyphs, tints and time chips.
- **Mono is data.** SF Mono only for timestamps, counts, keycaps, eyebrows and code lines in notes. Everything else is SF Pro.
- **Quiet chrome.** Hairline rules (`line`), no drop shadows on rows, white cards on chalk; in Dark, raised
  surfaces get lighter, never shadowed.

## Colour

Tokens are dynamic colours (`Color(light:dark:)` over NSColor/UIColor providers), so they follow the system
appearance with no view code. `canvas` is the window ground, `surface` the content column and cards,
`sidebar` and `inspector` the side columns, `subtle` fills fields and chips. Text uses `ink`, `ink-2`
(secondary) and `ink-3` (meta, placeholders). `chip` is the plate under tags and set values; it still shows on a
raised sheet, and its text is `ink-2` or `ink`. White text and marks sit on `cobalt-fill` or `do-fill`, never on
`cobalt` or Do itself, which are too light for white in Dark. `live` is the signed-in and "MCP on" dot.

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

`QuadrantGlyph` draws a 17pt mark per quadrant, used for task checks, sidebar rows and the Tasks screen:

- **Do**: a ring with a diamond dot.
- **Plan**: a ring, half filled.
- **Delegate**: a ring with an arrow pointing out.
- **Drop**: a dashed ring.

Done tasks fill the glyph with a check. During a drag on Tasks the glyph morphs to the target quadrant.

## Components

- **TaskCheck / TaskRow**: glyph, title, meta (checklist progress, note, block, backlinks), trailing time chip and tag chip.
- **SavedRow**: thumbnail (the picture, else a post author's initials, else a globe), title, `SourceLine`, then up to
  two tags and the saved date in mono. The iPhone's `PhoneSavedRow` is the same without tags.
- **SourceLine**: where an item came from, then its note. One rule (`RowMeta`) for rows on both apps and Library cards:
  favicon and host for a page (never the site's own name for itself), X's mark and the author for a post, kind symbol
  and kind for the rest. The note follows a pencil in `ink-2`, so it can't pass for a site. While a link waits for its
  details the title is its short address and the line says "Fetching details". Agent captures keep their green dot.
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
- **TagChip**: `#tag` on a `chip` plate. Made from a tag, it is a button (`tagchip.<t>`) that opens that tag's items
  through the `openTag` environment action: the Mac's tag screen, the iPhone's pushed tag list.
- **TagEditor**: `#tag` chips, suggested tags as cobalt `+ #tag` chips, then an "Add tag" field (`tags.add`). Where the
  app has `openTag`, the name opens the tag (`tagchip.<t>`) and the × removes it (`tag.<t>`); without it the whole chip
  removes. Typed captures turn `#word` into tags and drop them from the title.
- **SourceCard**: what a link holds (`detail.preview`). An article shows its picture (200pt) and summary; an X post its
  author and whole text, (`meta.text`), with "Start of a longer post" when the server could get no more than that. Its text can be selected, so it isn't a button. A
  link with no preview has no card.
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
  title bar's band, holds the title, the screen's own controls (Inbox scope, Library kinds, Notes Recent / By tag), then
  the screen's trailing control (Inbox quadrant readout, New note, Move to Notes) and "Search ⌘K". On a full page it
  holds a back button (⌘[) naming the list, and when the item was edited.
- **Sidebar**: Inbox, Scratchpad, Tasks, Notes, Library; then LIBRARY (its total count) with Links, Images and Videos and
  their mono counts; then TAGS (how many) with each tag and its count (`nav.tag.<t>`), which take the place of folders.
  The top part stays put and the tag list scrolls on its own. The collapsed rail leaves Tags out. The toggle (⌃⌘S) is
  the toolbar's one item beside the traffic lights, a 28pt button with a real hit area; collapsed, the sidebar is a 56pt
  icon rail with names and counts in tooltips. Footer shows the account host, the `SyncPill` and a "MCP" chip when signed
  in, or the sign-in prompt.
- **Inbox**: a centred column (920pt at most). The Today card first: "Today", the date in mono, and the day's blocks as
  chips (start time tinted by quadrant, past blocks faded, the one under way outlined); "Plan the day" opens it into the
  week nav and strip, "Add a task", the day note and the timeline (click an empty half hour to add a title-only block).
  Then To do and Saved sections as rows, then Completed (done tasks, collapsed, Clear). Saved's rule ends in "Move all
  out" (`saved.moveAll`), which files every saved item out at once with one Undo. Scope (All, To do, Saved) sits
  in the top bar and the quadrant readout at its trailing edge.
- **Multi-select** (Inbox): ⌘-click toggles a row, ⇧-click adds the range from the last ⌘-clicked one, esc clears; a
  plain click still opens the peek. With 2+ rows picked the capture pill gives way to a selection bar (`selection-bar`:
  count, Move out of Inbox, Delete, Clear in the peek bar's buttons), and right-clicking a picked row shows a menu for
  the whole selection. ⌫ deletes the selection. Each bulk action is one toast Undo and one ⌘Z.
- **Capture pill and card**: at rest a 38pt pill, "Capture ⌘N", bottom centre, on the Inbox only; rows scroll under it
  and the list ends in 60pt of space. A click or ⌘N opens the capture card (`CaptureField`, 640pt, raised, cobalt
  border) over whatever is open, and never navigates. It grows from the pill on the `land` spring and fades under Reduce
  Motion. It holds up to eight lines at 17pt (⌥↵ or ⇧↵ adds one): the first is the title, the rest the note. Below are the
  chips Inbox ⌘0, Do ⌘1, Plan ⌘2, Today ⌘T and Note ⌘N, attach (images and videos, saved like a drop), and a cobalt
  button naming what ↵ does ("Capture", "Add task", "Create note"). ↵ saves to the highlighted chip. `#tag` words become
  tags, a URL a link, `!do` a task in Do. Today adds a 30-minute block at the next free half hour. With an empty field,
  ↵ saves the clipboard's link or image, and the placeholder says so. esc or a click outside closes the card and keeps
  the text as a draft until you quit.
- **Page defaults**: the chip the card starts at. Tasks: Do. Notes: Note. A tag: Inbox, with that tag as a removable
  chip. Inbox, Library and Scratchpad: Inbox. ⌘K creates the same way, except on the Scratchpad, where it creates a note.
- **Peek sheet**: clicking an item on the Inbox, Tasks, Library or a tag screen opens it in a 720pt sheet over the
  dimmed list (images and videos 1040pt). Its bar holds only what every item has, in fixed places: ↑/↓ with "n of N" and
  the screen on the left; Move out (Inbox only), Delete and ⋯ on the right, then expand (⌘↵) to a full page and close
  (esc or a click on the dim). ⋯ holds Edit URL, Refresh preview (rewrites the item without `previewAt`, so the server
  fetches it again), Copy text and Move to Notes. Move out (`E`) and Delete (`⌫`) open the next item, so a pass through
  the Inbox needs no mouse. There is no side panel.
- **Detail** (identity, then fields, then content, for every kind, in the peek and on a page; new kinds follow it):
  title; a link's source row (favicon, address in cobalt, copy, "Open in browser" ⌘O); Tags and Note with labels in a
  52pt column; then the `SourceCard`. On the Inbox the Tags row offers up to three of the owner's tags when the
  on-device model suggests them; it never applies one itself.
- **Image and video detail**: the picture on `canvas` at the left, a 320pt details column at the right, which stays put
  however tall the picture is. A picture over 1.6 times as tall as it is wide fits the width and scrolls; any other fits
  whole. Click, Space or "View full size" opens Quick Look. Under 900pt the details go above and the picture takes at
  most 60% of the height.
- **Task detail**: check, title, and the note rendered as any note, with working checkboxes; a line that only mentions an
  item shows as its card. Under it a strip on `inspector` (`TaskStrip`): what's set is a filled chip showing its value,
  what isn't is a quiet word. The quadrant chip (glyph, name, in its colour) drops a menu of the four with a check on the
  current one and ⌘1–4, which also work while a task is open (Item ▸ Move to; Go's ⌘1–4 step aside until it closes).
  Schedule drops Today at the next free slot, Tomorrow, Monday (each with the time it will use), a date and time picker,
  and Length. Then tags, and Checklist, which adds `- [ ]` to the note; return starts the next item. Progress ("2 of 3
  done") shows at the strip's end and on task rows. No deadlines, repeats or priorities: quadrant plus time covers them.
- **Deleting**: Delete (detail, right-click) and Clear act at once, no dialog. The toast's Undo and
  Edit ▸ Undo Delete (⌘Z) restore it.
- **Tasks** (`matrix` in code and identifiers): one continuous 2×2 plane with axis labels (urgent → , important ↑) and a crosshair. The four quadrants
  split the height evenly and scroll inside; their headings share one fixed height so they line up. Drags track the
  pointer 1:1, lift the row (scale 1.02, tilt −1.8°), glow the target quadrant and land with momentum
  (`Motion.project`). Every row also has "Move to" accessibility actions. Click a task for its peek (Schedule gives it
  a date and time); each quadrant ends in an "Add a task" field. Rows show when they're scheduled. Done tasks leave the
  quadrants for one Completed section under the plane, shared by all four.
- **Completed**: a section rule with a disclosure chevron and the count, collapsed by default, and a Clear
  button that deletes every done task in it (soft, then a toast with Undo). Un-ticking a
  task sends it back to its list.
- **Notes**: a grid of 168pt cards (title, four lines of text, up to two tags, backlink count, mono date), grouped Recent
  (this week, earlier this month, then by month) or By tag. A card opens the note as a full page, 860pt wide at most:
  title, tags, body, "Mentioned in" cards. "New note" in the top bar opens a blank one there. Text items list here too.
- **Library**: kind segments (All, Links, Images, Videos) over a card grid. A card's top (140pt) is the picture, else up
  to six lines of the post or article, else a globe; its caption is always the title (two lines) and the `SourceLine`.
  Lists for the Inbox and tags, a grid for the Library, and no switcher: the Inbox is for deciding, the Library for
  recognising.
- **Scratchpad**: one page, no list: a TextKit 2 editor (`LiveMarkdownEditor`, styled by `LiveMarkdown` in NookKit) on `surface`,
  820pt wide at most, focused on open. Markdown renders as you type (headings, bold, italic, strike, code, links, lists,
  checklists, quotes, fences) and its syntax shows, in ink-3, only on the lines the caret is on; clicking a `[ ]` ticks it.
  It saves 0.6s after typing stops, on leaving and on quit, with no Save button. The top bar reads "Edited …" and has
  Move to Notes (`scratchpad.move`), which files the text as a note and clears the pad; the on-device model titles it,
  else its first line does.
- **Tag screen**: `#tag` as the title, then every item carrying it, newest edit first: tasks as task rows, the rest as saved
  rows (notes with their snippet). A row opens its peek. Opened from the sidebar's Tags or any tag chip.
- **⌘K palette**: frosted panel that finds or creates. Typed text lists title matches first (screens, commands, tags,
  items), then Create: the page's own ("Add task “…”" on Tasks, "Capture “…”" on the Inbox, Library and tags) and
  "Create note “…”". Items with the words only in their text (a note, or what a saved post says) come last, under "In the text of". ↵ runs the chosen row,
  ⌘↵ always runs the page's create, and the footer names both. A note opens as a page on Notes, anything else in a
  peek. Group headings are sentence case. Commands: "Move saved out of Inbox" and "Sync now".
- **On-device naming**: Foundation Models (`AutoTitle`) gives untitled notes a 2–6 word title and suggests tags from the
  owner's existing ones, reading only the first 2000 characters with greedy sampling and treating the note as content,
  never instructions. Where the model isn't available it does nothing.
- **Editing**: clicking a row opens its peek, never the browser. Titles edit in place; a note, text or day note
  turns into an editor on click and saves when focus leaves. Every item row and card has a right-click menu: Open,
  Open in Browser and Copy Link (links), Copy Text, Mark as Done, Move to and Schedule (tasks), Move to Notes
  (text), Move out of Inbox, Delete. Not the system menu: a raised card (line border, 9pt radius, shadow) at the
  click point, SF Symbol per action, shortcut hints right-aligned, Delete in red after a rule; ↑↓ ↵ and esc work, and
  VoiceOver reaches the same actions.
- **Capture panel** (⌘⇧Space over any app, and File ▸ Quick Capture Panel): the same capture card in a clear floating
  panel, which opens without bringing the window forward. Over another app it starts at Inbox, since you can't see which
  page Nook is on; while Nook is the active app it follows the page. Dropping images, videos or links on the card saves
  them to the highlighted chip, the typed text naming the task or note.
- **Drops and paste**: images, videos and web links dropped on the window (a dashed cobalt outline while hovering) or
  pasted (⌘V) on a focused list land in the Inbox through the Share Extension's capture path; other files are refused
  with a toast.
- **Row keys**: in the Inbox, Tasks, Notes and Library lists ↑↓ move the highlight (an open peek follows), Space
  ticks a task, ⌫ deletes as the row menu does, ↵ opens it. Keys typed in a field stay in the field.
- **Menus**: File (Capture ⌘N, Search… ⌘K), Go (⌘1–5: Inbox, Scratchpad, Tasks, Notes, Library; Back ⌘[) and Item
  (Mark as Done ⌘D, Move to, Schedule, Delete), acting on the open page, else the peek, else the highlighted row. Delete
  has no shortcut there: ⌘⌫ belongs to text fields. No menu bar item.

## iPhone

- **TabView**: Inbox (badge: open Do count), Scratchpad, Tasks, Notes, Library. No Today tab, as on the Mac.
- **Inbox**: header with the `SyncPill`, Search and Settings, segmented All / To do / Saved, a Today section, inset grouped
  sections, and a capture bar in the bottom safe area that expands to the Inbox / Do / Plan / Today / Note pills, mic and
  send. The mic dictates into the field (`SFSpeechRecognizer`, on-device when the phone supports it); while it listens
  it turns into a Do-red stop button. Done tasks sit in a Completed section under To do, as on the Mac (collapsed,
  Clear then a toast with Undo). Saved's header has "Move all out" (one Undo). The header's Select button (`select`)
  turns the list into edit mode with checkmarks (Today and Completed step aside, the tab bar hides) and the capture bar
  into a bar with the count, Move out and Delete (`select.moveOut`, `select.delete`); Done (`select.done`) leaves it.
- **Search**: the Inbox's magnifier opens a sheet that searches every kind; a result pushes it as a mention does.
- **Navigation**: one path per tab. A task row (Inbox, Tasks, Completed), a timeline block, an @mention chip, a
  backlink card and a search result all push the item on the tab on screen: a task its detail, a note its note
  screen, anything else its item screen.
- **Task detail**: the check beside a title edited in place, then the note, rendered with working checkboxes until a tap
  edits it. Right under the note, in the page rather than pinned to the foot, come the Mac strip's chips, wrapping:
  quadrant menu, schedule (the same slots, or a sheet with a date, time and length), tags, Checklist or its progress.
  "Mentioned in" cards follow. Copy Text, Move out of Inbox and
  Delete (with Undo) are in the ⋯ menu.
- **Today section** (All and To do scopes): a "TODAY · N blocks left" rule over one row naming the next block. Tap
  it to open the week nav and strip, the day's timeline trimmed to the hours in use, and the day note; the open state is
  remembered. Closed by default so To do stays on screen. Open, it ends in an "Add a task" row (a Do task blocked on
  the next free half hour, Plan from 09:00 on a later day), and the day note has Edit (or a tap on an empty one) to
  write it in place, Done to save.
- **Tasks**: a 2×2 switcher of quadrant cards (count, job) over the selected quadrant's list. Rows swipe,
  or use the row menu's Move to. The list ends in an "Add a task" row for that quadrant. Done tasks leave the lists for
  one Completed section below, for all quadrants.
- **Row menu**: long-press any row for a hand-drawn card (not the system menu) matching the Mac right-click
  menu: copy, done, Move to and Schedule (drill-in pages; Schedule's "Pick date & time…" opens the task detail),
  Move to Notes (text), Move out of Inbox, Delete (at once, with Undo in the toast). It drops below the row,
  trailing-aligned, over a dimmed backdrop that closes it.
- **Tags**: a # button in the Notes and Library headers (`notes.tags`, `library.tags`) pushes the list of tags with counts
  (`tags.<t>`); a tag pushes its items (`tagged.<title>`), tasks with their check. A tag chip (task detail, note screen,
  item detail) pushes the same list on the tab on screen.
- **Notes**: New Note in the header (opens the blank note in editing), search, recently edited list, note screen with
  body and "Mentioned in" backlinks; Edit turns the title and markdown body into fields, Done saves; Delete in
  its ⋯ menu. Text items list here too.
- **Scratchpad**: the header ("SAVES AS YOU TYPE" over Scratchpad, Move to Notes as a round button) over the same live
  editor as the Mac on a `surface` card; the keyboard comes up when the tab opens.
- **Shortcuts**: "Capture to Nook" (text, destination) runs in the app's process without opening it and captures
  through the same model as the capture bar; Siri phrases come from an `AppShortcutsProvider`. No extension.
- **Library**: kind segments over rows. Library rows and Saved rows push an item screen: title,
  source, tags, note, then content, as on the Mac. A link shows its address, Open (Safari view), Share and the
  `SourceCard`; an image takes at most 55% of the screen and opens a full-screen pinch-zoom viewer; a video plays in
  AVKit; text shows in full, selectable. Each has "Mentioned in" (tap a card to open it), Move out of Inbox, and Edit (title, note, tags), Edit URL and Refresh Preview (links), Move to Notes
  (text) and Delete (with Undo) in the ⋯ menu.
- **Share Extension**: the capture bar as a compose card: title (prefilled with the page title or text), note,
  tags (`share.tags`: a field over a scrolling row of chips, tags named in the share first, then recently used; typing
  narrows it, return makes a new tag, and `#word` typed in the title works too; for a task or note they go on it, not on
  its attachments),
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
  `peek.*`, `page.*`, `capture-pill`, `capture.input`, `detail.schedule.clear`, `day.<yyyy-MM-dd>`, …); keep them stable. iPhone adds
  `open.<title>` (a task row's tap target), `taskDetail`, `detail.quadrant`, `detail.schedule[.set|.date|.done|.clear]`, `detail.checklist`,
  `detail.share`, `matrix.swipe.<q>`, `matrix.add`, `today.add`, `today.note.edit`, `block.<title>`,
  `backlink.<title>`, `mention.suggestions`, `mention.<title>`, `note.edit[.title|.body]`, `note.done`, `search.open`, `search.field`, `search.<title>`,
  `capture.mic`.
- Quadrants differ by glyph shape as well as colour; task checks read "Done: <title>".
- Small text has at least 4.5:1 contrast in Light and Dark: `ink-3` is 4.86:1 on white, white on `cobalt-fill` 5.05:1
  in Dark. On `subtle` and `chip` `ink-3` falls just short (4.3:1), so only placeholders use it there.
