function Get-KraangIndexStatus {
    <#
    .SYNOPSIS
        Shows qmd collection and index health.

    .DESCRIPTION
        Runs `qmd status`: registered collections, document counts, and
        embedding state. Use it to verify the index after init or update.

    .EXAMPLE
        Get-KraangIndexStatus
    #>
    [CmdletBinding()]
    param()
    Invoke-Qmd -Arguments @('status')
}
