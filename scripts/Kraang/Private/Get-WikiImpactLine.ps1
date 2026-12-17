function Get-WikiImpactLine {
    <#
    .SYNOPSIS
        Lists the wiki pages affected by one area's changes, as report lines
        (KB-2). A page is affected when it cites a changed or removed file
        (qmd:// citation or frontmatter sources entry) - removals are broken
        citations - or when a file is added, changed, or removed under a
        folder the page cites or lists in its sources. Folder matches are
        summarized as counts, since one folder can cover thousands of files.
    #>
    param(
        [object[]]$Reference = @(),
        [Parameter(Mandatory = $true)][string]$AreaRoot,
        [string[]]$Added = @(),
        [string[]]$Changed = @(),
        [string[]]$Removed = @()
    )
    $fileRefs = @{}
    $folderRefs = New-Object System.Collections.Generic.List[object]
    foreach ($reference in $Reference) {
        if (-not $reference.ResolvedPath -or $reference.IsPrivate) { continue }
        if ($reference.Kind -ne 'citation' -and $reference.Kind -ne 'source') { continue }
        if ($reference.IsFolder) { $folderRefs.Add($reference); continue }
        $key = $reference.ResolvedPath.ToLowerInvariant()
        if (-not $fileRefs.ContainsKey($key)) { $fileRefs[$key] = New-Object System.Collections.Generic.List[object] }
        $fileRefs[$key].Add($reference)
    }

    $pages = @{}
    $root = [System.IO.Path]::GetFullPath($AreaRoot)
    foreach ($kind in @('added', 'changed', 'removed')) {
        $paths = $Added
        if ($kind -eq 'changed') { $paths = $Changed }
        if ($kind -eq 'removed') { $paths = $Removed }
        foreach ($path in ($paths | Sort-Object)) {
            $full = [System.IO.Path]::GetFullPath((Join-Path $root ($path -replace '/', '\')))
            $hits = $fileRefs[$full.ToLowerInvariant()]
            if ($hits) {
                foreach ($hit in $hits) {
                    if (-not $pages.ContainsKey($hit.Page)) { $pages[$hit.Page] = @{ Exact = New-Object System.Collections.Generic.List[string]; Folder = @{} } }
                    $how = 'listed in sources'
                    if ($hit.Kind -eq 'citation') { $how = "cited on line $($hit.Line)" }
                    $note = ''
                    if ($kind -eq 'removed') { $note = ' - BROKEN, update the page' }
                    $pages[$hit.Page].Exact.Add(("{0}: {1} ({2}){3}" -f $kind, $path, $how, $note))
                }
            }
            foreach ($folder in $folderRefs) {
                $prefix = $folder.ResolvedPath.TrimEnd('\') + '\'
                if (-not $full.StartsWith($prefix, [StringComparison]::OrdinalIgnoreCase)) { continue }
                if (-not $pages.ContainsKey($folder.Page)) { $pages[$folder.Page] = @{ Exact = New-Object System.Collections.Generic.List[string]; Folder = @{} } }
                # A file counts once per page, even under nested folder references.
                $pages[$folder.Page].Folder["$kind|$path"] = $kind
            }
        }
    }

    $lines = @('### Wiki pages to review', '')
    if ($pages.Count -eq 0) {
        return $lines + @('None: no wiki page cites these files or their folders.', '')
    }
    $names = [string[]]@($pages.Keys)
    [Array]::Sort($names, [StringComparer]::OrdinalIgnoreCase)
    foreach ($name in $names) {
        $lines += "- $name"
        foreach ($entry in $pages[$name].Exact) { $lines += "  - $entry" }
        $counts = @($pages[$name].Folder.Values)
        if ($counts.Count -gt 0) {
            $parts = @()
            foreach ($kind in @('added', 'changed', 'removed')) {
                $count = @($counts | Where-Object { $_ -eq $kind }).Count
                if ($count -gt 0) { $parts += "$count $kind" }
            }
            $lines += "  - under its cited or listed folders: $($parts -join ', ')"
        }
    }
    return $lines + @('')
}
