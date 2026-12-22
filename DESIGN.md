---
name: Nook
description: One inbox for your captures, tasks and the day plan.
colors:
  ground: "#121214"
  rail-2: "#222226"
  rail-line: "#2b2b30"
  chrome-text: "#ececef"
  chrome-dim: "#a3a3ad"
  chrome-faint: "#9a9aa5"
  chrome-active: "#2a2a30"
  panel: "#ffffff"
  panel-2: "#f6f6f8"
  panel-3: "#eeeef1"
  line: "#e6e6ea"
  ink: "#18181b"
  ink-2: "#52525b"
  ink-3: "#71717a"
  select-tint: "#eef1fb"
  do: "#e5484d"
  do-ink: "#c4282d"
  do-tint: "#fdecec"
  plan: "#3e63dd"
  plan-ink: "#2f4fc0"
  plan-tint: "#ecf0fd"
  delegate: "#b97c08"
  delegate-ink: "#8a5d00"
  delegate-tint: "#fdf3df"
  drop: "#7c7e8a"
  drop-ink: "#5e606b"
  drop-tint: "#f0f0f3"
  live: "#3ccf8e"
  ios-ground: "#f2f2f7"
  ios-secondary: "#6c6c72"
typography:
  headline:
    fontFamily: "-apple-system, BlinkMacSystemFont, SF Pro Text, Segoe UI, Helvetica Neue, Arial, sans-serif"
    fontSize: "22px"
    fontWeight: 650
    lineHeight: 1.2
    letterSpacing: "-0.01em"
  summary:
    fontFamily: "-apple-system, BlinkMacSystemFont, SF Pro Text, Segoe UI, Helvetica Neue, Arial, sans-serif"
    fontSize: "19px"
    fontWeight: 400
    lineHeight: 1.75
    letterSpacing: "-0.005em"
  title:
    fontFamily: "-apple-system, BlinkMacSystemFont, SF Pro Text, Segoe UI, Helvetica Neue, Arial, sans-serif"
    fontSize: "15.5px"
    fontWeight: 600
    lineHeight: 1.4
    letterSpacing: "-0.005em"
  body:
    fontFamily: "-apple-system, BlinkMacSystemFont, SF Pro Text, Segoe UI, Helvetica Neue, Arial, sans-serif"
    fontSize: "14px"
    fontWeight: 400
    lineHeight: 1.45
  body-sm:
    fontFamily: "-apple-system, BlinkMacSystemFont, SF Pro Text, Segoe UI, Helvetica Neue, Arial, sans-serif"
    fontSize: "13.5px"
    fontWeight: 400
    lineHeight: 1.6
  label:
    fontFamily: "-apple-system, BlinkMacSystemFont, SF Pro Text, Segoe UI, Helvetica Neue, Arial, sans-serif"
    fontSize: "12.5px"
    fontWeight: 600
    lineHeight: 1.45
  caption:
    fontFamily: "-apple-system, BlinkMacSystemFont, SF Pro Text, Segoe UI, Helvetica Neue, Arial, sans-serif"
    fontSize: "11.5px"
    fontWeight: 600
    lineHeight: 1.3
    letterSpacing: "0.02em"
  ios-large-title:
    fontFamily: "-apple-system, BlinkMacSystemFont, SF Pro Display, sans-serif"
    fontSize: "34px"
    fontWeight: 700
    letterSpacing: "0.01em"
  ios-body:
    fontFamily: "-apple-system, BlinkMacSystemFont, SF Pro Text, sans-serif"
    fontSize: "17px"
    fontWeight: 400
    lineHeight: 1.45
rounded:
  tag: "6px"
  nav: "8px"
  choice: "9px"
  control: "10px"
  card: "12px"
  quadrant: "14px"
  panel: "16px"
  full: "99px"
spacing:
  hair: "4px"
  xs: "6px"
  sm: "8px"
  gutter: "10px"
  md: "12px"
  lg: "16px"
  section: "22px"
  panel-x: "32px"
components:
  panel:
    backgroundColor: "{colors.panel}"
    textColor: "{colors.ink}"
    rounded: "{rounded.panel}"
    padding: "26px 32px 40px"
  command-bar:
    backgroundColor: "{colors.rail-2}"
    textColor: "{colors.chrome-dim}"
    rounded: "{rounded.control}"
    height: "34px"
    width: "520px"
    padding: "0 12px"
  nav-item:
    textColor: "{colors.chrome-text}"
    rounded: "{rounded.nav}"
    height: "32px"
    padding: "0 10px"
  nav-item-active:
    backgroundColor: "{colors.chrome-active}"
    textColor: "{colors.panel}"
    rounded: "{rounded.nav}"
  pill-do:
    backgroundColor: "{colors.do-tint}"
    textColor: "{colors.do-ink}"
    rounded: "{rounded.full}"
    height: "28px"
    padding: "0 11px"
  pill-saved:
    backgroundColor: "{colors.panel-3}"
    textColor: "{colors.ink-2}"
    rounded: "{rounded.full}"
    height: "28px"
    padding: "0 11px"
  tag:
    backgroundColor: "{colors.panel-3}"
    textColor: "{colors.ink-2}"
    typography: "{typography.caption}"
    rounded: "{rounded.tag}"
    height: "20px"
    padding: "0 7px"
  tag-do:
    backgroundColor: "{colors.do-tint}"
    textColor: "{colors.do-ink}"
  tag-plan:
    backgroundColor: "{colors.plan-tint}"
    textColor: "{colors.plan-ink}"
  tag-delegate:
    backgroundColor: "{colors.delegate-tint}"
    textColor: "{colors.delegate-ink}"
  tag-drop:
    backgroundColor: "{colors.drop-tint}"
    textColor: "{colors.drop-ink}"
  row:
    rounded: "{rounded.control}"
    height: "44px"
    padding: "6px 10px"
  row-hover:
    backgroundColor: "{colors.panel-2}"
  row-selected:
    backgroundColor: "{colors.select-tint}"
  ring-check:
    size: "20px"
    rounded: "{rounded.full}"
  date-strip-day:
    textColor: "{colors.ink-3}"
    rounded: "{rounded.control}"
  date-strip-day-current:
    backgroundColor: "{colors.ink}"
    textColor: "{colors.panel}"
    rounded: "{rounded.control}"
  time-block-plan:
    backgroundColor: "{colors.plan-tint}"
    textColor: "{colors.plan-ink}"
    rounded: "{rounded.choice}"
    padding: "5px 9px"
  segmented:
    backgroundColor: "{colors.panel-3}"
    textColor: "{colors.ink-2}"
    rounded: "{rounded.control}"
    padding: "3px"
  ios-capture-bar:
    backgroundColor: "{colors.panel}"
    textColor: "{colors.ios-secondary}"
    rounded: "24px"
    height: "48px"
---

# Design System: Nook

## Overview

**Creative North Star: "The Daybook on the Desk"**

Nook is a graphite desk with white pages laid on it. The window chrome, title bar and sidebar are one dark ground with no separate rail fill; the working surfaces are white panels that float on it with a large radius and a soft drop. Everything the owner reads or acts on lives on white; the dark is only frame and navigation.

Colour is functional, never decorative. Four Eisenhower quadrant hues (Do red, Plan blue, Delegate amber, Drop grey) appear only where a task's quadrant is the information: ring checkboxes, tags, time blocks, counts. The one strong surface is ink black, reserved for the current day.

Density is calm but working: 14px body, 44px rows, 10px gutters between panels. Type is the platform's system face throughout, because the real product is SwiftUI on macOS and iOS; this HTML is a review artifact whose tokens map to native styles.

**Key Characteristics:**
- Dark graphite chrome, floating white panels (16px radius, soft shadow).
- A summary sentence whose pill chips are live filters.
- Quadrant colour on ring checks, tags and time blocks, never as fills of whole surfaces (the Matrix wash fades to white).
- System type only; numbers tabular.

## Colors

A graphite-and-paper neutral base carrying four quadrant hues, each with a darker ink and a pale tint.

### Primary
- **Ink Black** (ink): primary text and the single solid surface: current date in the strip, toast.

### Secondary (quadrants)
- **Do Red** (do), **Plan Blue** (plan), **Delegate Amber** (delegate), **Drop Grey** (drop): ring checkbox strokes and fills, quadrant rings in the sidebar and Matrix headers. Delegate and Drop are darkened to hold 3:1 on white.
- Each has an **ink** for text on its tint (do-ink, plan-ink, delegate-ink, drop-ink) and a **tint** for chip, tag, block and Matrix-wash backgrounds.
- Plan Blue doubles as the focus colour (focus outline, iPhone active tab). Do Red doubles as alert: the now-line, date-strip markers, iPhone tab badge.
- **Live Green** (live): status dots only (MCP on, toast check).

### Neutral
- **Graphite Ground** (ground): window, title bar and sidebar as one surface.
- **Raised Graphite** (rail-2) with **Graphite Line** (rail-line): the ⌘K bar and other controls sitting on the chrome. **Active Graphite** (chrome-active): current sidebar item.
- **Chrome Text / Dim / Faint**: sidebar labels, chrome secondary text, counts and group headings.
- **Paper** (panel), **Mist** (panel-2: hover, free blocks, card faces), **Fog** (panel-3: neutral tags, saved pill, segmented track, icon wells), **Hairline** (line): every border and section rule on white.
- **Ink 2 / Ink 3**: secondary body and meta text. Ink 3 (#71717a) is the lightest text allowed on white.
- **Selection Wash** (select-tint): selected row and palette option.
- iOS surfaces follow system colours: grouped ground (ios-ground), secondary label (ios-secondary).

### Named Rules
**The Colour Means Something Rule.** A quadrant hue appears only on a task's quadrant. Never use it for decoration, emphasis or branding.

**The Three-Part Hue Rule.** Every semantic hue ships as base (rings, dots), ink (text on tint), tint (background). Text never sits in the base hue on a tint.

## Typography

**Display Font:** none; the system face carries every role.
**Body Font:** SF Pro (via -apple-system, with Segoe UI / Helvetica Neue / Arial fallback)

**Character:** Native and quiet; hierarchy comes from size and weight steps, not a second family. Weights 550 and 650 are used between the standard stops; in SwiftUI map 550 to `.medium`, 650 to `.semibold`.

### Hierarchy
- **Headline** (650, 22px, -0.01em): view titles (Inbox, Today, Matrix, Notes, Library) and note titles.
- **Summary** (400, 19px, 1.75): the Inbox summary sentence, max 62ch; pills inside it are 15px/600.
- **Title** (600, 15.5px, 1.4): card titles. Today panel heading uses 17px/650; detail heading 18px/650.
- **Body** (400, 14px, 1.45): default UI text; row titles at 550.
- **Body Small** (400, 13.5px): day note (1.6).
- **Label** (600, 12.5px): section headings (To do, Saved), meta and secondary row lines at 400.
- **Caption** (600, 11.5px, 0.02em on sidebar group heads): tags, sidebar group headings, palette group heads, hour labels (11px).
- **iOS Large Title** (700, 34px) and **iOS Body** (17px): iPhone follows Dynamic Type sizes; grouped list headers are 13px uppercase, the native iOS inset-list idiom.

### Named Rules
**The System Face Rule.** SF Pro only. No webfont, no display face; the native build uses `Font.system` text styles.

**The Tabular Count Rule.** Every count, time and date numeral uses tabular figures.

## Layout

Mac window: 52px title bar (traffic lights, centred ⌘K bar max 520px, status right), then a three-column body: 232px sidebar, flexible main panel, 360px Today panel (Inbox only; other views drop to two columns). Panels sit 10px apart and 10px from the window edge; the sidebar has no panel, it is the ground.

Inside a panel: 26px top, 32px sides, content max 880px (1100px for Matrix, Notes, Library). Sections separate by 22px with a label heading followed by a hairline rule. Rows are 44px minimum with 12px internal gap and bleed 10px into the gutter so hover washes reach the edges. Matrix is a 2x2 grid with 12px gaps; Library an auto-fill grid of 190px-minimum cards with 14px gaps; Notes a 260px list beside the editor.

Responsive: under 1180px the sidebar narrows to 200px and Today to 320px; under 920px sidebar and Today panel hide, panel padding drops to 20px, Matrix and Notes stack to one column.

iPhone: system layout (390pt frame), large title, inset grouped lists, the capture bar, native four-tab bar (Inbox, Today, Matrix, Library).

## Elevation & Depth

Two layers only: graphite ground and floating paper. Panels carry one soft shadow; everything on a panel is flat, separated by hairlines and tints. Overlays (⌘K palette, toast) lift higher with a broader shadow.

### Shadow Vocabulary
- **Panel float** (`box-shadow: 0 1px 1px rgba(0,0,0,.18), 0 8px 24px -6px rgba(0,0,0,.45)`): white panels on the ground.
- **Card hover** (`box-shadow: 0 6px 18px -8px rgba(0,0,0,.25)` plus 1px rise): Library cards on hover only.
- **Overlay** (`box-shadow: 0 24px 60px -12px rgba(0,0,0,.55), 0 0 0 1px rgba(0,0,0,.06)`): ⌘K palette over a 45% graphite scrim.
- **Toast** (`box-shadow: 0 10px 30px -8px rgba(0,0,0,.5)`).
- **Segment thumb** (`box-shadow: 0 1px 2px rgba(0,0,0,.12)`).

### Named Rules
**The Flat Page Rule.** Nothing on a white panel has a drop shadow at rest; the segmented thumb's 1px lift is the one exception. Depth inside a panel is tint and hairline; time blocks use a 1px inset tint ring, not a drop.

## Shapes

Rounded rectangles stepped by scale: tags 6, nav items 8, icon wells and time blocks 9, controls, rows and date cells 10, Library cards 12, Matrix quadrants 14, panels and palette 16. Pills, counts, status chips and checkboxes are fully round. Borders are 1px hairlines on white; the only 2px strokes are ring checkboxes, quadrant rings and the pressed-pill inset ring. iPhone uses native radii: 12 lists and controls, 24 capture bar.

**The Ring Rule.** A task's checkbox is an open ring stroked in its quadrant colour that fills solid with a white check when done. Quadrant identity is always a ring or a tint, never a square swatch.

## Components

### Command bar (⌘K)
Raised graphite field centred in the title bar, 34px, control radius, search icon, "Search, or capture anything", ⌘K keycap. Hover lightens border and fill. Opens a white palette (16px radius, 54px input row, results in 38px options, keycap footer).

### Sidebar navigation
Items 32px on the ground, 8px radius, 16px stroke icon, count right-aligned in faint chrome. Hover a near-ground wash; current item Active Graphite with white text. Groups (Quadrants with quadrant rings and counts, Library kinds) under caption headings.

### Summary sentence with pills
Signature component. A plain sentence at summary size where each count is a pill button (28px, full radius, 15px/600) in its semantic tint: Do, saved. A pill is a live filter; pressed state is a 2px inset ring in its own text colour.

### Buttons
- **Back / ghost**: Ink 3 text, Mist on hover.
- **Segmented control**: Fog track, white pressed thumb with segment shadow.

### Rows and ring checks
44px rows: ring check (20px, 2px quadrant stroke), title and meta, then tags. Done rows strike through in Ink 3. Saved rows lead with a 32px icon well or thumbnail. Hover Mist, selected Selection Wash.

### Tags and @mentions
Tags: 20px, 6px radius, caption type, Fog neutral or quadrant tint plus ink. Mentions: inline tint chips (plan for saves, Do for tasks).

### Today panel
Today heading, date strip of seven cells (current day solid ink, Do-red marker dot under days with work), hour grid with tinted time blocks by kind and a Do-red now-line, then the day note.

### iPhone
Native tab bar with Plan Blue active tint and Do-red badge. Capture bar: white, 48px, full round, mic in a black circle.

## Do's and Don'ts

### Do:
- **Do** keep chrome (title bar, sidebar) one graphite ground and put every readable surface on floating white panels (16px radius, panel float shadow).
- **Do** use quadrant colour as ring, tint and ink only.
- **Do** make counts in the summary sentence pill filters, not static text.
- **Do** map type to SF system text styles and colours to named asset colours when porting to SwiftUI; use native controls (tab bar, segmented, lists) on iPhone.
- **Do** keep text on white at Ink 3 (#71717a) or darker.

### Don't:
- **Don't** give the sidebar its own fill or a panel; it is the ground.
- **Don't** put drop shadows on elements inside a panel at rest (segmented thumb excepted).
- **Don't** use the base quadrant hue as text on its tint; use the ink.
- **Don't** load a webfont or display face.
