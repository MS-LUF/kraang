function Get-KraangPageReference {
    <#
    .SYNOPSIS
        Extracts qmd:// citations, frontmatter sources, and [[wikilinks]]
        from one parsed wiki page.

    .DESCRIPTION
        Fenced code blocks and inline code spans are ignored, so examples of
        the syntax are not treated as links. Citations resolve through the
        qmd collection roots; sources entries resolve from the repo root.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]$Page,
        [Parameter(Mandatory = $true)]$Context
    )

    $frontmatter = $Page.Frontmatter
    if ($frontmatter -and $frontmatter.Data.Contains('sources')) {
        $entries = @($frontmatter.Data['sources'])
        for ($i = 0; $i -lt $entries.Count; $i++) {
            $entry = [string]$entries[$i]
            if (-not $entry) { continue }
            $resolved = Resolve-KraangPath -Path ($entry.Replace('/', '\')) -BasePath $Context.RepoRoot
            [pscustomobject]@{
                Page         = $Page.RelativePath
                Line         = $frontmatter.LineOf["sources[$i]"]
                Kind         = 'source'
                Target       = $entry
                Collection   = $null
                ResolvedPath = [System.IO.Path]::GetFullPath($resolved)
                IsFolder     = $entry.EndsWith('/')
                IsPrivate    = $false
            }
        }
    }

    $start = 0
    if ($frontmatter) { $start = $frontmatter.BodyStart }
    $inFence = $false
    for ($i = $start; $i -lt $Page.Lines.Count; $i++) {
        $line = $Page.Lines[$i]
        if ($line -match '^\s*(```|~~~)') { $inFence = -not $inFence; continue }
        if ($inFence) { continue }
        $text = [regex]::Replace($line, '`[^`]*`', '')

        foreach ($match in [regex]::Matches($text, 'qmd://([A-Za-z0-9_-]+)/([^\s)\]>"''|]*)')) {
            $collection = $match.Groups[1].Value
            $path = $match.Groups[2].Value.TrimEnd('.', ',', ';', ':')
            $resolved = $null
            $isPrivate = $false
            if ($Context.Collections.ContainsKey($collection)) {
                $root = $Context.Collections[$collection]
                $isPrivate = $root.Private
                $relative = [uri]::UnescapeDataString($path).Replace('/', '\')
                $resolved = [System.IO.Path]::GetFullPath((Join-Path $root.Root $relative))
            }
            elseif ($collection -like '*-private') {
                $isPrivate = $true
            }
            [pscustomobject]@{
                Page         = $Page.RelativePath
                Line         = $i + 1
                Kind         = 'citation'
                Target       = "qmd://$collection/$path"
                Collection   = $collection
                ResolvedPath = $resolved
                IsFolder     = $path.EndsWith('/') -or $path -eq ''
                IsPrivate    = $isPrivate
            }
        }

        foreach ($match in [regex]::Matches($text, '\[\[([^\]]+?)\]\]')) {
            # [[target]], [[target|alias]], [[target\|alias]] (inside a
            # table), [[target#heading]].
            $target = ($match.Groups[1].Value -split '\\?\|', 2)[0]
            $target = ($target -split '#', 2)[0].Trim()
            if (-not $target) { continue }
            [pscustomobject]@{
                Page         = $Page.RelativePath
                Line         = $i + 1
                Kind         = 'wikilink'
                Target       = $target
                Collection   = $null
                ResolvedPath = $null
                IsFolder     = $false
                IsPrivate    = $false
            }
        }
    }
}
