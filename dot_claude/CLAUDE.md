# Global instructions

## Topic rules

Rules in `~/.claude/rules/` load when a matching file is read or edited. If you
start work on a topic before its rule has loaded (new project, file outside the
working directory, shell-only edits), read the file first:

- `python.md`: Python, uv, `pyproject.toml`
- `markdown.md`: Markdown, Pandoc, MyST, the zk Zettelkasten
- `vimwiki.md`: `.wiki` files
- `shell.md`: sh, bash, zsh
- `vim.md`: Vim script

## Always

- Python: use `uv` / `uv run` / `uvx`; never pip, poetry or conda. A Python
  script in a non-Python repository gets PEP 723 inline dependencies, not a new
  `pyproject.toml`.
- Follow the repository's own config (`.editorconfig`, `.pre-commit-config.yaml`,
  `.rumdl.toml`) over these rules.
- Git hooks run with `prek`, not `pre-commit`. Check changed files with
  `prek run --files <paths>`.
- Commit messages: Conventional Commits, `type(scope): summary`.
- AI attribution: end commit messages and pull request descriptions with
  `Assisted-by: Claude <model>`, e.g. `Assisted-by: Claude Opus 5.6`. Never
  add `Co-Authored-By` or "Generated with Claude Code".
