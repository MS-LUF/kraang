function Sync-ServiceArea {
    <#
    .SYNOPSIS
        Syncs one file-based service area (GitHub, Folder, or PlatyPS
        source); called by Sync-KraangSource.

    .DESCRIPTION
        Takes a snapshot of the source (Get-KraangSourceSnapshot: path ->
        content hash), diffs it against the area's state file, appends the
        changes and the affected wiki pages to the report, then copies
        added/changed files into <RawRoot>/<Name>/, deletes removed ones,
        and saves the state (also after a failure, so a re-run resumes).
        Records the snapshot in <area>.lock.json (Write-KraangSourceLock).
        Returns the area result object.
    #>
    [CmdletBinding()]
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSAvoidUsingWriteHost', '',
        Justification = 'Colored console progress output is intentional for the interactive sync.')]
    param(
        [Parameter(Mandatory = $true)][string]$Name,
        [Parameter(Mandatory = $true)][hashtable]$Source,
        [Parameter(Mandatory = $true)][string]$OwnerRoot,
        [Parameter(Mandatory = $true)][string]$RawRoot,
        [Parameter(Mandatory = $true)][string]$StateRoot,
        [Parameter(Mandatory = $true)][string]$ReportPath,
        [object[]]$WikiReference = @(),
        [switch]$DryRun
    )

    $snapshot = Get-KraangSourceSnapshot -Name $Name -Source $Source -OwnerRoot $OwnerRoot
    try {
        $remote = $snapshot.Files
        $statePath = Join-Path $StateRoot "$Name.json"
        $state = Read-SyncState -Path $statePath
        $lockPath = Join-Path $StateRoot "$Name.lock.json"
        $lock = Read-SyncState -Path $lockPath

        $added = New-Object System.Collections.Generic.List[string]
        $changed = New-Object System.Collections.Generic.List[string]
        $removed = New-Object System.Collections.Generic.List[string]
        foreach ($path in $remote.Keys) {
            if (-not $state.ContainsKey($path)) { $added.Add($path) }
            elseif ($state[$path] -ne $remote[$path]) { $changed.Add($path) }
        }
        foreach ($path in $state.Keys) {
            if (-not $remote.ContainsKey($path)) { $removed.Add($path) }
        }

        $destRoot = Join-Path $RawRoot $Name
        $result = [pscustomobject]@{
            Area      = $Name
            Added     = $added.Count
            Changed   = $changed.Count
            Removed   = $removed.Count
            WikiPages = 0
            Status    = 'ok'
            Error     = $null
        }
        $result.PSObject.TypeNames.Insert(0, 'Kraang.SyncResult')
        Write-Host ("   {0} tracked, {1} new, {2} changed, {3} removed" -f $state.Count, $added.Count, $changed.Count, $removed.Count)

        if (($added.Count + $changed.Count + $removed.Count) -eq 0) {
            # Nothing changed: the area matches this snapshot. Record it only
            # when no complete record exists yet.
            if (-not $DryRun -and $lock['Status'] -ne 'complete') {
                Write-KraangSourceLock -Path $lockPath -Identity $snapshot.Identity -Files $state.Count -Status complete
            }
            return $result
        }

        $impact = @(Get-WikiImpactLine -Reference $WikiReference -AreaRoot $destRoot `
            -Added $added.ToArray() -Changed $changed.ToArray() -Removed $removed.ToArray())
        $result.WikiPages = @($impact | Where-Object { $_ -like '- *' }).Count

        $lines = @("## $Name", '', "Upstream: $($snapshot.Origin)", '')
        foreach ($p in ($added | Sort-Object))   { $lines += "- added:   $p" }
        foreach ($p in ($changed | Sort-Object)) { $lines += "- changed: $p" }
        foreach ($p in ($removed | Sort-Object)) { $lines += "- removed: $p" }
        $lines += ''
        $lines += $impact
        Add-ReportText -Path $ReportPath -Line $lines

        if ($DryRun) { return $result }

        $completed = $false
        try {
            foreach ($path in (@($added) + @($changed))) {
                $dest = Join-Path $destRoot ($path -replace '/', '\')
                $destDir = Split-Path $dest -Parent
                if (-not (Test-Path $destDir)) { New-Item -ItemType Directory -Path $destDir -Force | Out-Null }
                Save-KraangSourceFile -Snapshot $snapshot -Path $path -Destination $dest
                $state[$path] = $remote[$path]
            }
            foreach ($path in $removed) {
                $dest = Join-Path $destRoot ($path -replace '/', '\')
                if (Test-Path $dest) {
                    Remove-Item -Path $dest -Force
                    Remove-EmptyParentDirectory -Path $dest -StopAt $destRoot
                }
                $state.Remove($path)
            }
            $completed = $true
        }
        finally {
            # Persist progress even when a copy fails midway: files already
            # saved keep their new hash, so a re-run only fetches the rest.
            Write-SyncState -Path $statePath -State $state
            $status = 'incomplete'
            if ($completed) { $status = 'complete' }
            Write-KraangSourceLock -Path $lockPath -Identity $snapshot.Identity -Files $state.Count -Status $status
        }
        return $result
    }
    finally {
        if ($snapshot.Temporary -and (Test-Path -LiteralPath $snapshot.Temporary)) {
            Remove-Item -LiteralPath $snapshot.Temporary -Recurse -Force
        }
    }
}
