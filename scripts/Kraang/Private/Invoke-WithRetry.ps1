function Invoke-WithRetry {
    <#
    .SYNOPSIS
        Runs an HTTP action, retrying transient failures: no response
        (network error), 429 Too Many Requests, and 5xx server errors. Waits
        2, 4, then 8 seconds between attempts. Other errors (403 rate limit,
        404) are rethrown at once: retrying cannot fix them. ArgumentList is
        passed to Action as positional arguments.
    #>
    param(
        [Parameter(Mandatory = $true)][scriptblock]$Action,
        [Parameter(Mandatory = $true)][string]$Description,
        [object[]]$ArgumentList = @(),
        [ValidateRange(1, 10)][int]$MaxAttempts = 4
    )
    for ($attempt = 1; ; $attempt++) {
        try {
            return & $Action @ArgumentList
        }
        catch {
            $status = Get-HttpStatusCode -ErrorRecord $_
            $transient = ($null -eq $status) -or ($status -eq 429) -or ($status -ge 500)
            if (-not $transient -or $attempt -ge $MaxAttempts) { throw }
            $delay = [int][math]::Pow(2, $attempt)
            $reason = 'network error'
            if ($null -ne $status) { $reason = "HTTP $status" }
            Write-Warning ("{0} failed ({1}, attempt {2}/{3}); retrying in {4} s." -f
                $Description, $reason, $attempt, $MaxAttempts, $delay)
            Start-Sleep -Seconds $delay
        }
    }
}
