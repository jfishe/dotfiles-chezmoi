<#PSScriptInfo

.VERSION 1.1.0

.GUID fe23f6ee-90ce-4730-aafa-839929fe920c

.AUTHOR John D. Fisher

.COMPANYNAME

.COPYRIGHT Copyright (c) 2026 John D. Fisher

.TAGS chezmoi dotfiles winget uv pixi cooldown

.LICENSEURI https://github.com/jfishe/dotfiles-chezmoi/blob/main/LICENSE.txt

.PROJECTURI https://github.com/jfishe/dotfiles-chezmoi

.ICONURI

.EXTERNALMODULEDEPENDENCIES WingetCooldown

.REQUIREDSCRIPTS

.EXTERNALSCRIPTDEPENDENCIES

.RELEASENOTES
1.1.0 Report uv tools and pixi global packages listed in tools.yaml that are not
installed.

1.0.0 Initial release: winget, uv tool and pixi global updates with a
release cooldown.

.PRIVATEDATA

#>

#Requires -Version 5.1

<#
.SYNOPSIS
Update winget packages, uv tools and pixi global environments with a release
cooldown.

.DESCRIPTION
Updates the winget packages, uv tools and pixi global environments this
repository installs. Releases younger than COOLDOWN_DAYS (default 7) are
held back: most malicious or broken releases are yanked within days.

Only winget packages listed in .chezmoidata/packages.yaml for this profile
are upgraded, each to the newest version whose manifest in
microsoft/winget-pkgs is old enough (see WingetCooldown). uv tools use
exclude-newer from uv.toml; pixi global environments use exclude-newer in the
global manifest, which goes back to 7 days afterwards.

All installed uv tools and pixi global environments are updated, listed or
not. Those listed in .chezmoidata/tools.yaml for this profile but not
installed are reported with the command to install them.

.INPUTS
None.

.OUTPUTS
None. Progress is written to the host. Throws when any update fails.

.EXAMPLE
./Update-Dotfiles.ps1

.EXAMPLE
# Take the newest releases, e.g. for an urgent fix.
$env:COOLDOWN_DAYS = 0; ./Update-Dotfiles.ps1; Remove-Item Env:COOLDOWN_DAYS

.NOTES
Environment variables:

  COOLDOWN_DAYS  Days a release must age before it is taken (default 7;
                 0 = newest).
  GITHUB_TOKEN   Raises the GitHub API limit used by the winget check
                 (`gh auth token` is tried too).

Narrower overrides for one package:

  winget upgrade --id <id> --exact
  uv tool upgrade ruff --exclude-newer-package ruff=2026-12-04
  pixi global exclude-newer exempt <package>

.LINK
https://github.com/jfishe/dotfiles-chezmoi#updating
#>
[CmdletBinding()]
param()

$ErrorActionPreference = 'Stop'
Import-Module (Join-Path $PSScriptRoot 'WingetCooldown.psd1') -Force

$DefaultDays = 7
$days = Get-CooldownDays
$failures = [Collections.Generic.List[string]]::new()
$step = 0
function Write-Step([string]$Message) {
    $script:step++
    Write-Host "`n[$script:step/3] $Message" -ForegroundColor Cyan
}

# Entries of a .chezmoidata list that apply to this machine's profile.
function Select-ProfileEntry($Entries, [string]$ProfileName) {
    $Entries | Where-Object {
        -not $_.PSObject.Properties['profiles'] -or -not $_.profiles -or
        ($_.profiles -contains $ProfileName)
    }
}

Write-Host "Cooldown: $days days"

# ---------------------------------------------------------------------------
Write-Step 'Upgrading winget packages'
$data = & chezmoi data --format json | ConvertFrom-Json
if ($LASTEXITCODE -ne 0) { throw 'chezmoi data failed' }
$packages = @(Select-ProfileEntry $data.packages $data.profile)
$uvTools = @(Select-ProfileEntry $data.uvTools $data.profile)
$pixiGlobal = @(Select-ProfileEntry $data.pixiGlobal $data.profile)
$installed = Get-WingetInstalledVersions

foreach ($pkg in $packages) {
    $current = $installed[$pkg.id]
    if (-not $current) {
        Write-Host "==> $($pkg.id): not installed; run chezmoi apply"
        continue
    }
    try {
        $version = Get-WingetCooldownVersion -Id $pkg.id -Days $days -InstalledVersion $current
    } catch {
        Write-Warning "$($pkg.id): $_"
        $failures.Add($pkg.id)
        continue
    }
    if (-not $version) {
        Write-Host "==> $($pkg.id) $current is current"
        continue
    }
    Write-Host "==> $($pkg.id) $current -> $version"
    $scope = if ($pkg.PSObject.Properties['scope'] -and $pkg.scope) { $pkg.scope } else { 'user' }
    & winget upgrade --exact --id $pkg.id --version $version --source winget `
        --scope $scope --accept-package-agreements --accept-source-agreements `
        --disable-interactivity --silent
    if ($LASTEXITCODE -ne 0) {
        Write-Warning "winget upgrade exited $LASTEXITCODE for $($pkg.id)"
        $failures.Add($pkg.id)
    }
}

# winget may have just upgraded uv or pixi; pick up PATH from the registry.
$env:Path = @(
    [Environment]::GetEnvironmentVariable('Path', 'Machine')
    [Environment]::GetEnvironmentVariable('Path', 'User')
) -join ';'

# ---------------------------------------------------------------------------
Write-Step 'Upgrading uv tools'
if (Get-Command uv -ErrorAction SilentlyContinue) {
    # Tool lines are "<name> v<version>"; the others list executables.
    $installedTools = @(& uv tool list | ForEach-Object {
            if ($_ -match '^(\S+) v\d') { $Matches[1] }
        })
    if ($LASTEXITCODE -ne 0) { $failures.Add('uv tool list') }
    foreach ($tool in $uvTools) {
        if ($installedTools -contains $tool.name) { continue }
        $with = if ($tool.PSObject.Properties['with']) {
            -join ($tool.with | ForEach-Object { " --with $_" })
        }
        Write-Host "==> $($tool.name): not installed; run uv tool install $($tool.name)$with"
    }

    # uv.toml sets exclude-newer = "7 days"; override it for this run only.
    $oldExclude = $env:UV_EXCLUDE_NEWER
    if ($days -ne $DefaultDays) { $env:UV_EXCLUDE_NEWER = "$days days" }
    try {
        & uv tool upgrade --all
        if ($LASTEXITCODE -ne 0) { $failures.Add('uv tools') }
    } finally {
        $env:UV_EXCLUDE_NEWER = $oldExclude
    }
} else {
    Write-Warning 'uv not found'
}

# ---------------------------------------------------------------------------
Write-Step 'Updating pixi global environments'
if (Get-Command pixi -ErrorAction SilentlyContinue) {
    $json = & pixi global list --json | Out-String
    if ($LASTEXITCODE -ne 0) { $failures.Add('pixi global list') }
    $environments = $json | ConvertFrom-Json
    foreach ($pkg in $pixiGlobal) {
        if ($environments.name -contains $pkg.name) { continue }
        Write-Host "==> $($pkg.name): not installed; run pixi global install $($pkg.name)"
    }

    try {
        & pixi global exclude-newer set "${days}d" --no-sync
        if ($LASTEXITCODE -ne 0) { throw 'pixi global exclude-newer set failed' }
        & pixi global update
        if ($LASTEXITCODE -ne 0) { $failures.Add('pixi global') }
    } finally {
        # A one-off COOLDOWN_DAYS must not stick in the manifest.
        if ($days -ne $DefaultDays) {
            & pixi global exclude-newer set "${DefaultDays}d" --no-sync
        }
    }
} else {
    Write-Warning 'pixi not found'
}

if ($failures.Count -gt 0) {
    throw "Update failed for: $($failures -join ', ')"
}
Write-Host "`nDone." -ForegroundColor Green
