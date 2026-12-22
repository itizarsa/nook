---
version: 1
slug: "prototype-index-html"
primary_target: "prototype/index.html"
related_targets: []
---

# Surface: Nook prototype (Mac app + iPhone), prototype/index.html

Mode: Operate. Code-led (no image generation on this box).
Audience: the owner, daily, Mac at a desk and iPhone on the move. Job: triage one inbox (agent questions, tasks, saves), answer agents in one tap, see the day.
Constraints: native Apple controls and SF type in the real build; this HTML is a review artifact. All content synthetic.

## Direction contract

THESIS: One inbox where an agent's question sits beside the owner's own captures and is answered inline, recommended choice one click away. Refuses the category default of a task list plus a separate chat or notification pane.

OWN-WORLD: Daybook language, pinned: graphite near-black chrome (ground #121214, the sidebar sits on it with no separate rail fill), floating white panels (radius 16, soft offset shadow), ink #18181b text. Quadrant colours do real jobs: Do #e5484d, Plan #3e63dd, Delegate #b97c08, Drop #7c7e8a (Delegate and Drop darkened from #f5a524/#8b8d98 to clear 3:1 on white), as ring checkboxes, pills and counts. Agent violet #7c5cff (text #5b3fe0) marks anything an agent asked. Pill chips, tag chips, date strip. SF Pro system stack.

STORY: Opening Nook, the owner reads one sentence summarising what needs them, answers the waiting agent from the list, ticks a Do task, and sees the rest of the day on the right.

FIRST VIEWPORT: Mac window filling the viewport. Title bar: traffic lights, centred ⌘K bar "Search, or capture anything", "MCP on" status right. Dark sidebar left: Inbox, Today, Matrix, Notes, Library; groups Quadrants with counts, Library kinds. The owner removed the Agents section; agents show only as questions in Needs you. iPhone tab bar: Inbox, Today, Matrix, Library. Centre white panel: Inbox, summary sentence with pill chips, groups Needs you (question cards, inline choices, "recommended" marked), To do, Saved, Answered. Right white panel (Inbox only): Today, with date strip, time blocks and the day note with @mentions. Primary action: answering the first agent question.

FORM: Pinned direction; signature move is the summary sentence whose pill chips are live filters, plus inline agent answer rows. seed: none (pinned) "Moonframe Daybook's design language (dark chrome, floating white panels, ⌘K "Search, or capture anything", summary sentence with pill chips, quadrant-coloured ring checkboxes, tag chips, date strip) but OUR structure."

FINISH: unreviewed and undocumented is unfinished; this build ends with the finish review, the verdict, DESIGN.md, and every shipping raster carrying its provenance
