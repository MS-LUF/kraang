function Resolve-KraangPublishedRawUrl {
    <#
    .SYNOPSIS
        Maps a file or folder under the raw root to its public web URL.

    .DESCRIPTION
        The first path segment under RawRoot is the service area; the rest
        is the path inside that area. Returns $null for paths outside the
        raw root, unknown areas, or sources without a public URL.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory = $true)][string]$FullPath,
        [switch]$IsFolder,
        [Parameter(Mandatory = $true)]$Index
    )
    $root = $Index.RawRoot.TrimEnd('\') + '\'
    if (-not $FullPath.StartsWith($root, [StringComparison]::OrdinalIgnoreCase)) { return $null }
    $relative = $FullPath.Substring($root.Length).Replace('\', '/')
    $parts = $relative.Split('/', 2)
    $area = $parts[0]
    if (-not $area -or -not $Index.Sources.ContainsKey($area)) { return $null }
    $inside = ''
    if ($parts.Count -gt 1) { $inside = $parts[1] }
    return ConvertTo-KraangSourceUrl -Source $Index.Sources[$area] -Path $inside -IsFolder:($IsFolder -or -not $inside)
}
