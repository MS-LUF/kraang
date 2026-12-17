function ConvertTo-RawUrlPath {
    <#
    .SYNOPSIS
        Percent-encodes each segment of a repository path for use in a
        raw.githubusercontent.com URL (spaces, '#', '%', '?' and non-ASCII
        characters would otherwise break or redirect the request).
    #>
    param([Parameter(Mandatory = $true)][string]$Path)
    return (($Path -split '/') | ForEach-Object { [uri]::EscapeDataString($_) }) -join '/'
}
