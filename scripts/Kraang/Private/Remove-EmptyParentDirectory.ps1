function Remove-EmptyParentDirectory {
    <#
    .SYNOPSIS
        After a file deletion, removes the now-empty parent directories up to
        (not including) StopAt, so upstream folder removals do not leave empty
        trees behind in raw/.
    #>
    [CmdletBinding(SupportsShouldProcess = $true)]
    param(
        [Parameter(Mandatory = $true)][string]$Path,
        [Parameter(Mandatory = $true)][string]$StopAt
    )
    $stop = [System.IO.Path]::GetFullPath($StopAt).TrimEnd('\')
    $dir = [System.IO.Path]::GetDirectoryName([System.IO.Path]::GetFullPath($Path))
    while ($dir -and $dir.Length -gt $stop.Length -and
           $dir.StartsWith($stop + '\', [StringComparison]::OrdinalIgnoreCase)) {
        if (-not (Test-Path -LiteralPath $dir)) { $dir = [System.IO.Path]::GetDirectoryName($dir); continue }
        if (@(Get-ChildItem -LiteralPath $dir -Force).Count -gt 0) { break }
        if (-not $PSCmdlet.ShouldProcess($dir, 'Remove empty directory')) { break }
        Remove-Item -LiteralPath $dir -Force
        $dir = [System.IO.Path]::GetDirectoryName($dir)
    }
}
