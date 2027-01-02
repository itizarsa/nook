# Nook UX proposal

Status: for review. Nothing here is built. Mockups use sample data only.

## The short version

1. **Every saved item opens the same way**: title, where it came from, tags, note, then the content. The place to tag or write a note never moves.
2. **The peek's bar holds only actions every item has.** Link actions move next to the link.
3. **Capture is one card with two hosts**: ⌘N inside Nook, ⌘⇧Space over other apps. At rest it is a small pill, on the Inbox only.
4. **Nook fetches the source's text when you save**, titles it on the device, and keeps a copy to read offline. This is what makes rows, cards and search useful, and what replaces Raindrop.
5. **Lists for the Inbox and tags, a grid for the Library.** No view switcher.

Three findings from the code change how some feedback should be fixed:

- **The odd Inbox row isn't showing a site name. It shows the item's note.** `SavedRow.sub` (`apple/Mac/InboxView.swift`) prints the first line of `body` when there is one, and "Link · site" only when there isn't. The Library's `libraryMeta` then labels the note as if it were the site.
- **Our own server cuts the X titles.** `fetchX` in `backend/src/preview.ts` trims the post to 100 characters and puts the author in front. The full text it received sits in `meta.description`, and the peek shows three lines of it.
- **⌘N throws away your place.** `focusCapture()` closes the open page and peek before it focuses the bar.

### Decisions for the owner

| Question | My recommendation |
| --- | --- |
| Should a post's text go in the note (as asked) or beside it? | Beside it, in its own field. See item 5. |
| How do we get long X posts in full? | The official X API, about $0.005 a post. The free endpoint cuts them. |
| Is the Cloudflare account on the Free or Paid Workers plan? | Item 12 needs Paid to be dependable. I couldn't tell from the repo. |

### How comparisons are sourced

Claims with a link were checked for this proposal. Unlinked ones are from general knowledge of the apps, so check them before quoting.

## 1. Link peek

![Link peek, an article and an X post](ux-mocks/link-peek.png)

**What's wrong.** The link itself never appears. The "Link" label has an icon and sits where a button would. Tags, preview and note are three unlabelled things at the same weight, and "Add tag" has no field around it. The title and the preview repeat the same text.

**Elsewhere.** Readwise Reader keeps a document's metadata, tags and notes in one Info panel, always in the same place ([docs](https://docs.readwise.io/reader/llms.txt)). Craft's rich links show title, description, thumbnail and the address in a footer ([help](https://support.craft.do/en/write-and-edit/files-and-links)).

**Design.** Top to bottom:

1. **Title**, edited in place.
2. **Source line**: favicon, the address in cobalt, a copy button, and "Open in browser" at the trailing edge. The address answers "where is the link", so the kind label goes.
3. **Tags** and **Note**, with labels in a fixed 52pt column. Empty rows read "Add tag" and "Add a note". Suggested tags sit in the Tags row as tinted `+ #tag` chips, replacing the separate "Suggested" line.
4. **Content card**. An article shows its image, summary and "Read saved copy". An X post shows its author and whole text, with no second title.

The card stops being one big button. Today a click anywhere on it leaves the app, which makes its text impossible to select.

Long addresses truncate in the middle, keeping the host and the last path part. A link with no preview hides the card.

## 2. Peek toolbar

**What's wrong.** Eleven icons of equal weight, and the set changes with the item, so buttons shift as you step through the list. Copy Link looks like the link kind icon. Edit URL's pencil reads as "edit this item". Delete sits among harmless actions.

**Elsewhere.** Things keeps optional controls out of sight until needed ([features](https://culturedcode.com/things/features/)). Linear puts rarer actions behind ⌘K rather than in the toolbar.

**Design.**

| Position | Controls |
| --- | --- |
| Left | Previous, Next, "2 of 6", "Inbox" |
| Right | Move out of Inbox, Delete, More (⋯) |
| After a divider | Open as a page, Close |

- **On the source line:** Open in browser (⌘O) and Copy link.
- **In More:** Edit URL, Refresh preview, Save copy again, Copy text, Move to Notes.
- **Move out and Delete stay visible** because the Inbox is for sorting. Both then open the next item instead of closing the peek, so a pass through the Inbox needs no mouse. Undo stays in the toast.
- **New key:** `E` moves the item out when no field has focus. `⌫` already deletes.

Tasks and Library items have no Move out button, so Delete sits first. Everything else holds its position.

## 3. Inbox rows

![Enriched Inbox rows, light and dark](ux-mocks/inbox-rows.png)

**What's wrong.** The second line changes meaning from row to row: kind and site, or the note, or the bare kind. "Link" repeats what the thumbnail says. An image called "image" with the subtitle "Image" says nothing twice.

**Elsewhere.** Raindrop's list leads with the title and lets you choose which fields show. Apple Notes uses a fixed second line: date, then snippet.

**Design.** One rule for every saved row:

- **Thumbnail:** the picture, else the post author's avatar, else a globe.
- **Line 1:** the title.
- **Line 2, first:** where it came from. Favicon and host for a page, X mark and author for a post, kind icon and kind for an image or video.
- **Line 2, then:** your note, if there is one, after a pencil icon and in `ink-2`. It can no longer pass for a site name.
- **Trailing:** up to two tags, then the saved date in mono.

Use the host without `www.`, never `og:site_name`. Sites fill that field inconsistently, which is why some rows show a brand and others a domain.

While details load, the row shows the shortened address and "Fetching details". If the fetch fails, it keeps the address and says nothing.

The change is one shared function used by Mac rows, iPhone rows and Library cards, so all three agree.

## 4. Image peek

![Image peek with a tall image](ux-mocks/image-peek.png)

**What's wrong.** The image is drawn at full width and whatever height follows. A tall screenshot pushes the title, tags and note below several screens of picture.

**Elsewhere.** Apple Photos and Raindrop's preview keep details in a side panel. Reader does the same on the web.

**Design.** The image peek is 1040pt wide, with the picture on the left and a fixed 320pt details column on the right.

- **Tall images** (height over 1.6 times the width) fit the pane's width and scroll inside it. Others fit whole.
- **Details:** title, dimensions, tags, note, then "Text in image" with Copy text.
- **Full size:** a click or Space opens Quick Look, as now.
- **Window under 900pt:** the details go above the image, and the image pane is capped at 60% of the sheet.
- **iPhone:** details first, then the image capped at 55% of the screen, tap for the viewer.

Video uses the same layout.

**Titles.** The Vision framework reads the text on the device, and the on-device model turns it into a title. The text goes in `meta.text`, so a screenshot becomes searchable. An image with no text keeps "Image, 2 Jan", never a file name such as "image" or "IMG_0412".

## 5. Shared X posts

![iPhone share sheet](ux-mocks/share-sheet.png)

**What's wrong.** Titles are cut at 100 characters and start with the author. No picture or full text is stored. The share sheet shows a bare address because the details arrive only after saving.

**Elsewhere.** Reader turns posts over 280 characters into article-style documents and compiles threads into one. It also broke when X changed things and needed repairs ([changelog](https://docs.readwise.io/changelog)), so Nook needs a fallback at every step.

**Design.** The sheet opens with Save already enabled. The title, post text and suggested tags fill in as they arrive. If you type a title first, yours stays.

**Where the text goes.** The request was to put it in the note. I recommend a separate `meta.text` field, shown in full on the peek and included in search:

- The note stays yours. Rows can show it as yours, and refreshing a post can't overwrite it.
- Empty notes stay visibly empty, so you can see what you haven't annotated.
- Images and articles use the same field, so one rule covers all three.

If you still want it in the note, the change is one line in the share step, but rows would then show post text as if you had written it.

### Getting the post's text

| Source | Result | Verdict |
| --- | --- | --- |
| X's oEmbed (used now) | Free, no key. Works today for a short post. Several projects report it [cuts long posts](https://github.com/toothbrush-inc/mailfeed/pull/34) at around 280 characters. No pictures. | Keep for short posts |
| Fetching x.com directly | I tested one post: no usable preview tags. | No |
| X's syndication endpoint | Returned 403 in my test. | No |
| [X API](https://costgoat.com/pricing/x-api), pay per use | Reported at $0.005 a post. `note_tweet` holds the long text, and media and author come too. | Use for long posts and pictures |
| FxTwitter | Free and worked in my test. Sends every saved post's id to a third party, with no guarantees. | Only if you refuse the X API |

Flow on the Worker:

1. Call the X API when a key is set. Ask for `note_tweet`, media and author.
2. Without a key, or on failure, use oEmbed. Mark the text as partial when it ends in "…" and is over 240 characters. The peek then says "Start of a longer post" with a link.
3. Replace `t.co` links with their real addresses. A post that is only a link takes the linked page's title and picture.
4. Save `meta.text`, `meta.author`, `meta.handle`, `meta.postedAt` and the picture.

A key turns a free path into a paid one, so set a monthly spending cap in X's console.

### Titles with Foundation Models

`AutoTitle` already does this for notes on the Mac. Two facts limit it in a Share Extension:

- **Memory.** Share Extensions are commonly killed at about 120 MB. Apple doesn't document the figure, and [one team measured about 220 MB](https://github.com/Actual-Chat/actual-chat/pull/5511) on a newer phone. The model should run in a system process outside that budget. That is my inference, so measure it on the phone first.
- **Rate limits.** Apple says the limit applies to [background processes on battery](https://developer.apple.com/forums/thread/789788). A developer hit it after four requests in a Safari extension, reported as a misleading guardrail error. I found nothing on whether a visible share sheet counts as background.

So the model is a bonus and never a step the save waits for:

1. The sheet opens and asks the Worker for details through a new `GET /v1/preview?url=`, using the shared login.
2. When text arrives, make **one** model call with `respond`, not streaming. Send the first 1,500 characters and ask for a title and up to three existing tags. Give up after 3 seconds.
3. Save works throughout. Saving early cancels both.
4. **Fallback title:** the first sentence, cut at a word boundary under 80 characters, without the author's name.
5. The item records `meta.titleFrom`: `source`, `model` or `user`. The app retitles anything marked `source` when next open, on whichever device gets there first. It never touches `user`.

The fallback also covers Apple Intelligence being off, still downloading, or unsupported on the device. Nothing in the sheet mentions AI.

The text is untrusted. Keep `AutoTitle`'s existing rule that content is never treated as instructions.

**Existing items.** Mac runs the same retitling slowly over stored links, newest first. It only touches titles that exactly match what `fetchX` generated.

## 6. Task peek

![Task peek, filled and empty, with both menus](ux-mocks/task-peek.png)

The right side shows both menus open for review. Only one opens at a time.

**What's wrong.**

- Four quadrant chips take the most space, though the glyph by the title already shows the answer.
- "Add to plan" sits under a chip called "Plan". One means a time on today's schedule, the other a quadrant.
- The labelled rows read like a settings form.
- A checklist in a task's note shows raw `- [ ]`, because the peek uses `mentionText` where notes use `NoteBody`.

**Elsewhere.**

- **Things 3** opens a to-do as a clean sheet of paper, with tags, checklist, start date and deadline [tucked in the corner](https://culturedcode.com/things/features/) until needed.
- **TickTick** keeps the description as the main body, with list, tags and more [along the bottom](https://help.ticktick.com/articles/7055782408586526720) of the detail on desktop.

I'd follow Things for calm, and TickTick for keeping set values visible in one strip.

**Design.**

- **Body:** check, title, note. The note renders like any note, with working checkboxes, and linked items show as cards.
- **Footer strip:** quadrant, schedule, tags, checklist. Unset ones are quiet words. Set ones become filled chips showing the value, such as "Today 14:30–15:00".
- **Quadrant menu:** a dropdown under the chip that shows the current quadrant with its icon and colour. Four rows, a check on the current one, and ⌘1 to ⌘4. The keys work while a task is open and go to the screens the rest of the time.
- **Schedule menu:** Today at the next free slot, Tomorrow, Monday, a picker, and length. Each row shows the time it will use. "Add to plan" becomes "Schedule" everywhere.
- **Checklist** inserts `- [ ]` in the note. It needs no new data. Progress shows in the footer and on task rows, in place of the raw text there now.

This adds one click to change quadrant. Dragging, the row menu and the number keys all remain, and changing it is rarer than reading the task. On iPhone the same chips sit in the page, right under the note.

Skipped on purpose: deadlines, repeats, priorities and subtasks. Quadrant plus time block already covers priority and date.

## 7. Capture bar

![Floating capture](ux-mocks/floating-capture.png)

**What's wrong.** The bar floats, but it is 620pt wide, always looks active, and every list reserves about 90pt under it. On Tasks it duplicates four "Add a task" fields, and on Notes it duplicates "New note".

**Elsewhere.** Things uses one round plus button on iOS. Linear shows no capture field and opens a composer with `C`.

**Design.**

- **At rest:** a 38pt pill, "Capture ⌘N", bottom centre, on the Inbox only. Lists scroll under it and keep 60pt of space at the end, so the last row clears it.
- **Click or ⌘N:** the pill grows into a 640pt card with room for several lines, the destination chips, attach, and a button naming the action. It uses the `land` spring and fades under Reduce Motion.
- **⌘N works on every screen**, over an open page or peek, and never navigates away.
- **Closing:** esc closes the card. Typed text stays as a draft until you quit.
- **Multi-select:** the selection bar takes the pill's place, as now.

The card is `CaptureField`, the same view the ⌘⇧Space panel uses. That removes a second capture interface and brings chips, clipboard and drops to ⌘N. iPhone already shows its bar on the Inbox only and stays as it is.

## 8. Defaults that follow the page

![⌘K on Tasks](ux-mocks/palette-tasks.png)

**What's wrong.** Both always start from the same default: Inbox for the panel, "Create note" for the palette. In the palette, an item that only contains your words in its body outranks creating what you typed.

**Elsewhere.** Things opens Quick Entry as [a full to-do form](https://culturedcode.com/things/support/articles/2249437/) and lets you file it from the window. I didn't find Linear's rule for view-based defaults in [its docs](https://linear.app/docs/creating-issues).

**Design.**

| Page | ⌘N default | ⌘K create row |
| --- | --- | --- |
| Inbox | Inbox | Capture to Inbox |
| Tasks | Do | Add task |
| Notes | Note | Create note |
| Library | Inbox | Capture to Inbox |
| A tag | Inbox, with that tag added | Capture with that tag |
| Scratchpad | Inbox | Create note |

- **⌘⇧Space from another app always starts at Inbox.** You can't see which page Nook is on, so following it would misfile things. It follows the page only when Nook is the active app.
- **↵ saves to the highlighted chip.** Inbox's shortcut becomes ⌘0, since ↵ no longer means Inbox.
- **In ⌘K, title matches come first. Otherwise creating comes first.** Body-only matches move below it under "In the text of". ⌘↵ always runs the page's create action.
- "Create note" stays as the second create row on other pages.

## 9. Rename Matrix to Tasks

**What's wrong.** "Matrix" names the layout. Everything in it is a task, and the count already says "open tasks".

**Elsewhere.** TickTick calls its view "Eisenhower Matrix" because it also has ordinary task lists. Nook has only this one.

**Design.** Change the sidebar, iPhone tab, title, Go menu, palette and docs. Use a checklist icon, since a 2×2 grid now suggests the Library. Keep `matrix` in code, test identifiers and launch arguments. Keep "Matrix" as a hidden search word in ⌘K for a few releases.

## 10. Grid or list

![Library grid](ux-mocks/library-grid.png)

**Recommendation: lists for the Inbox and tags, a grid for the Library, no switcher.**

- **The Inbox is for deciding.** You read each title once and act. A list gives one reading line, more items per screen, and works with ↑/↓, ⌘-click and ⇧-click.
- **Tags mix kinds.** Tasks need their check and time. A card suits neither those nor a note.
- **The Library is for recognising.** You know you saved it and look for the picture.
- **Notes keep their cards.** They already show text well.

Raindrop offers several views and [remembers one per collection](https://github.com/yourfavoritemustache/Hoardly/issues/7). That suits collections with different purposes. Nook's screens each have one purpose, so a setting would only add a choice.

**The grid needs fixing first.** Cards without a picture put the title in the picture area and leave the caption nearly empty, so a page of posts looks broken. Instead:

- The title always sits in the caption, two lines.
- The top area shows the picture, or up to six lines of the post or article.
- "No copy" appears only when saving the offline copy failed.

If finding a link by title is still slow after this, add a list for the Links filter. Don't build it ahead of that.

## 11. Tags in the iPhone share sheet

**What's wrong.** Sharing is when you know why you saved something, and it's the one place you can't tag.

**Elsewhere.** Raindrop's save sheet takes tags and [suggests them through its API](https://developer.raindrop.io/v1/raindrops/single). Apple Notes creates a tag when you type `#word` in a note.

**Design.** A tag field under the note, with a scrolling row of chips: suggested first, then recently used. Tapping adds one, typing filters, return creates a new one. `#word` typed in the title works too, as in the app.

**How.** The extension has no database. The app writes `tags.json` (name, count, last used) to the App Group whenever tags change. `PendingCapture` gains an optional `tags`, which old files decode without. For Do, Plan, Today and Note, tags go on the task or note, and not also on its attachments.

## 12. Offline copies

![Reading a saved copy](ux-mocks/reader.png)

**What's wrong.** Nook stores a description and points to the site's own picture, so an offline link is a title. The API already reserves `meta.snapshotKey`, but nothing fills it.

**Elsewhere.** Raindrop saves a web archive on its Pro plan. It [can't save login-only pages or sites that block bots, and can't refresh one](https://help.raindrop.io/permanent-copy). Reader caches documents for offline reading on desktop and mobile. Nook can beat Raindrop on both limits by also saving from the device.

**Design.**

- Every saved link gets a copy without asking. "Read saved copy" opens it as a page: 640pt column, text size, tags and note beside it.
- Offline, ⌘O opens the saved copy and says so.
- When a site blocks the copy, the peek says "This site blocked the copy" with "Save from this Mac".
- Article text is searchable, and agents can read it over MCP.

### Where to fetch and extract

| | Worker | Device |
| --- | --- | --- |
| Works for agent captures and the phone in a pocket | Yes | No |
| Pages behind your login | No | Yes |
| Pages that need JavaScript | No | Yes |
| One place to fix extraction | Yes | No |

**Use the Worker for everything, and the device for what it can't reach.**

**Worker**

1. Storing a link puts a message on a Cloudflare Queue, so saving stays fast. Queues retry, and are [on the Free plan](https://developers.cloudflare.com/queues/platform/pricing/).
2. The consumer fetches up to 3 MB of HTML and extracts with [Defuddle](https://github.com/kepano/defuddle) on linkedom. I prefer it to Mozilla's Readability because one pass returns both HTML for reading and Markdown for search and agents. Test both on about 30 real pages before committing.
3. Sanitise the HTML against an allow-list. Extractors don't do this.
4. Fetch the article's pictures, skip any over 1.5 MB, and inline them until the file reaches 8 MB.
5. Store it, then set `snapshotKey`, `snapshotAt`, `snapshotBytes` and `snapshotState`.

**CPU is the risk.** The Free plan allows [10 ms per request](https://developers.cloudflare.com/workers/platform/limits/), and Defuddle has been [measured at about 100 to 200 ms](https://github.com/Pajdzik/read-it-later/pull/56). Short overruns are tolerated, repeated ones aren't. On Paid the default is 30 seconds.

**Device**

- **iPhone, from Safari:** a small script in the existing Share Extension can hand over [the page as you see it](https://developer.apple.com/library/archive/documentation/General/Conceptual/ExtensibilityPG/ExtensionScenarios.html), including pages behind a login. Cap it at 2 MB, write it to disk at once, and let the Worker extract. Other browsers usually share only an address. This adds no second extension.
- **Mac, "Save from this Mac":** load the page in a hidden web view, then send its HTML the same way.

Both use `POST /v1/items/:id/snapshot`. These copies can hold private content, so they stay behind Cloudflare Access like all media.

### Storage

```
R2   snapshots/<itemId>/<time>.html      cleaned article, pictures inside
     snapshots/<itemId>/<time>.raw.gz    original HTML, to extract again later
D1   articles(itemId, text)              for search and MCP, kept out of /v1/changes
```

- **One file per article** means one download, one cache entry, and no broken pictures.
- **Cost:** R2 includes [10 GB free](https://developers.cloudflare.com/r2/pricing/), then $0.0185 per GB a month for new subscriptions. At a guessed 1 MB each, 10,000 articles fit.
- **On devices:** keep files in Application Support, since iOS can empty Caches. Download on sync over Wi-Fi. Add one setting, "Keep offline: Everything / Inbox and last 90 days".
- **Display:** a web view with JavaScript off and a policy that blocks all network access. Native rendering would need tables, quotes and pictures added to `NoteMarkdown`.
- **Deleting** an item removes its files after 30 days, so Undo still works.

**A sync bug to prevent.** Clients write whole items. A phone that hasn't seen `snapshotKey` would erase it on its next edit. The Worker must keep the stored `snapshot*`, `text` and author fields when a write leaves them out and the address hasn't changed.

### Leaving Raindrop

1. Build the importer while Pro is active. Raindrop [erases archives about a month after Pro ends](https://help.raindrop.io/permanent-copy).
2. Export bookmarks with tags, notes, highlights and dates. Match existing Nook links by cleaned address, so nothing is duplicated.
3. Let Nook save its own copy of each. Where the page is gone, take Raindrop's archive from [its API](https://developer.raindrop.io/v1/raindrops/single).
4. Cancel only after a report shows every bookmark as saved, recovered, or lost.

## Changes to DESIGN.md

The visual language stays. I'd change these:

| Change | Why |
| --- | --- |
| Light `ink-3` from `#798599` to `#667287` | It has 3.73:1 contrast on white, under the 4.5:1 minimum for small text. The new value has 4.86:1. |
| Dark filled buttons use `#2F68DE`, not `#5E94FF` | White on the current blue is 2.93:1. The new fill is 5.05:1. Links and icons keep `#5E94FF`. |
| Drop "Link ·" and "Image ·" prefixes | The icon already says it. |
| Peek rule: identity, fields, content | Written down so new kinds follow it. |
| Image and video peeks are 1040pt wide | Needed for item 4. |

The mockups use both new colours.

## Plan

In shipping order. S is a contained change, M touches several screens or both apps, L adds server work and storage.

| # | Work | Items | Size | Needs |
| --- | --- | --- | --- | --- |
| 1 | Rename to Tasks | 9 | S | |
| 2 | One row-meta function for Mac, iPhone and Library | 3 | S | |
| 3 | Stop cutting X titles, show the whole stored text | 5 | S | |
| 4 | Contrast fixes | | S | |
| 5 | Peek skeleton and toolbar, moving to the next item | 1, 2 | M | |
| 6 | Image peek layout | 4 | S | 5 |
| 7 | Library cards | 10 | S | 2 |
| 8 | Task peek, with working checklists | 6 | M | 5 |
| 9 | One capture card, the pill, page defaults, ⌘K order | 7, 8 | M | 1 |
| 10 | Tags in the share sheet | 11 | S | |
| 11 | Keep server fields on write, `meta.text`, `/v1/preview`, X API | 5 | M | X API decision |
| 12 | Share sheet details and on-device titles, text in images | 4, 5 | M | 11, phone test |
| 13 | Offline copies: Worker, storage, reader, search | 12 | L | 11, Workers plan |
| 14 | Saving from Safari and the Mac | 12 | M | 13 |
| 15 | Raindrop import and check | 12 | M | 13 |

**Releases.** 1 to 4 fix the most visible complaints with little risk. 5 to 10 are the redesign. 11 and 12 improve what gets saved. 13 to 15 replace Raindrop.

**Test before committing to the design:**

- **Before 12:** on the owner's phone, share 20 posts in a row on battery. Record peak memory, model time and any rate-limit errors. If more than a few fail, drop the model from the sheet and title in the app.
- **Before 13:** run both extractors over 30 saved links on a deployed Worker. Record CPU time and how many read well.
