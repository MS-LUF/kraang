function ConvertTo-KraangPublishedText {
    <#
    .SYNOPSIS
        Rewrites the qmd:// citations and [[wikilinks]] of one text segment
        (no code) for publication; helper of ConvertTo-KraangPublishedPage.

    .DESCRIPTION
        Updates the counters and problem list in State.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory = $true)][AllowEmptyString()][string]$Text,
        [Parameter(Mandatory = $true)]$Page,
        [Parameter(Mandatory = $true)]$Context,
        [Parameter(Mandatory = $true)]$Index,
        [Parameter(Mandatory = $true)][hashtable]$State,
        [int]$LineNumber
    )
    if (-not $Text) { return $Text }

    # [[target]], [[target|alias]], [[target\|alias]] (tables), [[target#heading]]
    $builder = New-Object System.Text.StringBuilder
    $position = 0
    foreach ($match in [regex]::Matches($Text, '\[\[([^\]]+?)\]\]')) {
        [void]$builder.Append($Text.Substring($position, $match.Index - $position))
        $position = $match.Index + $match.Length
        $parts = $match.Groups[1].Value -split '\\?\|', 2
        $alias = $null
        if ($parts.Count -gt 1) { $alias = $parts[1].Trim() }
        $targetAndHeading = $parts[0] -split '#', 2
        $target = $targetAndHeading[0].Trim().Trim('/')
        if ($target.EndsWith('.md')) { $target = $target.Substring(0, $target.Length - 3) }

        $resolved = $null
        if ($target.Contains('/')) { if ($Index.ById.ContainsKey($target)) { $resolved = $Index.ById[$target] } }
        elseif ($Index.ByName.ContainsKey($target) -and $Index.ByName[$target].Count -eq 1) { $resolved = $Index.ByName[$target][0] }
        if (-not $resolved) {
            $State.Problems.Add("line ${LineNumber}: cannot resolve $($match.Value)")
            [void]$builder.Append($match.Value)
            continue
        }

        $link = Get-KraangRelativeLink -From $Page.RelativePath -To $resolved.RelativePath
        if ($targetAndHeading.Count -gt 1 -and $targetAndHeading[1].Trim()) {
            # Azure DevOps heading anchors: lower case, spaces as dashes.
            $anchor = ($targetAndHeading[1].Trim().ToLowerInvariant() -replace '[^a-z0-9 _-]', '') -replace ' ', '-'
            $link += "#$anchor"
        }
        $label = $alias
        if (-not $label) { $label = $Index.Titles[$resolved.Id] }
        [void]$builder.Append("[$label]($link)")
        $State.Links++
    }
    [void]$builder.Append($Text.Substring($position))
    $Text = $builder.ToString()

    # qmd://<collection>/<path>
    $builder = New-Object System.Text.StringBuilder
    $position = 0
    foreach ($match in [regex]::Matches($Text, 'qmd://([A-Za-z0-9_-]+)/([^\s)\]>"''|]*)')) {
        [void]$builder.Append($Text.Substring($position, $match.Index - $position))
        $position = $match.Index + $match.Length
        $collection = $match.Groups[1].Value
        $rawPath = $match.Groups[2].Value
        $path = $rawPath.TrimEnd('.', ',', ';', ':')
        $trailing = $rawPath.Substring($path.Length)
        $relative = [uri]::UnescapeDataString($path)

        $url = $null
        if ($Context.Collections.ContainsKey($collection) -and -not $Context.Collections[$collection].Private) {
            if ($collection -eq 'wiki' -or $Context.Collections[$collection].Root -eq $Context.WikiRoot) {
                $target = $relative.TrimStart('/')
                if ($Index.ByRelativePath.ContainsKey($target)) { $url = Get-KraangRelativeLink -From $Page.RelativePath -To $target }
            }
            else {
                $full = [System.IO.Path]::GetFullPath((Join-Path $Context.Collections[$collection].Root ($relative.Replace('/', '\'))))
                $url = Resolve-KraangPublishedRawUrl -FullPath $full -IsFolder:($path.EndsWith('/') -or $path -eq '') -Index $Index
            }
        }
        if ($url) {
            [void]$builder.Append($url + $trailing)
            $State.Citations++
        }
        else {
            $State.Problems.Add("line ${LineNumber}: no public URL for qmd://$collection/$path")
            [void]$builder.Append($match.Value)
        }
    }
    [void]$builder.Append($Text.Substring($position))
    return $builder.ToString()
}
