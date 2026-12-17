#Requires -Version 5.1
<#
.SYNOPSIS
    Publishes the wiki to the branch the Azure DevOps code wiki points at.

.DESCRIPTION
    Builds the published wiki with Publish-KraangWiki (module Kraang):
    qmd:// citations rewritten to Microsoft Learn or GitHub URLs, wiki links
    rewritten to relative Markdown links (decision #5). The result replaces
    the content of the publish branch (default: wiki), checked out in a
    temporary git worktree, so the working tree of this repository is never
    touched. The source pages keep their qmd:// form.

    Without -Push the script only previews: it lists the files that would
    change and discards the worktree. With -Push it commits
    ("wiki: publish from <commit>") and pushes to the remote branch. Nothing
    is committed when the published content is unchanged.

    Publishing fails before any write when the wiki check reports an error
    (including the public/private guard) or a citation has no public URL.
    The pipeline runs this script with -Push on every push to main.

.PARAMETER Branch
    Publish branch. Defaults to wiki.

.PARAMETER Remote
    Git remote. Defaults to origin.

.PARAMETER Push
    Commits and pushes the published wiki. Without it, the script previews.

.PARAMETER OutputPath
    Writes the published wiki to this folder instead (no git operation),
    for review.

.EXAMPLE
    ./scripts/Publish-KraangWiki.ps1

    Previews the changes the next publish would make to the wiki branch.

.EXAMPLE
    ./scripts/Publish-KraangWiki.ps1 -Push

.EXAMPLE
    ./scripts/Publish-KraangWiki.ps1 -OutputPath $env:TEMP\kraang-wiki
#>
[CmdletBinding()]
[Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSAvoidUsingWriteHost', '',
    Justification = 'Colored console summary is intentional for this interactive publish CLI.')]
param(
    [ValidateNotNullOrEmpty()]
    [string]$Branch = 'wiki',

    [ValidateNotNullOrEmpty()]
    [string]$Remote = 'origin',

    [switch]$Push,

    [string]$OutputPath
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

Import-Module (Join-Path $PSScriptRoot 'Kraang\Kraang.psd1') -Force
$repoRoot = Split-Path $PSScriptRoot -Parent

if ($OutputPath) {
    Publish-KraangWiki -OutputPath $OutputPath -RepoRoot $repoRoot
    return
}

function Invoke-Git {
    # Runs git and returns its output lines. git writes progress to stderr:
    # under 5.1 with ErrorActionPreference Stop, 2>&1 would make every such
    # line terminating, so the preference is relaxed around the call.
    param(
        [Parameter(Mandatory = $true)][string]$WorkingDirectory,
        [Parameter(Mandatory = $true)][string[]]$Arguments
    )
    $previous = $ErrorActionPreference
    $ErrorActionPreference = 'Continue'
    try { $output = @(& git -C $WorkingDirectory @Arguments 2>&1 | ForEach-Object { "$_" }) }
    finally { $ErrorActionPreference = $previous }
    if ($LASTEXITCODE -ne 0) {
        throw "git $($Arguments -join ' ') failed (exit code $LASTEXITCODE): $($output -join ' ')"
    }
    return $output
}

# @() keeps a one-line result an array: indexing a bare string would
# return its first character.
$sourceCommit = @(Invoke-Git -WorkingDirectory $repoRoot -Arguments @('rev-parse', '--short', 'HEAD'))[0]
if (@(Invoke-Git -WorkingDirectory $repoRoot -Arguments @('status', '--porcelain', '--', 'wiki')).Count -gt 0) {
    Write-Warning "wiki/ has uncommitted changes: the published wiki will include them, but its commit message names $sourceCommit."
}

# A cancelled run (e.g. on a self-hosted agent) can leave a stale worktree
# registration behind; drop it before adding a new one.
Invoke-Git -WorkingDirectory $repoRoot -Arguments @('worktree', 'prune') | Out-Null
Invoke-Git -WorkingDirectory $repoRoot -Arguments @('fetch', $Remote, $Branch) | Out-Null
$worktree = Join-Path ([System.IO.Path]::GetTempPath()) ("kraang-wiki-" + [guid]::NewGuid().ToString('N'))
Invoke-Git -WorkingDirectory $repoRoot -Arguments @('worktree', 'add', '--detach', $worktree, "$Remote/$Branch") | Out-Null
try {
    $summary = Publish-KraangWiki -OutputPath $worktree -RepoRoot $repoRoot
    Write-Host ("Built {0} pages: {1} citations and {2} links rewritten." -f $summary.Pages, $summary.Citations, $summary.Links)

    Invoke-Git -WorkingDirectory $worktree -Arguments @('add', '--all') | Out-Null
    $changes = @(Invoke-Git -WorkingDirectory $worktree -Arguments @('status', '--porcelain'))
    if ($changes.Count -eq 0) {
        Write-Host "The $Branch branch is already up to date." -ForegroundColor Green
        return
    }
    Write-Host "$($changes.Count) file(s) change on $Remote/${Branch}:"
    $changes | Select-Object -First 40 | ForEach-Object { Write-Host "  $_" }
    if ($changes.Count -gt 40) { Write-Host "  ... and $($changes.Count - 40) more" }

    if (-not $Push) {
        Write-Host 'Preview only: run with -Push to commit and push.' -ForegroundColor Yellow
        return
    }
    Invoke-Git -WorkingDirectory $worktree -Arguments @('commit', '--quiet', '-m', "wiki: publish from $sourceCommit") | Out-Null
    Invoke-Git -WorkingDirectory $worktree -Arguments @('push', '--quiet', $Remote, "HEAD:refs/heads/$Branch") | Out-Null
    Write-Host "Published to $Remote/$Branch." -ForegroundColor Green
}
finally {
    Invoke-Git -WorkingDirectory $repoRoot -Arguments @('worktree', 'remove', '--force', $worktree) | Out-Null
}
