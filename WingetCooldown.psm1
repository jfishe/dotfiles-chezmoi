#Requires -Version 5.1
# WingetCooldown: version, GUID and exports are in WingetCooldown.psd1.
#
# Release cooldown for winget: pick the newest package version whose manifest
# reached microsoft/winget-pkgs at least COOLDOWN_DAYS (default 7) days ago.
# Most malicious or broken releases are pulled within days.
#
# Used by .chezmoiscripts/run_onchange_before_00-install-packages.ps1.tmpl and
# Update-Dotfiles.ps1. Source-only (see .chezmoiignore).
#
#   $env:COOLDOWN_DAYS = 0      newest release (e.g. urgent fix)
#   $env:GITHUB_TOKEN = '...'   raises the GitHub API limit from 60 to 5000
#                               requests/hour (`gh auth token` is tried too)

Set-StrictMode -Version Latest

$script:GitHubHeaders = $null

<#
.SYNOPSIS
Release cooldown in days from $env:COOLDOWN_DAYS.

.DESCRIPTION
Returns $env:COOLDOWN_DAYS as an integer, or 7 when it is unset or empty.
0 means no cooldown (take the newest release).

.OUTPUTS
System.Int32

.EXAMPLE
$env:COOLDOWN_DAYS = 3; Get-CooldownDays
3
#>
function Get-CooldownDays {
    [CmdletBinding()]
    param()
    if ([string]::IsNullOrWhiteSpace($env:COOLDOWN_DAYS)) { return 7 }
    $days = 0
    if (-not [int]::TryParse($env:COOLDOWN_DAYS, [ref]$days) -or $days -lt 0) {
        throw "COOLDOWN_DAYS must be a non-negative integer, got '$env:COOLDOWN_DAYS'"
    }
    return $days
}

function Get-GitHubHeader {
    if ($null -ne $script:GitHubHeaders) { return $script:GitHubHeaders }
    $headers = @{
        'User-Agent'           = 'winget-cooldown'
        'Accept'               = 'application/vnd.github+json'
        'X-GitHub-Api-Version' = '2022-11-28'
    }
    $token = $env:GITHUB_TOKEN
    if ([string]::IsNullOrWhiteSpace($token) -and (Get-Command gh -ErrorAction SilentlyContinue)) {
        $token = & gh auth token 2>$null
        if ($LASTEXITCODE -ne 0) { $token = $null }
    }
    if (-not [string]::IsNullOrWhiteSpace($token)) {
        $headers['Authorization'] = "Bearer $($token.Trim())"
    }
    $script:GitHubHeaders = $headers
    return $headers
}

# Versions available from the winget source, newest first.
function Get-WingetVersionList {
    [CmdletBinding()]
    param([Parameter(Mandatory)][string]$Id)
    $lines = & winget show --id $Id --exact --source winget --versions `
        --accept-source-agreements --disable-interactivity 2>$null
    if ($LASTEXITCODE -ne 0) { throw "winget show --versions failed for $Id (exit $LASTEXITCODE)" }
    $seenSeparator = $false
    foreach ($line in $lines) {
        $line = "$line".Trim()
        if (-not $seenSeparator) {
            if ($line -match '^-{3,}$') { $seenSeparator = $true }
            continue
        }
        if ($line) { $line }
    }
}

# Date of the newest commit touching <Id>/<Version> in microsoft/winget-pkgs,
# or $null when that path has no commits. The newest commit is at or after
# the merge date, so the cooldown errs toward waiting longer.
function Get-WingetManifestDate {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][string]$Id,
        [Parameter(Mandatory)][string]$Version
    )
    $path = 'manifests/{0}/{1}/{2}' -f $Id.Substring(0, 1).ToLowerInvariant(),
        ($Id -replace '\.', '/'), $Version
    $uri = 'https://api.github.com/repos/microsoft/winget-pkgs/commits?per_page=1&path=' +
        [uri]::EscapeDataString($path)
    try {
        $commits = @(Invoke-RestMethod -Uri $uri -Headers (Get-GitHubHeader) -UseBasicParsing)
    } catch {
        $status = $null
        if ($_.Exception.PSObject.Properties['Response'] -and $_.Exception.Response) {
            $status = [int]$_.Exception.Response.StatusCode
        }
        if ($status -eq 403 -or $status -eq 429) {
            throw ("GitHub API rate limit reached while checking $Id $Version. " +
                'Set $env:GITHUB_TOKEN (or `gh auth login`) and retry.')
        }
        throw
    }
    if ($commits.Count -eq 0) { return $null }
    $date = $commits[0].commit.committer.date
    if ($date -isnot [datetime]) {
        $date = [datetime]::Parse($date, [Globalization.CultureInfo]::InvariantCulture,
            [Globalization.DateTimeStyles]::RoundtripKind)
    }
    return $date.ToUniversalTime()
}

function Test-SameVersion {
    param([string]$A, [string]$B)
    if ($A -eq $B) { return $true }
    $va = $null; $vb = $null
    if ([version]::TryParse($A, [ref]$va) -and [version]::TryParse($B, [ref]$vb)) {
        # Treat 1.2 and 1.2.0 as the same version.
        $na = [version]::new($va.Major, $va.Minor, [math]::Max($va.Build, 0), [math]::Max($va.Revision, 0))
        $nb = [version]::new($vb.Major, $vb.Minor, [math]::Max($vb.Build, 0), [math]::Max($vb.Revision, 0))
        return $na -eq $nb
    }
    return $false
}

<#
.SYNOPSIS
Newest version of a winget package older than the cooldown, or $null.

.DESCRIPTION
Walks the versions in the winget source newest first. A version is old
enough when the newest commit touching its manifest directory in
microsoft/winget-pkgs is at least Days old; that commit is at or after the
merge, so the check errs toward waiting longer.

Stops at InstalledVersion, so $null also means "nothing newer than what is
installed is old enough".

.PARAMETER Id
The winget package identifier, matched exactly in the winget source.

.PARAMETER Days
Minimum age in days. Defaults to Get-CooldownDays. 0 returns the newest
version without calling the GitHub API.

.PARAMETER InstalledVersion
The installed version. Versions at or below it are not considered.

.OUTPUTS
System.String. The version, or $null when none qualifies.

.EXAMPLE
Get-WingetCooldownVersion -Id sharkdp.bat

.EXAMPLE
Get-WingetCooldownVersion -Id astral-sh.uv -InstalledVersion 0.13.9 -Verbose
#>
function Get-WingetCooldownVersion {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][string]$Id,
        [int]$Days = (Get-CooldownDays),
        [string]$InstalledVersion
    )
    $versions = @(Get-WingetVersionList -Id $Id)
    if ($versions.Count -eq 0) { throw "No versions of $Id found in the winget source" }
    $cutoff = [datetime]::UtcNow.AddDays(-$Days)
    $unknown = 0
    foreach ($version in $versions) {
        if ($InstalledVersion -and (Test-SameVersion $version $InstalledVersion)) { return $null }
        if ($Days -eq 0) { return $version }
        $date = Get-WingetManifestDate -Id $Id -Version $version
        if ($null -eq $date) {
            # Manifest path does not follow <Publisher>/<Name>/<Version>.
            $unknown++
            if ($unknown -ge 3) {
                Write-Warning "${Id}: no manifest history in microsoft/winget-pkgs; giving up"
                return $null
            }
            continue
        }
        Write-Verbose "$Id $version manifest updated $($date.ToString('u'))"
        if ($date -le $cutoff) { return $version }
    }
    return $null
}

<#
.SYNOPSIS
Installed winget-source packages and their versions.

.DESCRIPTION
Runs `winget export --include-versions` to a temporary file and reads it,
which avoids parsing the tables `winget list` prints.

.OUTPUTS
System.Collections.Hashtable. PackageIdentifier -> Version (keys are
case-insensitive).

.EXAMPLE
(Get-WingetInstalledVersions)['astral-sh.uv']
#>
function Get-WingetInstalledVersions {
    [CmdletBinding()]
    param()
    $file = Join-Path ([IO.Path]::GetTempPath()) ("winget-export-{0}.json" -f [guid]::NewGuid())
    try {
        & winget export --output $file --include-versions --source winget `
            --accept-source-agreements --disable-interactivity *> $null
        if (-not (Test-Path -LiteralPath $file)) {
            throw "winget export failed (exit $LASTEXITCODE)"
        }
        $export = Get-Content -LiteralPath $file -Raw | ConvertFrom-Json
        $installed = @{}
        foreach ($source in $export.Sources) {
            foreach ($pkg in $source.Packages) {
                $installed[$pkg.PackageIdentifier] = $pkg.Version
            }
        }
        return $installed
    } finally {
        Remove-Item -LiteralPath $file -ErrorAction SilentlyContinue
    }
}

Export-ModuleMember -Function Get-CooldownDays, Get-WingetCooldownVersion, Get-WingetInstalledVersions
