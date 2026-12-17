function Sync-KraangStructuredArea {
    <#
    .SYNOPSIS
        Generates the wiki pages of a Structured source; called by
        Sync-KraangSource.

    .DESCRIPTION
        Loads, validates, and renders the records under the source Path
        (Get-KraangStructuredPage), then writes one page per record into
        <WikiRoot>/<PageFolder>/<record name>.md.

        Nothing is written when any record is invalid: the area fails with
        the list of problems. The state file tracks the generated pages
        (path -> SHA-256), so pages of deleted records are removed and
        hand-written pages next to them are never touched. Returns the area
        result object; Added/Changed/Removed count pages.
    #>
    [CmdletBinding()]
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSAvoidUsingWriteHost', '',
        Justification = 'Colored console progress output is intentional for the interactive sync.')]
    param(
        [Parameter(Mandatory = $true)][string]$Name,
        [Parameter(Mandatory = $true)][hashtable]$Source,
        [Parameter(Mandatory = $true)][hashtable]$Schemas,
        [Parameter(Mandatory = $true)][string]$OwnerRoot,
        [Parameter(Mandatory = $true)][string]$WikiRoot,
        [Parameter(Mandatory = $true)][string]$StateRoot,
        [Parameter(Mandatory = $true)][string]$ReportPath,
        [switch]$DryRun
    )
    Write-Host "== $Name == (structured $($Source.Schema), $($Source.Path))" -ForegroundColor Cyan
    $generated = Get-KraangStructuredPage -Name $Name -Source $Source -Schemas $Schemas -OwnerRoot $OwnerRoot
    $problems = @($generated.Problems)
    if ($problems.Count -gt 0) {
        throw ("{0} problem(s) in the records, nothing generated: {1}" -f $problems.Count, ($problems -join '; '))
    }
    $pages = $generated.Pages
    $statePath = Join-Path $StateRoot "$Name.json"
    $state = Read-SyncState -Path $statePath
    $lockPath = Join-Path $StateRoot "$Name.lock.json"
    $lock = Read-SyncState -Path $lockPath
    $identity = @{ Type = 'Structured'; Path = $Source.Path; Schema = $Source.Schema }
    $sha = [System.Security.Cryptography.SHA256]::Create()
    $hashes = @{}
    foreach ($pagePath in $pages.Keys) {
        $bytes = [System.Text.Encoding]::UTF8.GetBytes($pages[$pagePath])
        $hashes[$pagePath] = (($sha.ComputeHash($bytes) | ForEach-Object { $_.ToString('x2') }) -join '')
    }
    $sha.Dispose()

    $added = New-Object System.Collections.Generic.List[string]
    $changed = New-Object System.Collections.Generic.List[string]
    $removed = New-Object System.Collections.Generic.List[string]
    foreach ($pagePath in $hashes.Keys) {
        if (-not $state.ContainsKey($pagePath)) { $added.Add($pagePath) }
        elseif ($state[$pagePath] -ne $hashes[$pagePath]) { $changed.Add($pagePath) }
    }
    foreach ($pagePath in $state.Keys) { if (-not $hashes.ContainsKey($pagePath)) { $removed.Add($pagePath) } }

    $result = [pscustomobject]@{
        Area = $Name; Added = $added.Count; Changed = $changed.Count; Removed = $removed.Count
        WikiPages = $hashes.Count; Status = 'ok'; Error = $null
    }
    $result.PSObject.TypeNames.Insert(0, 'Kraang.SyncResult')
    Write-Host ("   {0} records, {1} new, {2} changed, {3} removed pages" -f $hashes.Count, $added.Count, $changed.Count, $removed.Count)
    if (($added.Count + $changed.Count + $removed.Count) -eq 0) {
        if (-not $DryRun -and $lock['Status'] -ne 'complete') {
            Write-KraangSourceLock -Path $lockPath -Identity $identity -Files $state.Count -Status complete
        }
        return $result
    }

    $lines = @("## $Name", '', "Generated from: $($Source.Path) (schema $($Source.Schema))", '')
    foreach ($p in ($added | Sort-Object))   { $lines += "- added:   wiki/$p" }
    foreach ($p in ($changed | Sort-Object)) { $lines += "- changed: wiki/$p" }
    foreach ($p in ($removed | Sort-Object)) { $lines += "- removed: wiki/$p" }
    $lines += ''
    Add-ReportText -Path $ReportPath -Line $lines
    if ($DryRun) { return $result }

    $utf8 = New-Object System.Text.UTF8Encoding $false
    $completed = $false
    try {
        foreach ($pagePath in (@($added) + @($changed))) {
            $target = Join-Path $WikiRoot ($pagePath.Replace('/', '\'))
            $directory = Split-Path $target -Parent
            if (-not (Test-Path -LiteralPath $directory)) { New-Item -ItemType Directory -Path $directory -Force | Out-Null }
            [System.IO.File]::WriteAllText($target, $pages[$pagePath], $utf8)
            $state[$pagePath] = $hashes[$pagePath]
        }
        foreach ($pagePath in $removed) {
            $target = Join-Path $WikiRoot ($pagePath.Replace('/', '\'))
            if (Test-Path -LiteralPath $target) { Remove-Item -LiteralPath $target -Force }
            $state.Remove($pagePath)
        }
        $completed = $true
    }
    finally {
        Write-SyncState -Path $statePath -State $state
        $status = 'incomplete'
        if ($completed) { $status = 'complete' }
        Write-KraangSourceLock -Path $lockPath -Identity $identity -Files $state.Count -Status $status
    }
    return $result
}
