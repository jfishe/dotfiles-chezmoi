---
paths:
  - "**/*.{sh,bash,zsh}"
  - "**/{bashrc,zshrc,zshenv,zprofile,profile,bash_aliases}"
  - "**/.{bashrc,zshrc,zshenv,zprofile,profile,bash_aliases}"
---

# Shell

- Format sh and bash with `shfmt -i 2 -ci -bn` and keep them `shellcheck`
  clean. Neither applies to zsh.
- Bash scripts start with `set -o errexit -o nounset -o pipefail`. Do not add it
  to files that are sourced. For messages, follow the `info`/`warn`/`die`
  helpers in `update.sh` of the vimfiles repository (`~/.dotfiles/config/vim` in
  WSL, `$env:LOCALAPPDATA/vimfiles` in Windows).
- Scripts may run in WSL2 or in Git Bash on Windows. Guard paths that exist in
  only one. Never hard-code `/mnt/c/Users/...` or `/c/Users/...`: use
  `$USERPROFILE` in sh, bash and zsh, and `$env:USERPROFILE` in PowerShell.
