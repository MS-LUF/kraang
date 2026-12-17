function Sync-KraangSource {
    <#
    .SYNOPSIS
        Syncs raw documentation and generated pages from the configured sources.

    .DESCRIPTION
        PowerShell port of upstream cerebro-local's sync-raw.sh. Uses the
        GitHub git trees API to compare blob SHAs against the per-area state
        file - byte-level exact match, no false positives.

        To avoid API tree truncation on very large repositories, the
        configured PathPrefix subtree is resolved first (one non-recursive
        call per path segment), then only that subtree is listed
        recursively. An optional IncludePattern (regex on paths relative to
        PathPrefix) narrows the area.

        Each area is pinned to the branch's current commit, resolved once:
        the tree listing and all downloads read that same snapshot, and the
        report records it. Changed and new files are downloaded into
        <RawRoot>/<area>/; files removed upstream are deleted, along with
        the folders they leave empty.

        A report is written to pending-changes.md at the repository root
        (appended to on a dry run). For each area it lists the changes and
        the wiki pages to review: pages citing a changed or removed file, or
        a folder with changes.

        Transient HTTP failures (network errors, 429, 5xx) are retried with
        backoff. When an area still fails, its completed downloads are kept
        in its state and the next areas are synced: the failure is returned
        as a result with Status 'failed' and an Error message, not thrown.
        Configuration errors (unknown area, config file containing code)
        are thrown before any network call.

        Sources have a Type (backlog KB-4): GitHub (default, described
        above), Folder (a local folder, SHA-256 per file), PlatyPS (Markdown
        help generated from a module's comment-based help), and Structured
        (.psd1 records validated against a schema; one wiki page generated
        per record, nothing written while any record is invalid). Private
        sources are declared in kraang.private.config.psd1 at the root of
        the private repository and write only there, report included.

        Set KRAANG_GITHUB_TOKEN to raise the GitHub API rate limit (60
        requests/hour unauthenticated, 5000 with a token).

    .PARAMETER ServiceArea
        Service area key from the Sources table of kraang.config.psd1 or of the
        private configuration.

    .PARAMETER All
        Syncs every configured service area, in name order.

    .PARAMETER DryRun
        Reports changes without downloading, deleting, or updating state.

    .PARAMETER RepoRoot
        Repository root (raw files, state, wiki, report). Defaults to the
        repository the module is loaded from.

    .PARAMETER ConfigPath
        Configuration file. Defaults to kraang.config.psd1 under RepoRoot.

    .OUTPUTS
        [pscustomobject] Kraang.SyncResult, one per area: Area, Added,
        Changed, Removed, WikiPages, Status (ok | failed), Error.

    .EXAMPLE
        Sync-KraangSource -ServiceArea entra -DryRun

        Previews the changes of one area in pending-changes.md.

    .EXAMPLE
        Sync-KraangSource -All | Where-Object Status -eq 'failed'

        Syncs every area and lists the ones that failed.
    #>
    [CmdletBinding(DefaultParameterSetName = 'Single')]
    [OutputType([pscustomobject])]
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSAvoidUsingWriteHost', '',
        Justification = 'Colored console progress output is intentional for the interactive sync.')]
    param(
        [Parameter(Mandatory = $true, Position = 0, ParameterSetName = 'Single')]
        [ValidateNotNullOrEmpty()]
        [string]$ServiceArea,

        [Parameter(Mandatory = $true, ParameterSetName = 'All')]
        [switch]$All,

        [switch]$DryRun,

        [ValidateNotNullOrEmpty()]
        [string]$RepoRoot = $script:KraangRepoRoot,

        [ValidateNotNullOrEmpty()]
        [string]$ConfigPath
    )

    $RepoRoot = [System.IO.Path]::GetFullPath($RepoRoot)
    if (-not $ConfigPath) { $ConfigPath = Join-Path $RepoRoot 'kraang.config.psd1' }
    $config = Get-KraangConfig -Path $ConfigPath
    $table = Get-KraangSyncArea -RepoRoot $RepoRoot -Config $config

    if ($All) {
        $areas = [string[]]@($table.Keys)
        [Array]::Sort($areas, [StringComparer]::Ordinal)
    }
    else {
        if (-not $table.ContainsKey($ServiceArea)) {
            $known = [string[]]@($table.Keys)
            [Array]::Sort($known, [StringComparer]::Ordinal)
            throw "Unknown service area '$ServiceArea'. Configured areas: $($known -join ', ')"
        }
        $areas = @($ServiceArea)
    }

    # Windows PowerShell 5.1 defaults to TLS 1.0, which GitHub rejects.
    if ($PSVersionTable.PSVersion.Major -lt 6) {
        [Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
    }
    # Invoke-WebRequest renders a progress bar per call; on Windows
    # PowerShell 5.1 this dominates download time across thousands of files.
    # Scoped to this call and the helpers it runs.
    $ProgressPreference = 'SilentlyContinue'

    # One report per repository: private areas report into the private
    # repository, never into this one.
    foreach ($reportPath in @($areas | ForEach-Object { $table[$_].ReportPath } | Select-Object -Unique)) {
        if (-not $DryRun -and (Test-Path -LiteralPath $reportPath)) { Remove-Item -LiteralPath $reportPath -Force }
        if (Test-Path -LiteralPath $reportPath) { Add-ReportText -Path $reportPath -Line @('', '---', '') }
        else { Add-ReportText -Path $reportPath -Line @('# Pending changes', '') }
    }

    # Wiki references, read once per wiki, let the report list the pages
    # each change affects. A wiki problem must not block a sync: warn, go on.
    $references = @{}
    foreach ($area in $areas) {
        $key = [string]$table[$area].WikiRoot
        if ($references.ContainsKey($key)) { continue }
        $references[$key] = @()
        try {
            $references[$key] = @(Get-KraangWikiReference -RepoRoot $RepoRoot -Config $table[$area].ReferenceConfig)
        }
        catch {
            Write-Warning "Wiki references could not be read; the report will not list affected pages: $($_.Exception.Message)"
        }
    }

    # One failing area (network error, bad PathPrefix, invalid record) must
    # not prevent the others from syncing: record the failure and continue.
    foreach ($area in $areas) {
        $entry = $table[$area]
        try {
            $type = 'GitHub'
            if ($entry.Source.ContainsKey('Type') -and $entry.Source.Type) { $type = [string]$entry.Source.Type }
            if ($type -eq 'Structured') {
                Sync-KraangStructuredArea -Name $area -Source $entry.Source -Schemas $entry.Schemas -OwnerRoot $entry.OwnerRoot `
                    -WikiRoot $entry.WikiRoot -StateRoot $entry.StateRoot -ReportPath $entry.ReportPath -DryRun:$DryRun
            }
            else {
                Sync-ServiceArea -Name $area -Source $entry.Source -OwnerRoot $entry.OwnerRoot -RawRoot $entry.RawRoot `
                    -StateRoot $entry.StateRoot -ReportPath $entry.ReportPath `
                    -WikiReference $references[[string]$entry.WikiRoot] -DryRun:$DryRun
            }
        }
        catch {
            $message = $_.Exception.Message
            Write-Host "   FAILED: $message" -ForegroundColor Red
            Add-ReportText -Path $entry.ReportPath -Line @("## $area", '', "- FAILED: $message", '')
            $failed = [pscustomobject]@{
                Area = $area; Added = $null; Changed = $null; Removed = $null; WikiPages = $null
                Status = 'failed'; Error = $message
            }
            $failed.PSObject.TypeNames.Insert(0, 'Kraang.SyncResult')
            $failed
        }
    }
}
