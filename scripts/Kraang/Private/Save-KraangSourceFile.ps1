function Save-KraangSourceFile {
    <#
    .SYNOPSIS
        Saves one file of a source snapshot to Destination.

    .DESCRIPTION
        GitHub snapshots download from raw.githubusercontent.com, pinned to
        the snapshot commit (content always matches the recorded SHA), with
        retries on transient failures. Folder snapshots copy the local file.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]$Snapshot,
        [Parameter(Mandatory = $true)][string]$Path,
        [Parameter(Mandatory = $true)][string]$Destination
    )
    if ($Snapshot.Kind -eq 'GitHub') {
        $url = "https://raw.githubusercontent.com/$($Snapshot.Repo)/$($Snapshot.CommitSha)/" +
            (ConvertTo-RawUrlPath -Path ($Snapshot.PathPrefix + $Path))
        Invoke-WithRetry -Description "download $Path" -ArgumentList $url, $Destination, (Get-GitHubHeader) -Action {
            param($DownloadUri, $OutPath, $RequestHeaders)
            Invoke-WebRequest -Uri $DownloadUri -Headers $RequestHeaders -OutFile $OutPath -UseBasicParsing
        }
        return
    }
    Copy-Item -LiteralPath (Join-Path $Snapshot.Root ($Path -replace '/', '\')) -Destination $Destination -Force
}
