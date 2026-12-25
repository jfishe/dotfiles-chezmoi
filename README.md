# Chezmoi Configuration Management (dotfiles)

Personal dotfiles, managed with [chezmoi].

## Installation

[winget] behavior changes if user cannot create local symbolic links.
Enable Developer Mode in Windows Settings and confirm expected settings.

```powershell
fsutil behavior query SymlinkEvaluation

# Output:
Local-to-local symbolic link evaluation is: ENABLED
Local-to-remote symbolic link evaluation is: ENABLED
```

If not enabled, `winget` will add each standalone application to `$env:PATH`.
Otherwise, standalone applications get symbolic links in
`$env:LOCALAPPDATA\Microsoft\WinGet\Links`.

```powershell
winget install --Id twpayne.chezmoi

chezmoi init --apply --use-builtin-git true jfishe/dotfiles-chezmoi
```

Git does not need to be installed first: `chezmoi` clones with its built-in git,
and the packages script installs Git for Windows
(user scope, `winget/git_options.ini`) before the `vimfiles` clone runs.

To pull down and apply later changes:

```powershell
chezmoi update
```

Or review changes before applying:

```powershell
chezmoi diff
chezmoi apply
```

1. On first `chezmoi init`, you'll be prompted once
   for a `profile` (`work`/`home`); the answer is stored in the local,
   untracked `~/.config/chezmoi/chezmoi.toml` and used by templated files
   (e.g. `dot_wslconfig.tmpl`) to vary content per machine.
   To answer non-interactively:
   `chezmoi init --promptString profile=home --apply`.
   - On `work`, `init` also looks up your email in Active Directory
     for git's `user.email` and stores it in the same file.
     If the lookup finds nothing
     (such as off the corporate network),
     it prompts for `email`; to answer non-interactively,
     add `--promptString email=<address>`.
   - To repeat the lookup, delete `email` from `chezmoi.toml`
     and run `chezmoi init` again.
   - Machines set up before `email` was added must run `chezmoi init` once
     after pulling (`chezmoi update --apply=false`) and before `chezmoi apply`.
2. Edit Environment Variables for your account.
3. Move Vim up in the `PATH`, so that `git`'s Vim does not conflict.

`README.md` and `LICENSE.txt` are excluded from application via
`.chezmoiignore` --- they document this repository, not files to place in
`$HOME`.

## What's managed

- **Shell** --- `.bashrc` (vi mode, `EDITOR=vim`), `.bash_profile`
  (exports `SSH_AUTH_SOCK` for [KeeAgent],
  KeePass2's SSH agent --- KeePass2 + KeeAgent must be running)
- **Git** --- `.gitconfig`, global `gitignore/gitattributes`,
  commit message template
  - `user.email` differs by `profile`
    (personal on `home`; from Active Directory on `work`)
  - `pull.rebase = merges` to avoid merge commits on pull
  - `delta` as pager and interactive diff filter
  - `commit.template` points at `.gitmessage.txt`,
    a Conventional Commits template
  - `diff=excel`/`merge=excel` attributes for `.xls*`
    (plus `diff=msword` for Word, `diff=astextplain` for PDF);
    `diff.excel.command` runs `xldiff.bat`
    (installed under `AppData\Local\Microsoft\WindowsApps`,
    which is on `PATH` by default on Windows).
    It wraps Microsoft's `SpreadsheetCompare` (via `AppVLP.exe` when present).
  - `rerere` enabled/auto-update, `diff3` conflict style,
    `vimdiff` as diff/merge tool
  - `[include]` pulls in an untracked,
    installation-specific `~/.dotfiles/.gitconfig`
    (e.g., for a credential helper)
- **Editor** --- `.editorconfig`
- **Windows Terminal** --- [starship] prompt config
  (`follow_symlinks = false`);
  mintty (Git Bash terminal) config with bundled Solarized Dark/Light themes.
  `settings.json` is configured with keybindings for ctrl
  and shift+enter combinations.
  Vim settings override ConPTY failure to parse CSI-u signals.
  The default shell and profile list differ by `profile`
  (PowerShell 7 on `home`; Windows PowerShell plus Git Bash on `work`).
  Since it's a template, changes made in Terminal's settings UI must be copied
  back into `settings.json.tmpl` by hand (`chezmoi re-add` skips templates).
  - OSC 133 [shell integration][]: `autoMarkPrompts` and `showMarksOnScrollbar`,
    `ctrl+up`/`ctrl+down` jump between prompt marks (`scrollToMark`),
    plus `selectCommand`/`selectOutput` actions
  - Bundled `Tinty` color scheme
    (tinted8 Github Dark High Contrast)
    with `adjustIndistinguishableColors` set to `never`
  - Restores the previous window layout on launch,
    keeps 50,000 lines of scrollback,
    and disables the auto-generated Azure Cloud Shell
    and legacy WSL profile sources
- **dircolors** --- `.dircolors`,
  a truecolor tinted8 Github Dark High Contrast theme matching Terminal's
  `Tinty` scheme (`eval "$(dircolors -b ~/.dircolors)"`)
- **SumatraPDF** --- `SumatraPDF.cmd` in `AppData\Local\Microsoft\WindowsApps`
  (on `PATH`)
  finds the winget-installed exe and launches it detached,
  so `:!SumatraPDF "%"` works from Vim without blocking.
  The winget package is installed on the `home` profile only.
- **ctags** --- `ctags.d/default.ctags`.
  On Windows, Universal Ctags (v6.1+) reads config from
  `%HOMEDRIVE%%HOMEPATH%\ctags.d\*.ctags` --- a separate location from the XDG
  `ctags/*.ctags` config Jupyter/Python tooling uses --- so
  `ctags -R %USERPROFILE%` stays usable.
  Excludes (e.g. `AppData`, `OneDrive`, `.venv`, `Modules`, `node_modules`) are
  kept in the same file as `--recurse`, in a single well-commented list, since
  exclude order relative to `--recurse` matters and splitting them across files
  made that order depend on fragile alphabetical load order.
- **Python / Jupyter** --- IPython profile and startup scripts,
  Jupyter notebook/lab/server config
- **Claude Code** --- global `CLAUDE.md`,
  plus `rules/*.md` that load only for matching files
  (Python, Markdown, Vimwiki, shell, Vim script).
  Both are copies of `claude/` in [jfishe/dotfiles].
  Edit them there, then copy them here.
- **WSL** --- `.wslconfig`
  (GUI app support everywhere;
  mirrored networking + loopback only on the `home` profile)
- **uv** --- global `uv.toml`
  (`exclude-newer = "7 days"`,
  to avoid pulling in packages published very recently;
  see [Updating](#updating))

## Windows Packages (winget)

`.chezmoidata/packages.yaml` lists [winget][1] package IDs,
installed via a `run_onchange_` script
`.chezmoiscripts/run_onchange_before_00-install-packages.ps1.tmpl`)
`chezmoi apply` keeps them in sync.
Installs use `--scope user` (no elevation) unless a package overrides `scope`.
Already-installed packages are skipped.
Packages can be restricted to a profile via a `profiles: [...]` list;
omit it to install everywhere.
[Winget][1] "answer files"
(silent-install config for packages like Git)
live as `.ini` files under `winget/`
(excluded from application via `.chezmoiignore`)
and are referenced by name from `packages.yaml`.
Editing `packages.yaml` re-triggers the install script on the next
`chezmoi apply`; this is install-only and never uninstalls a package removed
from the list.
Installs take the newest release at least 7 days old
(see [Updating](#updating)).

## uv Tools and Pixi Global Packages

`.chezmoidata/tools.yaml` lists the [uv tools] (`uvTools`)
and [Pixi] global packages (`pixiGlobal`)
that `.chezmoiscripts/run_onchange_after_30-install-tools.ps1.tmpl` installs on
`chezmoi apply`.
A uv tool can list extra packages for its environment with `with: [...]`,
and any entry can be restricted to a profile via `profiles: [...]`.
Editing `tools.yaml` re-triggers the script on the next `chezmoi apply`;
like the winget list, this is install-only
and never uninstalls an entry removed from the list.
Installs take the newest release at least 7 days old
(see [Updating](#updating)).

## Updating

`Update-Dotfiles.ps1` (in the source directory, not applied) updates the winget
packages in `packages.yaml` for this profile, uv tools and pixi global
environments, skipping releases younger than 7 days: most malicious or broken
releases are yanked within days.
Entries in `tools.yaml` that are not installed are reported, not installed.

```powershell
cd (chezmoi source-path)
./Update-Dotfiles.ps1
$env:COOLDOWN_DAYS = 0; ./Update-Dotfiles.ps1  # newest, e.g., for an urgent fix
Remove-Item Env:COOLDOWN_DAYS
```

| Source                  | Cool down                                       |
| ----------------------- | ----------------------------------------------- |
| winget (incl. uv, pixi) | Manifest in [microsoft/winget-pkgs] 7+ days old |
| uv tools                | `exclude-newer` in `AppData/Roaming/uv/uv.toml` |
| pixi global packages    | `exclude-newer = "7d"` in the global manifest   |
| prek hooks              | `cooldown_days` in `prek.toml`                  |

- The `WingetCooldown` module (`WingetCooldown.psd1`) does the winget check.
  `chezmoi apply` sets the pixi cutoff. prek's config is
  `AppData/Roaming/prek/prek.toml`.

- The winget check uses the GitHub API: 60 requests/hour unauthenticated,
  one or more per package with a newer release.
  Set `$env:GITHUB_TOKEN` or `gh auth login` to raise the limit.

- `COOLDOWN_DAYS=0` does not stick: the pixi manifest goes back to 7 days.

- Narrower overrides for one package:

  ```powershell
  winget upgrade --id <id> --exact
  uv tool upgrade ruff --exclude-newer-package ruff=2026-12-04
  pixi global exclude-newer exempt <package>
  ```

## Git for Windows

[Git for Windows silent or unattended installation] allows changes from the
default options, supported by [winget][1].

[ElateralLtd git commit template] provides a template,
which was updated per [Conventional Commits].

### SSL Error

- [github: server certificate verification failed]
  - `server certificate verification failed. CAfile: none CRLfile: none`
  - `SSL certificate problem: unable to get local issuer certificate`
- [How to fix ssl certificate problem unable to get local issuer certificate Git error]

```bash
openssl s_client -showcerts -servername github.com -connect github.com:443 \
  </dev/null 2>/dev/null |
  sed -n -e '/BEGIN\ CERTIFICATE/,/END\ CERTIFICATE/ p'  > github-com.pem
# On Linux
cat github-com.pem | sudo tee -a /etc/ssl/certs/ca-certificates.crt
# On windows C:\Program Files\Git\mingw64\ssl\certs\ or some variant.
cat github-com.pem | tee -a /mingw64/etc/ssl/certs/ca-bundle.crt
```

### Pixi and conda-forge

[Pixi] supports [conda-forge] packages without activating an environment,
like [Miniforge].

```powershell
# powershell -ExecutionPolicy Bypass
# Invoke-RestMethod -UseBasicParsing https://pixi.sh/install.ps1 | Invoke-Expression

# pixi global install starship
```

`chezmoi apply` installs the global packages in `.chezmoidata/tools.yaml`,
including `nodejs` and `perl` for the [Vim Dependencies](#vim-dependencies)
(see [uv Tools and Pixi Global Packages](#uv-tools-and-pixi-global-packages)).

## Vim Configuration

`chezmoi apply` clones and links [Vim configuration] automatically:

- `run_onchange_before_10-clone-repos.ps1.tmpl` clones the repo
  (with submodules)
  to `$env:LOCALAPPDATA\vimfiles`, as listed in `.chezmoidata/repos.yaml`.
  It is guarded to do nothing if that path already exists, and will never reset,
  re-clone, or otherwise touch an existing checkout --- important
  since submodules there may have locally-modified/unpushed commits.
- `symlink_dot_vim.tmpl` and `symlink_vimfiles.tmpl` link `~/.vim`
  and `~/vimfiles` to `$env:LOCALAPPDATA\vimfiles\vimfiles`,
  self-healing on every `chezmoi apply`.
- Submodule updates remain a manual `git` operation performed directly inside
  `$env:LOCALAPPDATA\vimfiles` --- chezmoi only handles the initial clone.
- Helptags (`vim -c 'packloadall | helptags ALL | qa'`) are not generated
  automatically; run that manually once both `vim` and the vimfiles clone are in
  place.

The `vimfiles` repo's own `Install-Vimfiles.ps1 -Clone`/`-Link` are superseded
by the above for this setup.

## Pandoc Settings

`run_onchange_before_10-clone-repos.ps1.tmpl` also clones [pandoc_settings]
(templates, filters, CSL and CSS)
to `$env:APPDATA\pandoc`, pandoc's user data directory, on every profile.
Like the vimfiles clone, it does nothing if that path already exists.
Updates are a manual `git pull` inside `$env:APPDATA\pandoc`.

## Cloned Repositories

`.chezmoidata/repos.yaml` lists the git repositories
that `run_onchange_before_10-clone-repos.ps1.tmpl` clones on `chezmoi apply`
(URL, destination path, optional `-c` settings, submodules and profiles).
A repo is cloned only if its path does not exist yet,
so the script can safely re-run whenever the list changes.
To add a repo, append an entry there.

## Vim Dependencies

[Vim configuration] depends on [junegunn fzf.vim].

- [fzf] a general-purpose command-line fuzzy finder
  and an interactive terminal toolkit
- [bat] for syntax-highlighted preview
- If [delta] is available, `GF?`,
  `Commits` and `BCommits` will use it to format `git diff` output.
- `Rg` requires [ripgrep (rg)]
- `Tags` and `Helptags` require Perl
- `Tags PREFIX` requires `readtags` command from [Universal Ctags]

[Conquer of Completion] does not depend on the python compiled with Vim
but does require `node.js`.

## KeePass2, KeeAgent and SSH

[KeeAgent] (for KeePass) on Bash on Windows / WSL provides a howto.
Git-bash only requires `export SSH_AUTH_SOCK=~/keeagent_msys.socket` in
`.bash_profile`, depending on the [KeeAgent] settings in [KeePass2].

## License

MIT --- see [LICENSE.txt].

[chezmoi]: https://www.chezmoi.io/
[winget]: https://github.com/microsoft/winget-cli/issues/3498
[KeeAgent]: https://gist.github.com/strarsis/e533f4bca5ae158481bbe53185848d49
[starship]: https://starship.rs
[shell integration]: https://learn.microsoft.com/en-us/windows/terminal/tutorials/shell-integration
[1]: https://learn.microsoft.com/en-us/windows/package-manager/winget/
[Git for Windows silent or unattended installation]: https://gitforwindows.org/silent-or-unattended-installation.html
[ElateralLtd git commit template]: https://github.com/ElateralLtd/git-commit-template
[Conventional Commits]: https://www.conventionalcommits.org/en/v1.0.0/
[github: server certificate verification failed]: https://stackoverflow.com/questions/35821245/github-server-certificate-verification-failed
[How to fix ssl certificate problem unable to get local issuer certificate Git error]: https://komodor.com/learn/how-to-fix-ssl-certificate-problem-unable-to-get-local-issuer-certificate-git-error/
[Pixi]: https://pixi.prefix.dev/latest/
[uv tools]: https://docs.astral.sh/uv/guides/tools/
[conda-forge]: https://conda-forge.org/
[Miniforge]: https://docs.conda.io/projects/conda
[Vim configuration]: https://github.com/jfishe/vimfiles
[pandoc_settings]: https://github.com/jfishe/pandoc_settings
[junegunn fzf.vim]: https://github.com/junegunn/fzf.vim
[fzf]: https://github.com/junegunn/fzf
[bat]: https://github.com/sharkdp/bat
[delta]: https://github.com/dandavison/delta
[ripgrep (rg)]: https://github.com/BurntSushi/ripgrep
[Universal Ctags]: https://ctags.io/
[Conquer of Completion]: https://github.com/neoclide/coc.nvim
[KeePass2]: https://keepass.info/
[LICENSE.txt]: LICENSE.txt
[jfishe/dotfiles]: https://github.com/jfishe/dotfiles
[microsoft/winget-pkgs]: https://github.com/microsoft/winget-pkgs
