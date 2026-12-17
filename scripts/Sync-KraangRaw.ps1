#Requires -Version 5.1
<#
.SYNOPSIS
    Syncs raw documentation from upstream MicrosoftDocs GitHub repositories.

.DESCRIPTION
    Entry point over Sync-KraangSource (module Kraang): compares upstream
    blob SHAs with the per-area state in .kraang/state/, downloads new and
    changed files into raw/articles/<service-area>/, deletes files removed
    upstream, and writes pending-changes.md at the repository root, with
    the wiki pages to review. See Get-Help Sync-KraangSource -Full.

    Prints a summary table and fails (exit code 1 under -File) when any
    area failed; completed downloads are kept, so a re-run resumes.

    Authentication: set the KRAANG_GITHUB_TOKEN environment variable to raise
    the GitHub API rate limit (60 req/h unauthenticated, 5000 with a token).

.PARAMETER ServiceArea
    Service area key from kraang.config.psd1 (Sources table).

.PARAMETER All
    Syncs every configured area.

.PARAMETER DryRun
    Report changes without downloading, deleting, or updating state.

.PARAMETER ConfigPath
    Path to the configuration file. Defaults to kraang.config.psd1 at the
    repository root.

.EXAMPLE
    ./scripts/Sync-KraangRaw.ps1 entra -DryRun

.EXAMPLE
    ./scripts/Sync-KraangRaw.ps1 -All
#>
[CmdletBinding()]
[Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSAvoidUsingWriteHost', '',
    Justification = 'Colored console summary is intentional for this interactive sync CLI.')]
param(
    [Parameter(Mandatory = $true, Position = 0, ParameterSetName = 'Single')]
    [ValidateNotNullOrEmpty()]
    [string]$ServiceArea,

    [Parameter(Mandatory = $true, ParameterSetName = 'All')]
    [switch]$All,

    [switch]$DryRun,

    [string]$ConfigPath
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

Import-Module (Join-Path $PSScriptRoot 'Kraang\Kraang.psd1') -Force

$parameters = @{ RepoRoot = (Split-Path $PSScriptRoot -Parent); DryRun = $DryRun }
if ($All) { $parameters['All'] = $true }
else { $parameters['ServiceArea'] = $ServiceArea }
if ($ConfigPath) { $parameters['ConfigPath'] = $ConfigPath }

$results = @(Sync-KraangSource @parameters)

Write-Host ''
$results | Format-Table Area, Added, Changed, Removed, WikiPages, Status -AutoSize | Out-Host
$failures = @($results | Where-Object { $_.Status -eq 'failed' } | ForEach-Object { $_.Area })
if ($failures.Count -gt 0) {
    throw ("Sync failed for {0} area(s): {1}. Completed downloads were saved to the state; re-run to resume. See pending-changes.md." -f
        $failures.Count, ($failures -join ', '))
}
if ($DryRun) {
    Write-Host 'Dry run - no files downloaded, state unchanged. See pending-changes.md.' -ForegroundColor Yellow
}
else {
    Write-Host 'Sync complete. Review pending-changes.md, then re-ingest changed areas.' -ForegroundColor Green
}
