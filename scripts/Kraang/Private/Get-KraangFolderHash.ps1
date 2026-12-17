function Get-KraangFolderHash {
    <#
    .SYNOPSIS
        Returns path ('/' separators, relative to Root) -> SHA-256 for the
        files of a folder, recursively.
    #>
    [CmdletBinding()]
    [OutputType([hashtable])]
    param(
        [Parameter(Mandatory = $true)][string]$Root,
        [string]$Filter = '*.md',
        [string]$IncludePattern
    )
    $prefix = [System.IO.Path]::GetFullPath($Root).TrimEnd('\') + '\'
    $files = @{}
    foreach ($file in @(Get-ChildItem -LiteralPath $Root -Recurse -File -Filter $Filter)) {
        $relative = $file.FullName.Substring($prefix.Length).Replace('\', '/')
        if ($IncludePattern -and $relative -notmatch $IncludePattern) { continue }
        $files[$relative] = (Get-FileHash -LiteralPath $file.FullName -Algorithm SHA256).Hash.ToLowerInvariant()
    }
    return $files
}
