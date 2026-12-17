function Update-KraangIndex {
    <#
    .SYNOPSIS
        Re-indexes changed files and refreshes vector embeddings.

    .DESCRIPTION
        Runs `qmd update` to pick up new/changed/deleted files, then
        `qmd embed` to refresh the vector embeddings. Run this after any
        sync or wiki edit. Supports -WhatIf.

    .PARAMETER SkipEmbed
        Skips the embedding pass (index refresh only). Useful for a quick
        keyword-search update when the embedding model run would be too slow.

    .EXAMPLE
        Update-KraangIndex

    .EXAMPLE
        Update-KraangIndex -SkipEmbed
    #>
    [CmdletBinding(SupportsShouldProcess = $true)]
    param(
        [switch]$SkipEmbed
    )
    if (-not $PSCmdlet.ShouldProcess('qmd index', 'update and embed')) { return }
    Invoke-Qmd -Arguments @('update')
    if (-not $SkipEmbed) {
        Invoke-Qmd -Arguments @('embed')
    }
}
