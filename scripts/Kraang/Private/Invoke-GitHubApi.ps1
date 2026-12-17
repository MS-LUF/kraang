function Invoke-GitHubApi {
    <#
    .SYNOPSIS
        Calls the GitHub REST API with retries and turns rate-limit errors
        (403/429) into an actionable message.
    #>
    param(
        [Parameter(Mandatory = $true)][string]$Uri,
        [Parameter(Mandatory = $true)][string]$Description
    )
    try {
        return Invoke-WithRetry -Description $Description -ArgumentList $Uri, (Get-GitHubHeader) -Action {
            param($RequestUri, $RequestHeaders)
            Invoke-RestMethod -Uri $RequestUri -Headers $RequestHeaders -ErrorAction Stop
        }
    }
    catch {
        $status = Get-HttpStatusCode -ErrorRecord $_
        if ($status -eq 403 -or $status -eq 429) {
            throw ("GitHub API rate limit or permission error ($status) for $Description. " +
                   'Set KRAANG_GITHUB_TOKEN to authenticate.')
        }
        throw "GitHub API call failed for ${Description}: $($_.Exception.Message)"
    }
}
