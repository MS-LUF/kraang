function Get-KraangDocument {
    <#
    .SYNOPSIS
        Displays a document by its collection path.

    .DESCRIPTION
        Prints the content of an indexed document, identified by its
        collection path (as in the Path of search results) or its qmd://
        URI. Accepts search results from the pipeline: their Path property
        binds to -Path.

    .PARAMETER Path
        Document path, e.g. wiki/entities/microsoft-entra.md or
        qmd://wiki/entities/microsoft-entra.md.

    .EXAMPLE
        Get-KraangDocument -Path 'wiki/concepts/powershell-jea.md'

    .EXAMPLE
        Search-Kraang 'JEA role capability' -Collection wiki | Select-Object -First 1 | Get-KraangDocument
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true, Position = 0, ValueFromPipeline = $true, ValueFromPipelineByPropertyName = $true)]
        [ValidateNotNullOrEmpty()]
        [string]$Path
    )
    process {
        Invoke-Qmd -Arguments @('get', $Path)
    }
}
