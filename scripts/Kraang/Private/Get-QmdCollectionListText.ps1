function Get-QmdCollectionListText {
    <#
    .SYNOPSIS
        Returns the raw text of `qmd collection list`.

    .DESCRIPTION
        Internal helper used by Initialize-KraangIndex to detect collections
        that are already registered, so re-runs are idempotent.

        Native stderr is merged into the result. On Windows PowerShell 5.1,
        redirecting native stderr with 2>&1 while $ErrorActionPreference is
        'Stop' (the module default) turns every stderr line - e.g. a Node.js
        deprecation warning - into a terminating error, so the preference is
        relaxed locally and error records are converted back to plain text.

    .OUTPUTS
        [string] Combined stdout/stderr of `qmd collection list`.
    #>
    [CmdletBinding()]
    param()
    $invocation = Resolve-QmdInvocation
    $previousPreference = $ErrorActionPreference
    $ErrorActionPreference = 'Continue'
    try {
        $output = & $invocation.FilePath (@($invocation.ArgumentPrefix) + @('collection', 'list')) 2>&1
    }
    finally {
        $ErrorActionPreference = $previousPreference
    }
    return ((@($output) | ForEach-Object { "$_" }) -join [Environment]::NewLine)
}
