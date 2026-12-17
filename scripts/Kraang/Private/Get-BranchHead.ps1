function Get-BranchHead {
    <#
    .SYNOPSIS
        Resolves a branch to its current commit, once per area, so the tree
        listing and every download read the same snapshot even if upstream
        moves during the sync. Returns CommitSha and TreeSha.
    #>
    param(
        [Parameter(Mandatory = $true)][string]$Repo,
        [Parameter(Mandatory = $true)][string]$Branch
    )
    $uri = "https://api.github.com/repos/$Repo/branches/$([uri]::EscapeDataString($Branch))"
    $response = Invoke-GitHubApi -Uri $uri -Description "$Repo branch $Branch"
    return [pscustomobject]@{
        CommitSha = $response.commit.sha
        TreeSha   = $response.commit.commit.tree.sha
    }
}
