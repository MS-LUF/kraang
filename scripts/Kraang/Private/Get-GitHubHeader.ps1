function Get-GitHubHeader {
    <#
    .SYNOPSIS
        Returns the HTTP headers for GitHub calls.

    .DESCRIPTION
        Adds a Bearer token when KRAANG_GITHUB_TOKEN is set, which raises
        the API rate limit from 60 to 5000 requests per hour. Built per call
        so the token is never kept in module state.
    #>
    [CmdletBinding()]
    [OutputType([hashtable])]
    param()
    $headers = @{ 'User-Agent' = 'kraang-sync' }
    if ($env:KRAANG_GITHUB_TOKEN) {
        $headers['Authorization'] = "Bearer $env:KRAANG_GITHUB_TOKEN"
    }
    return $headers
}
