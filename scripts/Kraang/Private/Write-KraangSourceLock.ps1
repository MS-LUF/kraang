function Write-KraangSourceLock {
    <#
    .SYNOPSIS
        Records which source snapshot an area holds (backlog KB-7).

    .DESCRIPTION
        Writes <StateRoot>/<area>.lock.json next to the area's state file:
        the source identity (Type, and Repo/Branch/PathPrefix/Commit for
        GitHub, Path or Module otherwise), Files (tracked files or pages),
        SyncedAt (UTC), and Status: complete when the area matches the
        snapshot, incomplete when a sync stopped midway (the next run
        finishes it). Same deterministic format as the state file
        (Write-SyncState), so the file is byte-identical across shells.

        The lock is written when a sync applies changes, when it is missing,
        or when the previous sync was incomplete - not on every run: when
        nothing changed, the recorded commit stays valid (the synced subtree
        is identical in both snapshots), so the file does not churn as the
        upstream branch moves.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)][string]$Path,
        [Parameter(Mandatory = $true)][hashtable]$Identity,
        [Parameter(Mandatory = $true)][int]$Files,
        [Parameter(Mandatory = $true)][ValidateSet('complete', 'incomplete')][string]$Status
    )
    $lock = @{}
    foreach ($key in $Identity.Keys) {
        if ($null -ne $Identity[$key] -and "$($Identity[$key])" -ne '') { $lock[$key] = [string]$Identity[$key] }
    }
    $lock['Files'] = $Files.ToString([System.Globalization.CultureInfo]::InvariantCulture)
    $lock['Status'] = $Status
    $lock['SyncedAt'] = [DateTime]::UtcNow.ToString('yyyy-MM-ddTHH:mm:ssZ', [System.Globalization.CultureInfo]::InvariantCulture)
    Write-SyncState -Path $Path -State $lock
}
