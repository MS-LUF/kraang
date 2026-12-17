function Get-HttpStatusCode {
    <#
    .SYNOPSIS
        Returns the HTTP status code carried by an error record, or $null for
        failures without a response (DNS, connection reset, timeout). Reads
        the Response property defensively: under Set-StrictMode, touching a
        property the exception type does not have would itself throw and mask
        the real error (e.g. HttpRequestException on PowerShell 7).
    #>
    param([Parameter(Mandatory = $true)][System.Management.Automation.ErrorRecord]$ErrorRecord)
    $responseProperty = $ErrorRecord.Exception.PSObject.Properties['Response']
    if ($null -eq $responseProperty -or $null -eq $responseProperty.Value) { return $null }
    $statusProperty = $responseProperty.Value.PSObject.Properties['StatusCode']
    if ($null -eq $statusProperty) { return $null }
    return [int]$statusProperty.Value
}
