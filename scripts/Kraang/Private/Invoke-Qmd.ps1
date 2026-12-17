function Invoke-Qmd {
    <#
    .SYNOPSIS
        Invokes the qmd CLI with the given arguments.

    .DESCRIPTION
        Resolves the qmd invocation (see Resolve-QmdInvocation) and runs it,
        streaming output to the caller. Throws when qmd exits non-zero.

    .PARAMETER Arguments
        Argument list passed verbatim to qmd.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [AllowEmptyCollection()]
        [string[]]$Arguments
    )
    $invocation = Resolve-QmdInvocation
    & $invocation.FilePath (@($invocation.ArgumentPrefix) + $Arguments)
    if ($LASTEXITCODE -ne 0) {
        throw "qmd exited with code $LASTEXITCODE (arguments: $($Arguments -join ' '))."
    }
}
