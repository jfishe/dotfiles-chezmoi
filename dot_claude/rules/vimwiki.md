---
paths:
  - "**/*.wiki"
---

# Vimwiki

- `.wiki` files use default Vimwiki syntax, not Markdown: `= H1 =`,
  `[[page|text]]`, `[[#anchor]]`, `:tag:`, and `{{{lang` ... `}}}` code blocks.
- The `vimwiki-cli` hook generates `== Contents ==`, tag and link indexes, and
  `.vimwiki_tags`. Do not edit them by hand.
- Diary pages are `diary/YYYY-MM-DD.wiki`.
- Taskwiki manages task lines (`* [ ] ... #uuid`): keep the UUIDs. Never edit
  the `.task/` data.
- `vimwiki_home` is public and its pre-push hook publishes to GitHub Pages. Push
  only when asked.
