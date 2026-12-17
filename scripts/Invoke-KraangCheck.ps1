#Requires -Version 5.1
<#
.SYNOPSIS
    Runs the Kraang quality gates: PSScriptAnalyzer, Pester, the wiki check,
    and the sources check.

.DESCRIPTION
    Single entry point for the project gates, used locally and by the CI
    pipelines. Run it under both Windows PowerShell 5.1 and
    PowerShell 7 (AGENTS.md, Testing instructions):

      1. PSScriptAnalyzer on scripts/, Tests/, and tools/ when present.
      2. Pester on Tests/.
      3. Test-KraangWiki on the wiki: frontmatter, citations, wiki links,
         and the public/private guard. Errors fail the gate; warnings
         (orphan pages) are reported only. When the private repository
         is cloned next to this one, its private-marker list applies.
      4. Test-KraangSource on the public and private source configuration:
         types, required keys, paths, structured records against their
         schema. Offline; nothing is written.

    Throws at the end when any gate fails, so `-File` invocations exit with
    code 1. Requires Pester 5.7+ and PSScriptAnalyzer.

.PARAMETER SkipAnalyzer
    Skips the PSScriptAnalyzer gate.

.PARAMETER SkipTests
    Skips the Pester gate.

.PARAMETER SkipWiki
    Skips the wiki check.

.PARAMETER SkipSources
    Skips the sources check.

.PARAMETER TestResultPath
    Writes Pester results to this path in NUnit XML format (for the
    PublishTestResults task in Azure Pipelines).

.PARAMETER MarkerPath
    Custom private-marker file for the wiki check (see Test-KraangWiki).

.EXAMPLE
    ./scripts/Invoke-KraangCheck.ps1

.EXAMPLE
    powershell.exe -NoProfile -File ./scripts/Invoke-KraangCheck.ps1 -SkipTests
#>
[CmdletBinding()]
[Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSAvoidUsingWriteHost', '',
    Justification = 'Colored console gate summary is intentional for this build entry point.')]
param(
    [switch]$SkipAnalyzer,
    [switch]$SkipTests,
    [switch]$SkipWiki,
    [switch]$SkipSources,
    [string]$TestResultPath,
    [string]$MarkerPath
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

$repoRoot = Split-Path $PSScriptRoot -Parent
$failures = @()
Write-Host ("Kraang gates on PowerShell {0} ({1})" -f $PSVersionTable.PSVersion, $PSVersionTable.PSEdition) -ForegroundColor Cyan

if (-not $SkipAnalyzer) {
    Write-Host "`n== PSScriptAnalyzer" -ForegroundColor Cyan
    Import-Module PSScriptAnalyzer
    $findings = @()
    foreach ($folder in @('scripts', 'Tests', 'tools')) {
        $folderPath = Join-Path $repoRoot $folder
        if (Test-Path -LiteralPath $folderPath) {
            $findings += @(Invoke-ScriptAnalyzer -Path $folderPath -Recurse -Severity Warning, Error)
        }
    }
    if ($findings.Count -gt 0) {
        $findings | Format-Table ScriptName, Line, Severity, RuleName, Message -AutoSize -Wrap | Out-Host
        $failures += "PSScriptAnalyzer: $($findings.Count) finding(s)"
    }
    else { Write-Host 'No findings.' -ForegroundColor Green }
}

if (-not $SkipTests) {
    Write-Host "`n== Pester" -ForegroundColor Cyan
    Import-Module Pester -MinimumVersion 5.7.0
    $configuration = New-PesterConfiguration
    $configuration.Run.Path = (Join-Path $repoRoot 'Tests')
    $configuration.Run.PassThru = $true
    $configuration.Output.Verbosity = 'Normal'
    if ($TestResultPath) {
        $configuration.TestResult.Enabled = $true
        $configuration.TestResult.OutputFormat = 'NUnitXml'
        $configuration.TestResult.OutputPath = $TestResultPath
    }
    # Strict mode is scope-inherited: run the tests in a child scope without
    # it, so the suite behaves exactly as with a plain Invoke-Pester.
    $result = & { Set-StrictMode -Off; Invoke-Pester -Configuration $configuration }
    if ($result.FailedCount -gt 0 -or $result.Result -ne 'Passed') {
        $failures += "Pester: $($result.FailedCount) failed test(s), result '$($result.Result)'"
    }
}

if (-not $SkipWiki) {
    Write-Host "`n== Wiki check" -ForegroundColor Cyan
    Import-Module (Join-Path $PSScriptRoot 'Kraang\Kraang.psd1') -Force
    $wikiParameters = @{ RepoRoot = $repoRoot }
    if ($MarkerPath) { $wikiParameters['MarkerPath'] = $MarkerPath }
    $wikiFindings = @(Test-KraangWiki @wikiParameters)
    $errors = @($wikiFindings | Where-Object { $_.Severity -eq 'Error' })
    if ($wikiFindings.Count -gt 0) {
        $wikiFindings | Sort-Object Severity, Page, Line | Format-Table Severity, Rule, Page, Line, Message -AutoSize -Wrap | Out-Host
    }
    if ($errors.Count -gt 0) { $failures += "Wiki: $($errors.Count) error(s)" }
    else { Write-Host ("No errors ({0} warning(s))." -f ($wikiFindings.Count - $errors.Count)) -ForegroundColor Green }
}

if (-not $SkipSources) {
    Write-Host "`n== Sources check" -ForegroundColor Cyan
    Import-Module (Join-Path $PSScriptRoot 'Kraang\Kraang.psd1') -Force
    $sourceFindings = @(Test-KraangSource -RepoRoot $repoRoot)
    if ($sourceFindings.Count -gt 0) {
        $sourceFindings | Format-Table Area, Private, Message -AutoSize -Wrap | Out-Host
        $failures += "Sources: $($sourceFindings.Count) error(s)"
    }
    else { Write-Host 'No errors.' -ForegroundColor Green }
}

Write-Host ''
if ($failures.Count -gt 0) {
    throw ("Gates failed: " + ($failures -join '; '))
}
Write-Host 'All gates passed.' -ForegroundColor Green
