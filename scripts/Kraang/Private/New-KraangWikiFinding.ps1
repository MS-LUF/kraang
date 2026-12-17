function New-KraangWikiFinding {
    <#
    .SYNOPSIS
        Builds one Test-KraangWiki finding object.
    #>
    [CmdletBinding()]
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '',
        Justification = 'Creates an in-memory object only; no system state changes.')]
    param(
        [Parameter(Mandatory = $true)][ValidateSet('Error', 'Warning')][string]$Severity,
        [Parameter(Mandatory = $true)][string]$Rule,
        [Parameter(Mandatory = $true)][string]$Page,
        [AllowNull()]$Line,
        [Parameter(Mandatory = $true)][string]$Message
    )
    [pscustomobject]@{ Severity = $Severity; Rule = $Rule; Page = $Page; Line = $Line; Message = $Message }
}
