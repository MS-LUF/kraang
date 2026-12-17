function Get-PrefixSubtreeBlob {
    <#
    .SYNOPSIS
        Resolves PathPrefix inside the root tree RootTreeSha of $Repo and
        returns the Markdown blob list of that subtree (recursive), as objects
        with path (relative to the prefix) and sha. Ref is only used in error
        messages.
    #>
    param(
        [Parameter(Mandatory = $true)][string]$Repo,
        [Parameter(Mandatory = $true)][string]$RootTreeSha,
        [Parameter(Mandatory = $true)][string]$PathPrefix,
        [string]$Ref = $RootTreeSha
    )

    $segments = $PathPrefix.TrimEnd('/') -split '/'
    $treeSha = $RootTreeSha
    foreach ($segment in $segments) {
        $tree = Get-GitHubTree -Repo $Repo -TreeSha $treeSha
        $entry = $tree.tree | Where-Object { $_.path -eq $segment -and $_.type -eq 'tree' } | Select-Object -First 1
        if (-not $entry) {
            throw "Path segment '$segment' (from prefix '$PathPrefix') not found in $Repo@$Ref. Check kraang.config.psd1."
        }
        $treeSha = $entry.sha
    }

    $subtree = Get-GitHubTree -Repo $Repo -TreeSha $treeSha -Recursive
    if ($subtree.truncated) {
        Write-Warning ("GitHub truncated the recursive tree for $Repo $PathPrefix. " +
                       'Some files may be missing; consider a narrower PathPrefix.')
    }
    return $subtree.tree | Where-Object { $_.type -eq 'blob' -and $_.path -like '*.md' }
}
