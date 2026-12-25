---
paths:
  - "**/*.vim"
  - "**/{vimrc,gvimrc}"
  - "**/.{vimrc,gvimrc}"
---

# Vim script

- Write legacy Vim script, not vim9script. It must work in Vim and Neovim, on
  WSL and Windows.
- Define functions with `abort`, concatenate with `..`, and compare strings with
  `==#` or `==?`.
- Plugins: load guard, plus `cpo` save and restore.
- Ftplugins: `setlocal`, `<buffer>` mappings, and append to `b:undo_ftplugin`
  rather than replacing it.
- Indent 2 spaces, textwidth 79, `{{{` fold markers with the closing modeline.
- User overrides go in `after/`. Do not edit third-party code in `pack/` or
  `plugged/`.
- Check that a changed file loads without errors in headless Vim:
  `vim -Nu <vimrc> -es -c 'source <file>' -c 'qa!'`.
