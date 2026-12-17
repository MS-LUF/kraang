function Get-KraangWikiPageSet {
    <#
    .SYNOPSIS
        Reads every Markdown page under the wiki root, with parsed
        frontmatter.
    #>
    [CmdletBinding()]
    param([Parameter(Mandatory = $true)][string]$WikiRoot)

    if (-not (Test-Path -LiteralPath $WikiRoot)) { return @() }
    $utf8 = New-Object System.Text.UTF8Encoding $false
    $files = Get-ChildItem -LiteralPath $WikiRoot -Recurse -File -Filter '*.md' | Sort-Object FullName
    foreach ($file in $files) {
        $relative = $file.FullName.Substring($WikiRoot.TrimEnd('\').Length + 1).Replace('\', '/')
        $lines = [System.IO.File]::ReadAllLines($file.FullName, $utf8)
        [pscustomobject]@{
            FullPath     = $file.FullName
            RelativePath = $relative
            Id           = $relative.Substring(0, $relative.Length - 3)
            Name         = [System.IO.Path]::GetFileNameWithoutExtension($file.Name)
            Folder       = (Split-Path $relative -Parent).Replace('\', '/')
            Lines        = $lines
            Frontmatter  = (ConvertFrom-KraangFrontmatter -Lines $lines)
        }
    }
}
