function Add-ReportText {
    <#
    .SYNOPSIS
        Appends lines to a report file as UTF-8 without BOM and CRLF line
        endings, so output is identical on Windows PowerShell 5.1 and
        PowerShell 7 (Add-Content -Encoding UTF8 writes a BOM on 5.1 only).
    #>
    param(
        [Parameter(Mandatory = $true)][string]$Path,
        [string[]]$Line = @()
    )
    $text = ($Line -join "`r`n") + "`r`n"
    [System.IO.File]::AppendAllText($Path, $text, (New-Object System.Text.UTF8Encoding $false))
}
