function Get-GitHubTree {
    <#
    .SYNOPSIS
        Returns a GitHub git tree, optionally recursive.
    #>
    param(
        [Parameter(Mandatory = $true)][string]$Repo,
        [Parameter(Mandatory = $true)][string]$TreeSha,
        [switch]$Recursive
    )
    $uri = "https://api.github.com/repos/$Repo/git/trees/$TreeSha"
    if ($Recursive) { $uri += '?recursive=1' }
    return Invoke-GitHubApi -Uri $uri -Description "$Repo tree $TreeSha"
}
