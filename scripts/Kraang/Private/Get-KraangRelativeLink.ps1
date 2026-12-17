function Get-KraangRelativeLink {
    <#
    .SYNOPSIS
        Returns the relative Markdown link from one wiki page to another.

    .DESCRIPTION
        Both paths are relative to the wiki root, with '/' separators, e.g.
        from 'concepts/a.md' to 'entities/b.md' gives '../entities/b.md'.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory = $true)][string]$From,
        [Parameter(Mandatory = $true)][string]$To
    )
    $fromDirectory = @($From.Split('/') | Select-Object -SkipLast 1)
    $toParts = @($To.Split('/'))
    $common = 0
    while ($common -lt $fromDirectory.Count -and $common -lt ($toParts.Count - 1) -and
           $fromDirectory[$common] -eq $toParts[$common]) { $common++ }
    $up = @()
    for ($i = $common; $i -lt $fromDirectory.Count; $i++) { $up += '..' }
    $parts = @($up) + @($toParts[$common..($toParts.Count - 1)])
    return ($parts -join '/')
}
