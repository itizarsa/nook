# Nook TODO

Bugs and UX issues reported while using 0.6.1 on the Mac. `[x]` is fixed in the working tree, not yet released.

## Mac

- [x] Peek action icons have no tooltip (the system `.help` never shows over the peek).
- [x] Clickable controls show the arrow cursor instead of the hand, everywhere.
- [x] "Move out of Inbox" sits at the bottom of the peek body; move it into the peek's bar (and a full page's top bar).
- [x] The "Text" / "Note" kind chip looks like a tag.
- [x] An Inbox note opens in the plain item panel, so its body shows raw Markdown and `@[title](nook://item/…)` mentions.
- [x] Task peek layout: tags, note, quadrant buttons and Schedule start at different left edges with uneven spacing.
- [x] Leaving a new note empty keeps an "Untitled" note; discard it.
- [x] Clicking an image mention on a note page jumps to the Inbox and peeks there; peek over the note instead.
- [x] README iPhone Scratchpad screenshot was cropped from the middle (no title, half a keyboard).
- [x] Link preview with no image is a bare grey description box, and the link's text repeats its URL as `## <url>`.
- [x] Peeks in general: buttons scattered (delete by the title, Move out in the body); all item actions now sit in the bar, delete last. Note peeks drop "0 mentions · 0 backlinks" and the tall empty editor.
- [ ] Library: a link card with no preview image shows its title inside the image area and leaves the caption empty (SideStore card in the sample data).
- [ ] Collapsed-sidebar title bar layout is untested.
- [ ] ⌘⇧Space launcher not checked against AeroSpace workspace switching.
- [ ] Custom right-click menu: look not checked by a screenshot.

## iOS

- [ ] Tapping a checkbox places the cursor instead of ticking it.
- [ ] Links can't be tapped while editing.
- [ ] Scratchpad conflicts when started on two devices before they sync.

## Data

- [ ] "10 Habits" note isn't renamed to match its images ("10 Habits Challenge (n)").
- [ ] OCR-made notes: some line joins are imperfect.
