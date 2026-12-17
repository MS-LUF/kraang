function Read-SyncState {
    <#
    .SYNOPSIS
        Reads a sync state file into a hashtable (path -> blob SHA); empty when the file is missing.
    #>
    param([Parameter(Mandatory = $true)][string]$Path)
    if (-not (Test-Path $Path)) { return @{} }
    $json = Get-Content -Path $Path -Raw | ConvertFrom-Json
    $state = @{}
    foreach ($prop in $json.PSObject.Properties) { $state[$prop.Name] = $prop.Value }
    return $state
}
