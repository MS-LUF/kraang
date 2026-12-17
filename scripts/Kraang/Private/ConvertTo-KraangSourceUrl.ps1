function ConvertTo-KraangSourceUrl {
    <#
    .SYNOPSIS
        Returns the public web URL of a synced source file or folder.

    .DESCRIPTION
        Files of a source with a LearnUrl template map to their Microsoft
        Learn page: the path relative to the area loses its .md extension
        and an optional LearnStripPrefix, a trailing /index becomes the
        folder URL, and the result replaces {path} in the template, e.g.
        'https://learn.microsoft.com/graph/api/{path}?view=graph-rest-1.0'.

        Folders (Learn has no folder pages), and files of GitHub sources
        without a template, map to the upstream file on GitHub
        (blob/tree URL on the tracked branch). Returns $null when no URL
        can be built (e.g. a local folder source without LearnUrl).
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory = $true)][hashtable]$Source,
        [Parameter(Mandatory = $true)][AllowEmptyString()][string]$Path,
        [switch]$IsFolder
    )
    $relative = $Path.Replace('\', '/').TrimStart('/')
    if (-not $IsFolder -and $Source.ContainsKey('LearnUrl') -and $Source.LearnUrl) {
        $page = $relative -replace '\.md$', ''
        if ($Source.ContainsKey('LearnStripPrefix') -and $Source.LearnStripPrefix -and
            $page.StartsWith($Source.LearnStripPrefix, [StringComparison]::OrdinalIgnoreCase)) {
            $page = $page.Substring($Source.LearnStripPrefix.Length)
        }
        $page = $page -replace '(^|/)index$', '$1'
        $encoded = ''
        if ($page) { $encoded = ConvertTo-RawUrlPath -Path $page }
        return $Source.LearnUrl.Replace('{path}', $encoded)
    }

    $type = 'GitHub'
    if ($Source.ContainsKey('Type') -and $Source.Type) { $type = $Source.Type }
    if ($type -ne 'GitHub' -or -not $Source.ContainsKey('Repo')) { return $null }

    $kind = 'blob'
    if ($IsFolder) { $kind = 'tree' }
    $repoPath = ($Source.PathPrefix + $relative).TrimEnd('/')
    return "https://github.com/$($Source.Repo)/$kind/$($Source.Branch)/$(ConvertTo-RawUrlPath -Path $repoPath)"
}
